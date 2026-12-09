begin;

create schema maisgas_account_removal_private;
revoke all on schema maisgas_account_removal_private from public,anon,authenticated;

-- Limit deletion to accounts with no operational dependencies. This checks
-- Storage metadata only; object bytes must be handled via the Storage API.
create function maisgas_account_removal_private.eligibility(p_user_id uuid)
returns text language plpgsql stable set search_path='' as $$
declare v_blocked boolean;
begin
  if p_user_id is null or p_user_id=(select auth.uid())
    or exists(select 1 from public.app_admins where user_id=p_user_id) then
    return 'protected';
  end if;
  select p.is_blocked into v_blocked from public.profiles p where p.id=p_user_id;
  if not found then return 'unavailable'; end if;
  if v_blocked is not true then return 'suspend_first'; end if;
  if exists(select 1 from public.orders where customer_id=p_user_id or driver_id=p_user_id)
    or exists(select 1 from public.order_conversation_messages where sender_id=p_user_id or recipient_id=p_user_id)
    or exists(select 1 from public.driver_locations where driver_id=p_user_id)
    or exists(select 1 from public.order_requeue_driver_exclusions where driver_id=p_user_id)
  then return 'orders'; end if;
  if exists(select 1 from public.support_tickets where requester_id=p_user_id and status in ('open','in_progress'))
  then return 'open_support'; end if;
  if exists(
    select 1 from storage.objects o
    where o.owner_id=p_user_id::text or o.owner=p_user_id or p_user_id::text=any(string_to_array(o.name,'/'))
    or exists(select 1 from public.profiles p where p.id=p_user_id and o.name=p.avatar_path)
    or exists(select 1 from public.drivers d where d.id=p_user_id and o.name in (d.doc_bi_path,d.doc_licence_path,d.doc_vehicle_path))
  ) or exists(
    select 1 from storage.s3_multipart_uploads s
    where s.owner_id=p_user_id::text or p_user_id::text=any(string_to_array(s.key,'/'))
  ) then return 'files'; end if;
  return 'ready';
end;
$$;
revoke all on function maisgas_account_removal_private.eligibility(uuid) from public,anon,authenticated;

create function public.admin_account_deletion_status(p_user_id uuid)
returns text language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  return maisgas_account_removal_private.eligibility(p_user_id);
end;
$$;

create function public.admin_delete_account_permanently(p_user_id uuid,p_confirmation text,p_reason text)
returns text language plpgsql security definer set search_path='' as $$
declare
  v_reason text:=regexp_replace(coalesce(p_reason,''),'^[[:space:]]+|[[:space:]]+$','','g');
  v_status text;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if p_user_id is null or p_user_id=(select auth.uid()) then return 'protected'; end if;
  if p_confirmation is distinct from ('ELIMINAR '||upper(right(p_user_id::text,8)))
    or char_length(v_reason) not between 1 and 500 then
    raise exception 'exact confirmation and reason required' using errcode='22023';
  end if;

  -- Acquire locks in the same order as the suspension/support workflow.
  -- The foreign keys prevent new order associations during an eligible deletion.
  perform 1 from public.profiles where id=p_user_id for update;
  if not found then return 'unavailable'; end if;
  perform 1 from auth.users where id=p_user_id for update;
  if not found then return 'unavailable'; end if;
  perform 1 from public.drivers where id=p_user_id for update;
  v_status:=maisgas_account_removal_private.eligibility(p_user_id);
  if v_status<>'ready' then return v_status; end if;

  -- Existing FKs cascade sign-ins/identities, profile, saved addresses,
  -- application data and personal inbox/support. No Storage or order deletes.
  delete from auth.users where id=p_user_id;
  if not found then return 'unavailable'; end if;
  insert into public.admin_audit_logs(admin_id,target_user_id,action,reason,target_ref)
    values((select auth.uid()),p_user_id,'delete_user',v_reason,'permanent');
  return 'deleted';
end;
$$;

revoke all on function public.admin_account_deletion_status(uuid),
  public.admin_delete_account_permanently(uuid,text,text) from public,anon,authenticated;
grant execute on function public.admin_account_deletion_status(uuid),
  public.admin_delete_account_permanently(uuid,text,text) to authenticated;
notify pgrst,'reload schema';
commit;
