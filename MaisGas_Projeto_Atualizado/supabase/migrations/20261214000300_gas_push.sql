create extension if not exists pg_net with schema extensions;
create schema if not exists gas_push;
revoke all on schema gas_push from public,anon,authenticated;
create table gas_push.devices(
  token text primary key, owner_id uuid not null references auth.users on delete cascade,
  session_id uuid not null references auth.sessions on delete cascade
);
create index devices_owner on gas_push.devices(owner_id);
create table gas_push.arrivals(
  order_id uuid primary key references public.orders on delete cascade,
  arrived_at timestamptz not null default now()
);
create table gas_push.events(
  id uuid primary key default gen_random_uuid(), kind text not null,
  order_id uuid, recipient uuid, created_at timestamptz not null default now(),
  claimed_at timestamptz
);
select vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),'gas_push_hook');
create function public.register_gas_push(p_token text) returns void
language plpgsql security definer set search_path='' as $$
declare sid uuid := (auth.jwt()->>'session_id')::uuid;
begin
  if not public.is_current_profile_active() or not exists(select from auth.sessions where id=sid and user_id=auth.uid())
     or length(p_token) not between 32 and 4096 then raise exception 'invalid device'; end if;
  delete from gas_push.devices where session_id=sid and token<>p_token;
  insert into gas_push.devices values(p_token,auth.uid(),sid)
  on conflict(token) do update set owner_id=excluded.owner_id, session_id=excluded.session_id;
end $$;

create function gas_push.enqueue(k text,oid uuid,uid uuid) returns void
language plpgsql security definer set search_path='' as $$
declare event_id uuid;
begin
  if not exists(select from gas_push.devices where uid is null or owner_id=uid) then return; end if;
  insert into gas_push.events(kind,order_id,recipient) values(k,oid,uid) returning id into event_id;
  perform net.http_post(url:='https://lnitaxomqdeadhzxduqf.supabase.co/functions/v1/gas-push',
    headers:=jsonb_build_object('Content-Type','application/json','x-gas-hook',
      (select decrypted_secret from vault.decrypted_secrets where name='gas_push_hook')),
    body:=jsonb_build_object('id',event_id),timeout_milliseconds:=30000);
  delete from gas_push.events where created_at < now()-interval '1 day';
exception when others then raise warning 'Push enqueue failed: %',sqlstate;
end $$;

create function gas_push.on_change() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if tg_table_name='drivers' then
    if new.approval_status in ('approved','rejected') and new.approval_status is distinct from old.approval_status then
      perform gas_push.enqueue(new.approval_status::text,null,new.id);
    end if;
  elsif tg_op='INSERT' or new.status is distinct from old.status then
    if new.status='searching' then
      delete from gas_push.arrivals where order_id=new.id;
      perform gas_push.enqueue('offer',new.id,null);
    elsif new.status in ('accepted','on_the_way') then
      perform gas_push.enqueue(new.status::text,new.id,new.customer_id);
    end if;
  end if;
  return new;
end $$;
create trigger gas_order_push after insert or update of status on public.orders for each row execute function gas_push.on_change();
create trigger gas_review_push after update of approval_status on public.drivers for each row execute function gas_push.on_change();

create function public.gas_driver_arrived(p_order uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare customer uuid;
begin
  select customer_id into customer from public.orders where id=p_order and status='on_the_way'
    and driver_id=auth.uid() and public.is_current_profile_active() for update;
  if customer is null then raise exception 'invalid delivery'; end if;
  insert into gas_push.arrivals(order_id) values(p_order) on conflict do nothing;
  if not found then return false; end if;
  perform gas_push.enqueue('arrived',p_order,customer);
  return true;
end $$;

create function public.claim_gas_push(p_id uuid,p_secret text)
returns table(kind text,token text) language plpgsql security definer set search_path='' as $$
declare e gas_push.events;
begin
  if not exists(select from vault.decrypted_secrets where name='gas_push_hook' and decrypted_secret=p_secret)
    then raise exception 'forbidden'; end if;
  update gas_push.events set claimed_at=now() where id=p_id and claimed_at is null
    and created_at>now()-interval '2 minutes' returning * into e;
  if not found then return; end if;
  return query select e.kind,d.token from gas_push.devices d join public.profiles p on p.id=d.owner_id
  join auth.sessions s on s.id=d.session_id and s.user_id=d.owner_id
  where not p.is_blocked and p.deleted_at is null and (s.not_after is null or s.not_after>now()) and (
    (e.kind='offer' and exists(select from public.orders o join public.products pr on pr.id=o.product_id
      where o.id=e.order_id and o.status='searching' and o.driver_id is null and pr.active
      and maisgas_order_chat_private.eligible_offer_driver(o.id,d.owner_id,o.zone_id,o.customer_id)))
    or (d.owner_id=e.recipient and (
      exists(select from public.drivers dr where dr.id=d.owner_id and dr.approval_status::text=e.kind)
      or exists(select from public.orders o where o.id=e.order_id and o.customer_id=d.owner_id
        and o.status::text=case when e.kind='arrived' then 'on_the_way' else e.kind end))));
end $$;
revoke all on function public.claim_gas_push(uuid,text) from public,anon,authenticated;
grant execute on function public.claim_gas_push(uuid,text) to service_role;
revoke all on function public.register_gas_push(text),public.gas_driver_arrived(uuid) from public,anon;
grant execute on function public.register_gas_push(text),public.gas_driver_arrived(uuid) to authenticated;
