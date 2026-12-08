-- Apply before releasing the guided driver registration screen.
create or replace function public.submit_driver_application(
  p_name text, p_phone text, p_plate text, p_vehicle text, p_identity text,
  p_bi_path text, p_licence_path text, p_vehicle_path text, p_training boolean
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_phone text := regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
begin
  if v_uid is null or not public.is_current_profile_active() then
    raise exception 'active account required';
  end if;
  if length(v_phone) = 12 and left(v_phone,3) = '244' then
    v_phone := substring(v_phone from 4);
  end if;
  if v_phone !~ '^9[0-9]{8}$' then raise exception 'invalid phone'; end if;
  perform 1 from public.profiles where id=v_uid for update;
  if exists (select 1 from public.drivers where id=v_uid and approval_status in ('pending','approved')) then
    return;
  end if;
  if p_bi_path is null or p_licence_path is null or p_vehicle_path is null
    or p_bi_path not like v_uid::text || '/driver-docs/%'
    or p_licence_path not like v_uid::text || '/driver-docs/%'
    or p_vehicle_path not like v_uid::text || '/driver-docs/%' then
    raise exception 'invalid document path';
  end if;
  if (select count(*) from storage.objects where bucket_id='private-delivery-files'
    and owner_id=v_uid::text and name in (p_bi_path,p_licence_path,p_vehicle_path)) <> 3 then
    raise exception 'three uploaded documents required';
  end if;
  perform public.register_driver(trim(p_name),trim(p_plate),p_vehicle,trim(p_identity),
    p_bi_path,p_licence_path,p_vehicle_path,p_training);
  update public.profiles set phone=v_phone where id=v_uid;
  update public.drivers set online=false where id=v_uid;
end;
$$;
revoke all on function public.submit_driver_application(text,text,text,text,text,text,text,text,boolean) from public,anon;
grant execute on function public.submit_driver_application(text,text,text,text,text,text,text,text,boolean) to authenticated;
