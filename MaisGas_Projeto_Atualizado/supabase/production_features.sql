-- Funcionalidades de produção: moradas, localização, notificações, fotos e ganhos.
create extension if not exists pgcrypto;

create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  label text not null, street text not null, reference text default '', latitude double precision, longitude double precision,
  created_at timestamptz not null default now()
);
create table if not exists public.driver_locations (
  order_id uuid primary key references public.orders(id) on delete cascade, driver_id uuid not null references auth.users(id),
  latitude double precision not null, longitude double precision not null, updated_at timestamptz not null default now()
);
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  order_id uuid references public.orders(id) on delete cascade, title text not null, body text not null,
  read_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.earnings (
  id uuid primary key default gen_random_uuid(), driver_id uuid not null references auth.users(id), order_id uuid references public.orders(id),
  amount integer not null, status text not null default 'pending', created_at timestamptz not null default now()
);
alter table public.orders add column if not exists delivery_code text;
alter table public.orders add column if not exists delivery_code_verified_at timestamptz;
alter table public.orders add column if not exists delivery_photo_url text;
alter table public.orders add column if not exists driver_id uuid references auth.users(id);

update public.orders set delivery_code = lpad((floor(random() * 10000))::int::text, 4, '0') where delivery_code is null;
alter table public.orders alter column delivery_code set default lpad((floor(random() * 10000))::int::text, 4, '0');

create or replace function public.verify_delivery_code(p_order_id uuid, p_code text)
returns boolean language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  update public.orders set delivery_code_verified_at = now(), status = 'delivered'
  where id = p_order_id and delivery_code = p_code and (customer_id = auth.uid() or driver_id = auth.uid())
  returning true into ok;
  return coalesce(ok, false);
end; $$;

alter table public.addresses enable row level security;
alter table public.driver_locations enable row level security;
alter table public.notifications enable row level security;
alter table public.earnings enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'addresses' and policyname = 'addresses_own_all') then create policy addresses_own_all on public.addresses for all using (user_id = auth.uid()) with check (user_id = auth.uid()); end if;
  if not exists (select 1 from pg_policies where tablename = 'driver_locations' and policyname = 'locations_order_participants') then create policy locations_order_participants on public.driver_locations for all using (driver_id = auth.uid() or exists (select 1 from orders o where o.id = order_id and o.customer_id = auth.uid())); end if;
  if not exists (select 1 from pg_policies where tablename = 'notifications' and policyname = 'notifications_own_read') then create policy notifications_own_read on public.notifications for select using (user_id = auth.uid()); end if;
  if not exists (select 1 from pg_policies where tablename = 'earnings' and policyname = 'earnings_driver_read') then create policy earnings_driver_read on public.earnings for select using (driver_id = auth.uid()); end if;
end $$;

insert into storage.buckets (id, name, public) values ('delivery-photos', 'delivery-photos', true) on conflict (id) do nothing;
create policy if not exists delivery_photos_authenticated_upload on storage.objects for insert to authenticated with check (bucket_id = 'delivery-photos');
create policy if not exists delivery_photos_public_read on storage.objects for select using (bucket_id = 'delivery-photos');

alter table public.addresses replica identity full;
alter table public.driver_locations replica identity full;
alter table public.notifications replica identity full;
