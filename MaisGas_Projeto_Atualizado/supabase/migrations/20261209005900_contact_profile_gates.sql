-- Apply only once the frontend profile editor is live.
-- Existing assigned deliveries do not change and remain operable.
begin;

create function public.maisgas_check_order_contact_profiles()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- Both create_order variants (and any allowed direct insert) reach here.
  if tg_op = 'INSERT' then
    if not public.maisgas_has_contact_profile(new.customer_id) or
      (new.driver_id is not null and not public.maisgas_has_contact_profile(new.driver_id)) then
      raise exception 'profile_incomplete';
    end if;
    return new;
  end if;
  if (new.customer_id is distinct from old.customer_id and
      not public.maisgas_has_contact_profile(new.customer_id)) or
     (new.driver_id is not null and new.driver_id is distinct from old.driver_id and
      not public.maisgas_has_contact_profile(new.driver_id)) then
    raise exception 'profile_incomplete';
  end if;
  return new;
end;
$$;
create trigger maisgas_order_requires_contact_profile
  before insert or update of customer_id, driver_id on public.orders
  for each row execute function public.maisgas_check_order_contact_profiles();

create function public.maisgas_check_new_driver_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if not public.maisgas_has_contact_profile(new.id) then raise exception 'profile_incomplete'; end if;
    return new;
  end if;
  if (new.online and not old.online) or
     (new.approval_status = 'pending' and old.approval_status = 'rejected') then
    if not public.maisgas_has_contact_profile(new.id) then raise exception 'profile_incomplete'; end if;
  end if;
  return new;
end;
$$;
create trigger maisgas_driver_requires_contact_profile
  before insert or update of online, approval_status on public.drivers
  for each row execute function public.maisgas_check_new_driver_profile();

revoke all on function public.maisgas_check_order_contact_profiles() from public, anon, authenticated;
revoke all on function public.maisgas_check_new_driver_profile() from public, anon, authenticated;

commit;
