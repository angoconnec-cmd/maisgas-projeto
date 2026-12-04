-- +Gas: verificacao e preparacao minima do acesso do aplicativo.
-- Este script nao apaga tabelas nem dados.

-- 1) Verificar se existem produtos e zonas utilizaveis.
select id, name, size, price
from public.products
where active = true
order by size;

select id, province, name, availability, delivery_fee
from public.zones
where active = true;

-- 2) Ativar RLS nas tabelas usadas pelo aplicativo.
alter table public.products enable row level security;
alter table public.zones enable row level security;
alter table public.profiles enable row level security;
alter table public.orders enable row level security;

-- 3) Criar politicas somente se ainda nao existirem.
do $$
begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'products' and policyname = 'products_public_read_active') then
    create policy products_public_read_active on public.products
      for select using (active = true);
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'zones' and policyname = 'zones_public_read_active') then
    create policy zones_public_read_active on public.zones
      for select using (active = true);
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'profiles' and policyname = 'profiles_own_read') then
    create policy profiles_own_read on public.profiles
      for select using (id = auth.uid());
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'profiles' and policyname = 'profiles_own_insert') then
    create policy profiles_own_insert on public.profiles
      for insert with check (id = auth.uid());
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'profiles' and policyname = 'profiles_own_update') then
    create policy profiles_own_update on public.profiles
      for update using (id = auth.uid()) with check (id = auth.uid());
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'orders' and policyname = 'orders_customer_insert') then
    create policy orders_customer_insert on public.orders
      for insert with check (customer_id = auth.uid());
  end if;

  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'orders' and policyname = 'orders_customer_or_driver_read') then
    create policy orders_customer_or_driver_read on public.orders
      for select using (customer_id = auth.uid() or driver_id = auth.uid());
  end if;
end
$$;

-- 4) Confirmar as politicas depois da execucao.
select tablename, policyname, cmd
from pg_policies
where schemaname = 'public'
  and tablename in ('products', 'zones', 'profiles', 'orders')
order by tablename, policyname;
