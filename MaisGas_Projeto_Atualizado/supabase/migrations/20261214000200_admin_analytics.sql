create or replace function public.admin_sales_days(p_days integer)
returns table(day date, deliveries bigint, gross bigint, fees bigint)
language plpgsql stable security definer set search_path='' as $$
declare today date := (now() at time zone 'Africa/Luanda')::date;
begin
  if not public.is_app_admin() then raise exception 'admin required' using errcode='42501'; end if;
  if p_days is null or p_days not in (7,30) then raise exception 'invalid range'; end if;
  return query
  select today-i, count(o.id), coalesce(sum(o.total),0), coalesce(sum(o.delivery_fee),0)
  from generate_series(0,p_days-1) i
  left join public.orders o on o.status='delivered'
    and o.delivered_at >= ((today-i)::timestamp at time zone 'Africa/Luanda')
    and o.delivered_at < ((today-i+1)::timestamp at time zone 'Africa/Luanda')
  group by i order by i desc;
end $$;

create or replace function public.admin_delivery_positions()
returns table(driver_id uuid, display_name text, latitude double precision, longitude double precision, updated_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_app_admin() then raise exception 'admin required' using errcode='42501'; end if;
  return query select distinct on (d.id) d.id,p.name::text,l.latitude::double precision,l.longitude::double precision,l.updated_at
  from public.driver_locations l
  join public.orders o on o.id=l.order_id and o.driver_id=l.driver_id
  join public.drivers d on d.id=o.driver_id
  join public.profiles p on p.id=d.id
  where o.status in ('accepted','buying','on_the_way') and d.approval_status='approved'
    and not p.is_blocked and p.deleted_at is null
    and l.updated_at between now()-interval '120 seconds' and now()
    and l.latitude between -90 and 90 and l.longitude between -180 and 180
  order by d.id,l.updated_at desc;
end $$;
revoke all on function public.admin_sales_days(integer),public.admin_delivery_positions() from public,anon;
grant execute on function public.admin_sales_days(integer),public.admin_delivery_positions() to authenticated;
