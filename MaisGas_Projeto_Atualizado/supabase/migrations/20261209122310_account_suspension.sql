begin;

create schema maisgas_suspension_private;
revoke all on schema maisgas_suspension_private from public,anon,authenticated;

-- Internal audit notes are deliberately not copied into the customer notice.
create table maisgas_suspension_private.notices (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  category text check (category in ('terms','security','other')),
  public_reason text check (char_length(public_reason) between 1 and 500),
  ticket_id uuid unique references public.support_tickets(id) on delete set null
);
alter table maisgas_suspension_private.notices enable row level security;
revoke all on maisgas_suspension_private.notices from public,anon,authenticated;
alter table public.support_tickets drop constraint support_tickets_category_check;
alter table public.support_tickets add constraint support_tickets_category_check
  check(category in ('delay','no_show','change_driver','complaint','other','suspension_appeal'));

create function maisgas_suspension_private.clear_notice()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.is_blocked is distinct from old.is_blocked or new.deleted_at is distinct from old.deleted_at then
    delete from maisgas_suspension_private.notices where user_id=new.id;
  end if;
  return new;
end;
$$;
create trigger clear_suspension_notice after update of is_blocked,deleted_at on public.profiles
for each row execute function maisgas_suspension_private.clear_notice();

alter table public.admin_audit_logs drop constraint admin_audit_logs_action_check;
alter table public.admin_audit_logs add constraint admin_audit_logs_action_check
  check(action in ('approve_driver','reject_driver','block_user','unblock_user','delete_user','update_catalog','send_message','publish_suspension_notice'));

create function public.admin_suspend_account(p_user_id uuid,p_internal_reason text,p_category text,p_public_reason text)
returns boolean language plpgsql security definer set search_path='' as $$
declare
  v_reason text:=regexp_replace(coalesce(p_public_reason,''),'^[[:space:]]+|[[:space:]]+$','','g');
  v_internal text:=regexp_replace(coalesce(p_internal_reason,''),'^[[:space:]]+|[[:space:]]+$','','g');
  v_already_blocked boolean;

begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if p_category is null or p_category not in ('terms','security','other') or char_length(v_reason) not between 1 and 500 then
    raise exception 'public suspension reason required' using errcode='22023';
  end if;
  if char_length(v_internal) not between 1 and 1000 then raise exception 'internal reason required' using errcode='22023'; end if;
  if p_user_id=(select auth.uid()) or exists(select 1 from public.app_admins where user_id=p_user_id) then
    raise exception 'cannot manage this account' using errcode='42501';
  end if;
  select is_blocked into v_already_blocked from public.profiles where id=p_user_id and deleted_at is null for update;
  if not found then raise exception 'account unavailable' using errcode='22023'; end if;
  if v_already_blocked then
    insert into public.admin_audit_logs(admin_id,target_user_id,action,reason)
      values((select auth.uid()),p_user_id,'publish_suspension_notice',v_internal);
  elsif not public.admin_manage_user(p_user_id,'block',v_internal) then
    return false;
  end if;
  insert into maisgas_suspension_private.notices(user_id,category,public_reason) values(p_user_id,p_category,v_reason)
  on conflict(user_id) do update set category=excluded.category,public_reason=excluded.public_reason;
  return true;
end;
$$;

create function public.my_account_access()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_uid uuid:=(select auth.uid()); v_blocked boolean; v_deleted timestamptz; v_notice maisgas_suspension_private.notices%rowtype;
begin
  if v_uid is null then raise exception 'authentication required' using errcode='42501'; end if;
  select p.is_blocked,p.deleted_at into v_blocked,v_deleted from public.profiles p where p.id=v_uid;
  if not found then return jsonb_build_object('state','unavailable'); end if;
  if v_deleted is not null then return jsonb_build_object('state','unavailable'); end if;
  if v_blocked is not true then return jsonb_build_object('state','active'); end if;
  select * into v_notice from maisgas_suspension_private.notices where user_id=v_uid;
  return jsonb_build_object('state','suspended','category',v_notice.category,'reason',v_notice.public_reason,
    'appeal',maisgas_support_private.ticket_json(v_notice.ticket_id,false));
end;
$$;

create function public.submit_suspension_appeal(p_body text)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=(select auth.uid()); v_ticket uuid; v_body text;
begin
  -- Serialize with suspend/unblock. No account or ticket ID can be supplied.
  perform 1 from public.profiles where id=v_uid and is_blocked and deleted_at is null for update;
  if not found then raise exception 'no active suspension' using errcode='42501'; end if;
  select ticket_id into v_ticket from maisgas_suspension_private.notices where user_id=v_uid;
  if v_ticket is not null then return v_ticket; end if;
  v_body:=maisgas_support_private.normalized_body(p_body);
  insert into public.support_tickets(requester_id,category) values(v_uid,'suspension_appeal') returning id into v_ticket;
  insert into public.support_ticket_messages(ticket_id,author_id,from_team,body) values(v_ticket,v_uid,false,v_body);
  insert into maisgas_suspension_private.notices(user_id,ticket_id) values(v_uid,v_ticket)
  on conflict(user_id) do update set ticket_id=excluded.ticket_id;
  return v_ticket;
end;
$$;

revoke all on function public.admin_suspend_account(uuid,text,text,text),public.my_account_access(),
  public.submit_suspension_appeal(text) from public,anon,authenticated;
grant execute on function public.admin_suspend_account(uuid,text,text,text),public.my_account_access(),
  public.submit_suspension_appeal(text) to authenticated;

-- Own profile lookup remains available to older apps; edits are denied.
create policy "Active profile edits only" on public.profiles as restrictive for update to authenticated
  using ((select public.is_current_profile_active())) with check ((select public.is_current_profile_active()));
-- Catalog and public links remain public for signed-out visitors, not a signed-in suspended session.
create policy "Active signed-in catalog accounts" on public.products as restrictive for all to authenticated
  using ((select public.is_current_profile_active())) with check ((select public.is_current_profile_active()));
create policy "Active signed-in catalog accounts" on public.zones as restrictive for all to authenticated
  using ((select public.is_current_profile_active())) with check ((select public.is_current_profile_active()));

-- Existing restrictive policies cover orders, addresses, drivers, GPS and
-- Storage. Older SECURITY DEFINER RPCs require a separate server-side guard.
create function maisgas_suspension_private.require_active_account()
returns void language plpgsql set search_path='' as $$
begin
  if public.is_current_profile_active() is not true then
    raise exception 'active account required' using errcode='42501';
  end if;
end;
$$;
revoke all on all functions in schema maisgas_suspension_private from public,anon,authenticated;

alter function public.accept_order(uuid) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.accept_order(uuid) from public,anon,authenticated;
create function public.accept_order(p_order_id uuid)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.accept_order(p_order_id);
end
$body$;
revoke all on function public.accept_order(uuid) from public,anon,authenticated;
grant execute on function public.accept_order(uuid) to authenticated;

alter function public.advance_delivery(uuid,public.order_status) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.advance_delivery(uuid,public.order_status) from public,anon,authenticated;
create function public.advance_delivery(p_order_id uuid, p_next_status public.order_status)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.advance_delivery(p_order_id,p_next_status);
end
$body$;
revoke all on function public.advance_delivery(uuid,public.order_status) from public,anon,authenticated;
grant execute on function public.advance_delivery(uuid,public.order_status) to authenticated;

alter function public.cancel_order(uuid) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.cancel_order(uuid) from public,anon,authenticated;
create function public.cancel_order(p_order_id uuid)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.cancel_order(p_order_id);
end
$body$;
revoke all on function public.cancel_order(uuid) from public,anon,authenticated;
grant execute on function public.cancel_order(uuid) to authenticated;

alter function public.confirm_order(uuid) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.confirm_order(uuid) from public,anon,authenticated;
create function public.confirm_order(p_order_id uuid)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.confirm_order(p_order_id);
end
$body$;
revoke all on function public.confirm_order(uuid) from public,anon,authenticated;
grant execute on function public.confirm_order(uuid) to authenticated;

alter function public.create_order(text,integer,text,jsonb,public.payment_method) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.create_order(text,integer,text,jsonb,public.payment_method) from public,anon,authenticated;
create function public.create_order(p_product_id text, p_quantity integer, p_zone_id text, p_address jsonb, p_payment_method public.payment_method DEFAULT 'cash'::public.payment_method)
returns TABLE(order_id uuid, confirmation_code text, gas_price integer, delivery_fee integer, total integer) language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return query select * from maisgas_suspension_private.create_order(p_product_id,p_quantity,p_zone_id,p_address,p_payment_method);
end
$body$;
revoke all on function public.create_order(text,integer,text,jsonb,public.payment_method) from public,anon,authenticated;
grant execute on function public.create_order(text,integer,text,jsonb,public.payment_method) to authenticated;

alter function public.create_order(text,integer,uuid,public.payment_method) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.create_order(text,integer,uuid,public.payment_method) from public,anon,authenticated;
create function public.create_order(p_product_id text, p_quantity integer, p_address_id uuid, p_payment public.payment_method)
returns uuid language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.create_order(p_product_id,p_quantity,p_address_id,p_payment);
end
$body$;
revoke all on function public.create_order(text,integer,uuid,public.payment_method) from public,anon,authenticated;
grant execute on function public.create_order(text,integer,uuid,public.payment_method) to authenticated;

alter function public.mark_order_out_of_stock(uuid) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.mark_order_out_of_stock(uuid) from public,anon,authenticated;
create function public.mark_order_out_of_stock(p_order_id uuid)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.mark_order_out_of_stock(p_order_id);
end
$body$;
revoke all on function public.mark_order_out_of_stock(uuid) from public,anon,authenticated;
grant execute on function public.mark_order_out_of_stock(uuid) to authenticated;

alter function public.rate_order(uuid,integer,text) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.rate_order(uuid,integer,text) from public,anon,authenticated;
create function public.rate_order(p_order_id uuid, p_rating integer, p_comment text DEFAULT NULL::text)
returns void language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  perform maisgas_suspension_private.rate_order(p_order_id,p_rating,p_comment);
end
$body$;
revoke all on function public.rate_order(uuid,integer,text) from public,anon,authenticated;
grant execute on function public.rate_order(uuid,integer,text) to authenticated;

alter function public.register_driver(text,text,text,text,text,text,text,boolean) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.register_driver(text,text,text,text,text,text,text,boolean) from public,anon,authenticated;
create function public.register_driver(p_name text, p_plate text, p_vehicle text, p_identity text, p_bi_path text, p_licence_path text, p_vehicle_path text, p_training boolean)
returns void language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  perform maisgas_suspension_private.register_driver(p_name,p_plate,p_vehicle,p_identity,p_bi_path,p_licence_path,p_vehicle_path,p_training);
end
$body$;
revoke all on function public.register_driver(text,text,text,text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.register_driver(text,text,text,text,text,text,text,boolean) to authenticated;

alter function public.request_driver_registration(text,text,text,text,text,text,text) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.request_driver_registration(text,text,text,text,text,text,text) from public,anon,authenticated;
create function public.request_driver_registration(p_plate text, p_vehicle text, p_identity_number text, p_phone text, p_doc_bi_path text, p_doc_licence_path text, p_doc_vehicle_path text)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.request_driver_registration(p_plate,p_vehicle,p_identity_number,p_phone,p_doc_bi_path,p_doc_licence_path,p_doc_vehicle_path);
end
$body$;
revoke all on function public.request_driver_registration(text,text,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.request_driver_registration(text,text,text,text,text,text,text) to authenticated;

alter function public.set_order_status(uuid,public.order_status) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.set_order_status(uuid,public.order_status) from public,anon,authenticated;
create function public.set_order_status(p_order_id uuid, p_status public.order_status)
returns void language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  perform maisgas_suspension_private.set_order_status(p_order_id,p_status);
end
$body$;
revoke all on function public.set_order_status(uuid,public.order_status) from public,anon,authenticated;
grant execute on function public.set_order_status(uuid,public.order_status) to authenticated;

alter function public.submit_order_rating(uuid,integer,text) set schema maisgas_suspension_private;
revoke all on function maisgas_suspension_private.submit_order_rating(uuid,integer,text) from public,anon,authenticated;
create function public.submit_order_rating(p_order_id uuid, p_rating integer, p_comment text DEFAULT ''::text)
returns boolean language plpgsql security definer set search_path='' as $body$
begin
  perform maisgas_suspension_private.require_active_account();
  return maisgas_suspension_private.submit_order_rating(p_order_id,p_rating,p_comment);
end
$body$;
revoke all on function public.submit_order_rating(uuid,integer,text) from public,anon,authenticated;
grant execute on function public.submit_order_rating(uuid,integer,text) to authenticated;


-- Zone-refresh is an internal maintenance routine, not a client action.
revoke execute on function public.refresh_zone_activity() from public,anon,authenticated;
notify pgrst,'reload schema';
commit;
