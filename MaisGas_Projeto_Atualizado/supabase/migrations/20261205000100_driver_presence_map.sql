-- Online driver presence for the customer map. Apply manually after review;
-- this migration is intentionally not executed against production.
create table if not exists public.driver_presence_locations (
  driver_id uuid primary key references public.drivers(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  updated_at timestamptz not null default now()
);
alter table public.driver_presence_locations enable row level security;
revoke all on public.driver_presence_locations from anon, authenticated;

create or replace function public.publish_driver_presence(
  p_latitude double precision, p_longitude double precision
) returns boolean language plpgsql security definer set search_path = public as $$
begin
  if p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'invalid coordinates';
  end if;
  update drivers set last_seen_at = now()
    where id = auth.uid() and approval_status = 'approved' and online = true;
  if not found then return false; end if;
  insert into driver_presence_locations(driver_id, latitude, longitude, updated_at)
    values (auth.uid(), p_latitude, p_longitude, now())
    on conflict (driver_id) do update set latitude=excluded.latitude,
      longitude=excluded.longitude, updated_at=now();
  return true;
end; $$;

create or replace function public.list_online_drivers(
  p_latitude double precision, p_longitude double precision
) returns table(id uuid, display_name text, latitude double precision,
  longitude double precision, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select d.id, coalesce(nullif(trim(p.name), ''), 'Entregador')::text,
    l.latitude, l.longitude, l.updated_at
  from drivers d join profiles p on p.id=d.id
    join driver_presence_locations l on l.driver_id=d.id
  where d.approval_status='approved' and d.online=true
    and d.last_seen_at > now() - interval '120 seconds'
    and l.updated_at > now() - interval '120 seconds'
    and p_latitude between -90 and 90 and p_longitude between -180 and 180
    and 6371000 * acos(least(1.0, greatest(-1.0,
      sin(radians(p_latitude)) * sin(radians(l.latitude)) +
      cos(radians(p_latitude)) * cos(radians(l.latitude)) *
      cos(radians(l.longitude - p_longitude))))) <= 5000;
$$;
revoke all on function public.publish_driver_presence(double precision,double precision) from public;
revoke all on function public.list_online_drivers(double precision,double precision) from public;
grant execute on function public.publish_driver_presence(double precision,double precision) to authenticated;
grant execute on function public.list_online_drivers(double precision,double precision) to authenticated;
