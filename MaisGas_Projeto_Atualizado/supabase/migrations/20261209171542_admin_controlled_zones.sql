-- A zone's active flag is an administrator decision, never a presence metric.
-- Existing zone flags, fees, assigned deliveries and driver profiles are preserved.
begin;

drop trigger if exists refresh_zone_activity_after_driver_change on public.drivers;
drop trigger if exists refresh_zone_activity_after_zone_availability_change on public.zones;
drop trigger if exists refresh_zone_activity_after_zone_insert on public.zones;

-- Compatibility for an old maintenance caller. No callers may derive active
-- from heartbeat data after this migration.
create or replace function public.refresh_zone_activity()
returns void language plpgsql security invoker set search_path='' as $$
begin
  return;
end;
$$;
revoke execute on function public.refresh_zone_activity() from public,anon,authenticated;

drop policy if exists "Anyone can read active zones" on public.zones;
drop policy if exists "Approved drivers read all zones" on public.zones;
drop policy if exists zones_read on public.zones;
drop policy if exists zones_public_read_active on public.zones;
create policy "Customers and drivers read permitted Namibe zones" on public.zones
  for select to anon,authenticated
  using (active and province='Namibe' and availability <> 'unavailable');
-- Preserve the existing admin-read and signed-in account policies. Writes by
-- the admin UI still use the existing audited RPC, not direct client DML.
revoke insert,update,delete on public.zones from public,anon,authenticated;

create or replace function public.set_driver_operating_zone(p_zone_id text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  if not public.is_current_profile_active() then raise exception 'account blocked'; end if;
  if not exists (select 1 from public.drivers d
    where d.id=(select auth.uid()) and d.approval_status='approved')
    then raise exception 'approved driver required'; end if;
  if not exists (select 1 from public.zones z where z.id=p_zone_id
    and z.active and z.province='Namibe' and z.availability <> 'unavailable')
    then raise exception 'zone unavailable'; end if;
  update public.drivers d set operating_zone_id=p_zone_id
  where d.id=(select auth.uid()) and d.approval_status='approved';
  return found;
end;
$$;

create or replace function public.set_driver_online(p_online boolean)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  if not public.is_current_profile_active() then raise exception 'account blocked'; end if;
  update public.drivers d
  set online=p_online, last_seen_at=case when p_online then now() else null end
  where d.id=(select auth.uid()) and d.approval_status='approved'
    and (not p_online or exists(select 1 from public.zones z
      where z.id=d.operating_zone_id and z.active and z.province='Namibe'
        and z.availability <> 'unavailable'));
  return found;
end;
$$;
revoke execute on function public.set_driver_operating_zone(text),public.set_driver_online(boolean) from public,anon;
grant execute on function public.set_driver_operating_zone(text),public.set_driver_online(boolean) to authenticated;

-- Both offer listings and order acceptance use this existing private helper.
-- Do not affect the completion/tracking of deliveries already assigned.
create or replace function maisgas_order_chat_private.eligible_offer_driver(
  p_order_id uuid,p_driver_id uuid,p_zone_id text,p_customer_id uuid
) returns boolean language sql stable set search_path='' as $$
  select p_driver_id<>p_customer_id and exists(
    select 1 from public.drivers d join public.zones z on z.id=d.operating_zone_id
    where d.id=p_driver_id and d.approval_status='approved'
      and d.online and d.operating_zone_id=p_zone_id
      and z.active and z.province='Namibe' and z.availability <> 'unavailable'
      and public.maisgas_has_contact_profile(d.id)
  ) and not exists(
    select 1 from public.order_requeue_driver_exclusions x
    where x.order_id=p_order_id and x.driver_id=p_driver_id
  );
$$;
revoke all on function maisgas_order_chat_private.eligible_offer_driver(uuid,uuid,text,uuid)
  from public,anon,authenticated;

-- Covers both existing order RPCs, including old saved addresses, without
-- touching any existing order or changing order updates.
create or replace function public.maisgas_require_permitted_new_order_zone()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.zones z where z.id=new.zone_id and z.active
    and z.province='Namibe' and z.availability <> 'unavailable' for share;
  if not found then raise exception 'zone_unavailable'; end if;
  return new;
end;
$$;
revoke execute on function public.maisgas_require_permitted_new_order_zone() from public,anon,authenticated;
create trigger maisgas_require_permitted_new_order_zone
  before insert on public.orders
  for each row execute function public.maisgas_require_permitted_new_order_zone();

notify pgrst,'reload schema';
commit;
