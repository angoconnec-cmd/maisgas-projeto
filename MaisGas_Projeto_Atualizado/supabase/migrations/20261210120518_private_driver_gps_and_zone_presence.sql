-- Customers see an assigned driver's coordinates only while the order is on the way.
-- Preserve support/admin access and the assigned driver's ability to read their own fix.
alter policy "Current participants read order driver location"
  on public.driver_locations to authenticated
  using (
    (select public.is_app_admin()) or exists (
      select 1 from public.orders o
      where o.id = driver_locations.order_id
        and o.driver_id = driver_locations.driver_id
        and (
          (o.driver_id = (select auth.uid()) and o.status in ('accepted','buying','on_the_way'))
          or (o.customer_id = (select auth.uid()) and o.status = 'on_the_way')
        )
    )
  );

-- Only a boolean leaves the server: no identity, count, or coordinates.
create schema maisgas_zone_presence_private;
revoke all on schema maisgas_zone_presence_private from public, anon, authenticated;
grant usage on schema maisgas_zone_presence_private to authenticated;

create function maisgas_zone_presence_private.has_online_drivers(p_zone_id text)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and public.is_current_profile_active() and exists (
    select 1
    from public.zones z
    join public.drivers d on d.operating_zone_id = z.id
    join public.profiles p on p.id = d.id
    where z.id = p_zone_id and z.active and z.province = 'Namibe'
      and z.availability <> 'unavailable'
      and d.approval_status = 'approved' and d.online
      and d.last_seen_at > now() - interval '2 minutes'
      and not p.is_blocked and p.deleted_at is null
  );
$$;
revoke all on function maisgas_zone_presence_private.has_online_drivers(text) from public, anon, authenticated;
grant execute on function maisgas_zone_presence_private.has_online_drivers(text) to authenticated;

create function public.has_online_drivers_in_zone(p_zone_id text)
returns boolean language sql stable security invoker set search_path = '' as $$
  select maisgas_zone_presence_private.has_online_drivers(p_zone_id);
$$;
revoke all on function public.has_online_drivers_in_zone(text) from public, anon, authenticated;
grant execute on function public.has_online_drivers_in_zone(text) to authenticated;
