create or replace function public.admin_save_catalog(p_table text, p_id text, p_values jsonb, p_create boolean)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  if not public.is_app_admin() or not public.is_current_profile_active() then raise exception 'admin access required'; end if;
  if length(trim(coalesce(p_id,'')))=0 or length(trim(coalesce(p_values->>'name','')))=0 then raise exception 'name and id required'; end if;
  if p_table='products' then
    if (p_values->>'size')::integer not between 1 and 32767 or (p_values->>'price')::integer < 0
      or p_values->>'size' is null or p_values->>'price' is null then raise exception 'invalid product'; end if;
    if p_create then
      insert into public.products(id,name,size,price,active) values(p_id,trim(p_values->>'name'),(p_values->>'size')::smallint,(p_values->>'price')::integer,coalesce((p_values->>'active')::boolean,false));
    else
      update public.products set name=trim(p_values->>'name'),size=(p_values->>'size')::smallint,price=(p_values->>'price')::integer,active=coalesce((p_values->>'active')::boolean,false) where id=p_id;
      if not found then raise exception 'product not found'; end if;
    end if;
  elsif p_table='zones' then
    if length(trim(coalesce(p_values->>'province','')))=0 or p_values->>'delivery_fee' is null or (p_values->>'delivery_fee')::integer<0 then raise exception 'invalid zone'; end if;
    if p_create then
      insert into public.zones(id,name,province,delivery_fee,active) values(p_id,trim(p_values->>'name'),trim(p_values->>'province'),(p_values->>'delivery_fee')::integer,coalesce((p_values->>'active')::boolean,false));
    else
      update public.zones set name=trim(p_values->>'name'),province=trim(p_values->>'province'),delivery_fee=(p_values->>'delivery_fee')::integer,active=coalesce((p_values->>'active')::boolean,false) where id=p_id;
      if not found then raise exception 'zone not found'; end if;
    end if;
  else raise exception 'unsupported catalog';
  end if;
  return true;
end;
$$;
create or replace function public.admin_review_driver(p_id uuid,p_approved boolean,p_reason text default null)
returns boolean language plpgsql security definer set search_path='' as $$
declare d public.drivers%rowtype;
begin
  if not public.is_app_admin() or not public.is_current_profile_active() then raise exception 'admin access required'; end if;
  if p_approved is null then raise exception 'decision required'; end if;
  select * into d from public.drivers where id=p_id for update;
  if not found or d.approval_status <> 'pending' then raise exception 'pending registration required'; end if;
  if p_approved and (not coalesce(d.training_completed,false) or d.doc_bi_path is null or d.doc_licence_path is null or d.doc_vehicle_path is null) then raise exception 'incomplete registration'; end if;
  if not p_approved and length(trim(coalesce(p_reason,'')))=0 then raise exception 'reason required'; end if;
  update public.drivers set approval_status=case when p_approved then 'approved'::public.approval_status else 'rejected'::public.approval_status end,
    rejection_reason=case when p_approved then null else trim(p_reason) end,online=false where id=p_id;
  return true;
end;
$$;
revoke all on function public.admin_save_catalog(text,text,jsonb,boolean) from public,anon;
revoke all on function public.admin_review_driver(uuid,boolean,text) from public,anon;
grant execute on function public.admin_save_catalog(text,text,jsonb,boolean) to authenticated;
grant execute on function public.admin_review_driver(uuid,boolean,text) to authenticated;
