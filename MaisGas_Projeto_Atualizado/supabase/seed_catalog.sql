-- Dados iniciais do catalogo +Gas.
-- Insere exemplos sem apagar os registros existentes.

-- O lancamento inicial sera apenas no Namibe.
update public.zones
set active = false
where province <> 'Namibe';

insert into public.zones (id, province, name, delivery_fee, availability, active)
values
  ('namibe-moise-kapenda', 'Namibe', 'Moise Kapenda', 0, 'available', true),
  ('namibe-tinomi', 'Namibe', 'Tiro e Tinomi', 0, 'available', true),
  ('namibe-sacomar', 'Namibe', 'Sacomar', 0, 'available', true)
on conflict (id) do update set
  province = excluded.province,
  name = excluded.name,
  delivery_fee = excluded.delivery_fee,
  availability = excluded.availability,
  active = excluded.active;

insert into public.products (id, size, name, price, active)
values
  ('sonangol-6kg', 6, 'Sonangol Butano 6kg', 1800, true),
  ('sonangol-12kg', 12, 'Sonangol Butano 12kg', 3200, true),
  ('sonangol-51kg', 51, 'Sonangol Butano 51kg', 12500, true)
on conflict (id) do update set
  size = excluded.size,
  name = excluded.name,
  price = excluded.price,
  active = excluded.active;

select id, province, name, delivery_fee, availability
from public.zones
where active = true
order by name;

select id, size, name, price
from public.products
where active = true
order by size;
