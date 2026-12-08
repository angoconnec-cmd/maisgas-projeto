-- Synthetic bootstrap for PGlite only: no user data, credentials, or remote configuration.
-- Real deployment must have the actual Supabase schema and prior admin migration.
create role authenticated;
create role anon;
create role service_role;
create schema auth;
create schema storage;
create table auth.users(id uuid primary key,email text,phone text,email_confirmed_at timestamptz,phone_confirmed_at timestamptz,last_sign_in_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
grant usage on schema auth to authenticated;
create table storage.objects(bucket_id text,name text);
create function storage.foldername(p text) returns text[] language sql as $$select string_to_array(p,'/')$$;
create type public.app_role as enum ('customer','driver');
create type public.approval_status as enum ('pending','approved','rejected');
create type public.availability as enum ('available','low','unavailable');
create type public.driver_approval_status as enum ('pending','approved','rejected');
create type public.order_status as enum ('created','searching','accepted','buying','on_the_way','delivered','cancelled','out_of_stock');
create type public.payment_method as enum ('cash','multicaixa');
create type public.user_role as enum ('customer','driver');
create type public.zone_availability as enum ('available','low','unavailable');
create table public.profiles(id uuid references auth.users(id) primary key,name text not null default '',phone text,role public.user_role not null default 'customer',created_at timestamptz not null default now(),avatar_url text,is_blocked boolean not null default false,deleted_at timestamptz);
create table public.app_admins(user_id uuid primary key references auth.users(id),created_at timestamptz default now());
create table public.zones(id text primary key,province text not null,name text not null,delivery_fee int not null check(delivery_fee>=0),availability public.availability,active bool not null);
create table public.products(id text primary key,name text not null,size smallint not null check(size in(6,12,51)),price int not null check(price>0),active boolean not null);
create table public.drivers(id uuid primary key references public.profiles(id),plate text,vehicle text check(vehicle in ('car','van','tricycle')),identity_number text,approval_status public.approval_status not null default 'pending',rejection_reason text,rating numeric not null default 0,online boolean not null default false,doc_bi_path text,doc_licence_path text,doc_vehicle_path text,training_completed boolean not null default false,created_at timestamptz not null default now(),operating_zone_id text references public.zones(id),last_seen_at timestamptz);
create table public.orders(id uuid primary key default gen_random_uuid(),customer_id uuid not null references public.profiles(id),driver_id uuid references public.drivers(id),product_id text not null references public.products(id),quantity smallint not null check(quantity between 1 and 2),zone_id text not null references public.zones(id),address jsonb not null,gas_price int not null check(gas_price>0),delivery_fee int not null check(delivery_fee>=0),total int not null check(total=gas_price*quantity+delivery_fee),payment_method public.payment_method not null default 'cash',status public.order_status not null default 'searching',rating smallint,comment text,safety jsonb,created_at timestamptz not null default now(),accepted_at timestamptz,delivered_at timestamptz,confirmation_attempts int not null default 0,updated_at timestamptz not null default now());
grant select,update,insert on public.profiles to authenticated;
alter table public.profiles enable row level security;
create policy profiles_own_insert on public.profiles for insert to authenticated with check (id=auth.uid());
CREATE OR REPLACE FUNCTION public.admin_manage_user(p_user_id uuid, p_action text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_app_admin() then raise exception 'admin access required'; end if;
  if p_user_id is null or p_user_id = (select auth.uid()) then raise exception 'cannot manage this account'; end if;
  if exists (select 1 from public.app_admins where user_id = p_user_id) then
    raise exception 'cannot manage another administrator';
  end if;

  if p_action = 'block' then
    update public.profiles set is_blocked = true where id = p_user_id and deleted_at is null;
    if not found then raise exception 'profile not found or already deleted'; end if;
    update public.drivers set online = false where id = p_user_id;
  elsif p_action = 'unblock' then
    update public.profiles set is_blocked = false where id = p_user_id and deleted_at is null;
    if not found then raise exception 'profile not found or deleted'; end if;
  elsif p_action = 'delete' then
    update public.profiles
    set name = 'Conta removida', phone = null, avatar_url = null,
        is_blocked = true, deleted_at = coalesce(deleted_at, now())
    where id = p_user_id;
    if not found then raise exception 'profile not found'; end if;
    update public.drivers
    set online = false, identity_number = null, plate = null,
      doc_bi_path = null, doc_licence_path = null, doc_vehicle_path = null
    where id = p_user_id;
    delete from storage.objects
    where bucket_id in ('profile-photos','private-delivery-files')
      and (storage.foldername(name))[1] = p_user_id::text;
  else
    raise exception 'invalid account action';
  end if;
  return true;
end;
$function$;

CREATE OR REPLACE FUNCTION public.admin_review_driver(p_id uuid, p_approved boolean, p_reason text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d public.drivers%rowtype;
begin
  if not public.is_app_admin() or not public.is_current_profile_active() then raise exception 'admin access required'; end if;
  if p_approved is null then raise exception 'decision required'; end if;
  select * into d from public.drivers where id=p_id for update;
  if not found or d.approval_status <> 'pending' then raise exception 'pending registration required'; end if;
  if p_approved and (not coalesce(d.training_completed,false) or d.doc_bi_path is null or d.doc_licence_path is null or d.doc_vehicle_path is null) then raise exception 'incomplete registration'; end if;
  if not p_approved and length(trim(coalesce(p_reason,'')))=0 then raise exception 'reason required'; end if;
  update public.drivers set approval_status=case when p_approved then 'approved'::public.approval_status else 'rejected'::public.approval_status end,
    rejection_reason=case when p_approved then null else trim(p_reason) end,online=false where id=p_id;
  return true;
end;
$function$;

CREATE OR REPLACE FUNCTION public.admin_save_catalog(p_table text, p_id text, p_values jsonb, p_create boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_app_admin() or not public.is_current_profile_active() then raise exception 'admin access required'; end if;
  if length(trim(coalesce(p_id,'')))=0 or length(trim(coalesce(p_values->>'name','')))=0 then raise exception 'name and id required'; end if;
  if p_table='products' then
    if (p_values->>'size')::integer not between 1 and 32767 or (p_values->>'price')::integer < 0
      or p_values->>'size' is null or p_values->>'price' is null then raise exception 'invalid product'; end if;
    if p_create then
      insert into public.products(id,name,size,price,active) values(p_id,trim(p_values->>'name'),(p_values->>'size')::smallint,(p_values->>'price')::integer,coalesce((p_values->>'active')::boolean,false));
    else
      update public.products set name=trim(p_values->>'name'),size=(p_values->>'size')::smallint,price=(p_values->>'price')::integer,active=coalesce((p_values->>'active')::boolean,false) where id=p_id;
      if not found then raise exception 'product not found'; end if;
    end if;
  elsif p_table='zones' then
    if length(trim(coalesce(p_values->>'province','')))=0 or p_values->>'delivery_fee' is null or (p_values->>'delivery_fee')::integer<0 then raise exception 'invalid zone'; end if;
    if p_create then
      insert into public.zones(id,name,province,delivery_fee,active) values(p_id,trim(p_values->>'name'),trim(p_values->>'province'),(p_values->>'delivery_fee')::integer,coalesce((p_values->>'active')::boolean,false));
    else
      update public.zones set name=trim(p_values->>'name'),province=trim(p_values->>'province'),delivery_fee=(p_values->>'delivery_fee')::integer,active=coalesce((p_values->>'active')::boolean,false) where id=p_id;
      if not found then raise exception 'zone not found'; end if;
    end if;
  else raise exception 'unsupported catalog';
  end if;
  return true;
end;
$function$;

CREATE OR REPLACE FUNCTION public.is_app_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.app_admins
    where user_id = (select auth.uid())
  );
$function$;

CREATE OR REPLACE FUNCTION public.is_current_profile_active()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and is_blocked = false
      and deleted_at is null
  );
$function$;
