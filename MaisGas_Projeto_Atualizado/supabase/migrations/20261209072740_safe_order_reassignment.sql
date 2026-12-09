-- Support can reopen an accepted delivery only before pickup/purchase.
-- There is no manual assignment: normal, same-zone driver offers resume.
begin;

create table public.order_requeue_driver_exclusions (
  order_id uuid not null references public.orders(id) on delete cascade,
  driver_id uuid not null,
  created_at timestamptz not null default clock_timestamp(),
  primary key(order_id,driver_id)
);
alter table public.order_requeue_driver_exclusions enable row level security;
revoke all on public.order_requeue_driver_exclusions from public,anon,authenticated;

alter table public.admin_audit_logs drop constraint admin_audit_logs_action_check;
alter table public.admin_audit_logs add constraint admin_audit_logs_action_check
  check(action in ('approve_driver','reject_driver','block_user','unblock_user',
    'delete_user','update_catalog','send_message','review_order_conversation','requeue_order'));
alter table public.admin_order_events drop constraint admin_order_events_event_check;
alter table public.admin_order_events add constraint admin_order_events_event_check
  check(event in ('created','assigned','buying','on_the_way','delivered','cancelled','out_of_stock','requeued'));

create function maisgas_order_chat_private.eligible_offer_driver(
  p_order_id uuid,p_driver_id uuid,p_zone_id text,p_customer_id uuid
) returns boolean language sql stable set search_path='' as $$
  select p_driver_id<>p_customer_id and exists(
    select 1 from public.drivers d
    where d.id=p_driver_id and d.approval_status='approved'
      and d.online and d.operating_zone_id=p_zone_id
      and public.maisgas_has_contact_profile(d.id)
  ) and not exists(
    select 1 from public.order_requeue_driver_exclusions x
    where x.order_id=p_order_id and x.driver_id=p_driver_id
  );
$$;
revoke all on function maisgas_order_chat_private.eligible_offer_driver(uuid,uuid,text,uuid)
  from public,anon,authenticated;

create function public.admin_support_requeue_order(
  p_order_id uuid,p_expected_driver_id uuid,p_reason text,p_confirm_no_pickup boolean
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_actor uuid := (select auth.uid());
  v_reason text := regexp_replace(coalesce(p_reason,''),'^[[:space:]]+|[[:space:]]+$','','g');
  v_order public.orders%rowtype;
  v_secret public.order_secrets%rowtype;
  v_code text;
  v_random integer;
  v_eligible integer;
  v_at timestamptz;
begin
  if v_actor is null or public.is_app_admin() is not true then raise exception 'admin access required' using errcode='42501'; end if;
  if not coalesce(p_confirm_no_pickup,false) or p_expected_driver_id is null
     or char_length(v_reason) not between 1 and 500 then
    raise exception 'confirm_no_pickup_and_reason_required' using errcode='22023';
  end if;

  -- All writers that affect delivery progress or code take the order lock first.
  select * into v_order from public.orders o where o.id=p_order_id for update;
  if not found or v_order.driver_id is distinct from p_expected_driver_id then
    raise exception 'assignment_changed' using errcode='22023';
  end if;
  if v_order.status<>'accepted' or v_order.accepted_at is null
    or v_order.delivered_at is not null or v_order.safety is not null
    or v_order.confirmation_attempts<>0 or exists(
      select 1 from public.admin_order_events e where e.order_id=p_order_id
        and e.created_at>=v_order.accepted_at and e.event in ('buying','on_the_way','delivered')
    ) then
    raise exception 'order_not_safe_to_requeue' using errcode='22023';
  end if;
  select * into v_secret from public.order_secrets s where s.order_id=p_order_id for update;
  if v_secret.attempts>0 then raise exception 'order_not_safe_to_requeue' using errcode='22023'; end if;

  -- A cryptographically random UUID supplies the bits; rejection avoids bias
  -- and ensures even an already disclosed old PIN can no longer be accepted.
  loop
    v_random := ('x'||left(pg_catalog.gen_random_uuid()::text,4))::bit(16)::integer;
    if v_random<60000 then
      v_code := lpad((v_random%10000)::text,4,'0');
      exit when v_code is distinct from v_secret.code;
    end if;
  end loop;

  v_at := clock_timestamp();
  insert into public.order_requeue_driver_exclusions(order_id,driver_id,created_at)
    values(p_order_id,p_expected_driver_id,v_at) on conflict do nothing;
  update public.orders o set driver_id=null,status='searching',accepted_at=null,
     confirmation_attempts=0,updated_at=v_at
    where o.id=p_order_id and o.driver_id=p_expected_driver_id and o.status='accepted';
  if not found then raise exception 'assignment_changed' using errcode='22023'; end if;
  delete from public.driver_locations l where l.order_id=p_order_id;

  insert into public.order_secrets(order_id,code,attempts) values(p_order_id,v_code,0)
    on conflict(order_id) do update set code=excluded.code,attempts=0;
  insert into public.admin_audit_logs(admin_id,target_user_id,action,reason,target_ref,created_at)
    values(v_actor,p_expected_driver_id,'requeue_order',v_reason,'orders:'||p_order_id::text,v_at);
  insert into public.admin_order_events(order_id,event,created_at)
    values(p_order_id,'requeued',v_at);

  select count(*)::integer into v_eligible from public.drivers d
    where d.online and d.operating_zone_id=v_order.zone_id and d.approval_status='approved'
      and exists (select 1 from public.products p where p.id=v_order.product_id and p.active)
      and exists (select 1 from public.zones z where z.id=v_order.zone_id and z.active)
      and maisgas_order_chat_private.eligible_offer_driver(
        p_order_id,d.id,v_order.zone_id,v_order.customer_id);
  return jsonb_build_object('order_id',p_order_id,'status','searching',
    'previous_driver_id',p_expected_driver_id,'eligible_driver_count',v_eligible);
end;
$$;

-- Every offer reader and the ultimate atomic claim use exactly the same
-- exclusion and eligibility rules. list_open_offers is the older APK route.
create or replace function public.list_driver_offers(p_zone_id text)
returns table(order_id uuid,product_id text,product_name text,product_size integer,
  quantity integer,zone_id text,zone_name text,delivery_fee integer,total integer,
  payment_method public.payment_method,created_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare actor uuid := (select auth.uid());
begin
  if not public.is_current_profile_active() then raise exception 'account blocked'; end if;
  if not exists (select 1 from public.drivers d where d.id=actor
    and d.approval_status='approved' and d.online and d.operating_zone_id=p_zone_id)
    then raise exception 'approved online driver required'; end if;
  return query
  select o.id,o.product_id,p.name,p.size::integer,o.quantity::integer,o.zone_id,z.name,
    o.delivery_fee,o.total,o.payment_method,o.created_at
  from public.orders o join public.products p on p.id=o.product_id
  join public.zones z on z.id=o.zone_id
  where o.status='searching' and o.driver_id is null and o.zone_id=p_zone_id and p.active and z.active
    and maisgas_order_chat_private.eligible_offer_driver(o.id,actor,o.zone_id,o.customer_id)
  order by o.created_at asc limit 20;
end;
$$;

create or replace function public.list_open_offers()
returns table(id uuid,product_id text,quantity smallint,zone_id text,gas_price integer,
  delivery_fee integer,created_at timestamptz)
language sql stable security definer set search_path='' as $$
  select o.id,o.product_id,o.quantity,o.zone_id,o.gas_price,o.delivery_fee,o.created_at
  from public.orders o join public.products p on p.id=o.product_id
    join public.zones z on z.id=o.zone_id
  where o.status='searching' and o.driver_id is null and p.active and z.active
    and maisgas_order_chat_private.eligible_offer_driver(o.id,(select auth.uid()),o.zone_id,o.customer_id)
  order by o.created_at limit 20;
$$;

create or replace function public.accept_order(p_order_id uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare
  actor uuid := (select auth.uid());
  candidate public.orders%rowtype;
begin
  if not exists(select 1 from public.drivers d where d.id=actor
    and d.approval_status='approved' and d.online)
    then raise exception 'approved online driver required'; end if;
  if not public.maisgas_has_contact_profile(actor) then raise exception 'profile_incomplete'; end if;
  -- Separate SQL statements: if the lock waits for requeue to commit, the
  -- eligibility query below obtains a fresh READ COMMITTED snapshot of exclusions.
  select * into candidate from public.orders o
    where o.id=p_order_id and o.status='searching' and o.driver_id is null for update;
  if not found or not coalesce(maisgas_order_chat_private.eligible_offer_driver(
      candidate.id,actor,candidate.zone_id,candidate.customer_id),false)
    or not exists(select 1 from public.products p where p.id=candidate.product_id and p.active)
    or not exists(select 1 from public.zones z where z.id=candidate.zone_id and z.active)
    then return false; end if;
  update public.orders o set driver_id=actor,status='accepted',
      accepted_at=clock_timestamp(),updated_at=clock_timestamp()
    where o.id=p_order_id and o.status='searching' and o.driver_id is null;
  return found;
end;
$$;

-- Don't let stale GPS writes survive either an unassignment or a new driver.
revoke insert,update,delete on public.driver_locations from public,anon,authenticated;
drop policy if exists "Participants read order driver location" on public.driver_locations;
create policy "Current participants read order driver location" on public.driver_locations
  for select to authenticated using (
    public.is_app_admin() or exists (
      select 1 from public.orders o where o.id=driver_locations.order_id
        and o.driver_id=driver_locations.driver_id and o.status in ('accepted','buying','on_the_way')
        and (select auth.uid()) in (o.customer_id,o.driver_id)
    )
  );

-- Covers in-flight calls from before this migration as well as the new RPC.
-- UPSERT executes the INSERT trigger before touching the location-row lock.
create function public.maisgas_guard_driver_location_insert()
returns trigger language plpgsql set search_path='' as $$
begin
  perform 1 from public.orders o where o.id=new.order_id and o.driver_id=new.driver_id
    and o.status in ('accepted','buying','on_the_way') for update;
  if not found then raise exception 'driver no longer assigned' using errcode='42501'; end if;
  return new;
end;
$$;
create trigger maisgas_guard_driver_location_insert
  before insert on public.driver_locations for each row
  execute function public.maisgas_guard_driver_location_insert();
revoke all on function public.maisgas_guard_driver_location_insert() from public,anon,authenticated;

create or replace function public.publish_driver_location(
  p_order_id uuid,p_latitude double precision,p_longitude double precision
) returns boolean language plpgsql security definer set search_path='' as $$
declare
  actor uuid := (select auth.uid());
begin
  if p_latitude is null or p_longitude is null
      or not p_latitude between -90 and 90 or not p_longitude between -180 and 180 then
    raise exception 'invalid coordinates';
  end if;
  if not public.is_current_profile_active() then return false; end if;
  perform 1 from public.orders o where o.id=p_order_id and o.driver_id=actor
    and o.status in ('accepted','buying','on_the_way') for update;
  if not found then return false; end if;
  insert into public.driver_locations(order_id,driver_id,latitude,longitude,updated_at)
    values(p_order_id,actor,p_latitude,p_longitude,clock_timestamp())
    on conflict(order_id) do update set driver_id=excluded.driver_id,
      latitude=excluded.latitude,longitude=excluded.longitude,updated_at=excluded.updated_at;
  return true;
end;
$$;

create or replace function public.complete_delivery(
  p_order_id uuid,p_code text,p_valve boolean,p_seal boolean,p_photo_path text
) returns text language plpgsql security definer set search_path='' as $$
declare
  actor uuid := (select auth.uid());
  o public.orders%rowtype;
  s public.order_secrets%rowtype;
begin
  if not public.is_current_profile_active() then raise exception 'not_allowed'; end if;
  select * into o from public.orders where id=p_order_id for update;
  if not found or o.driver_id is distinct from actor or o.status<>'on_the_way' then raise exception 'not_allowed'; end if;
  if p_valve is not true or p_seal is not true then raise exception 'safety_checklist_incomplete'; end if;
  if p_photo_path is null or p_photo_path not like actor::text||'/%' then raise exception 'photo_required'; end if;
  select * into s from public.order_secrets where order_id=p_order_id for update;
  if not found then return 'locked'; end if;
  if s.attempts>=5 then return 'locked'; end if;
  if s.code is distinct from p_code then
    update public.order_secrets set attempts=attempts+1 where order_id=p_order_id;
    return 'wrong_code';
  end if;
  update public.orders set status='delivered',delivered_at=clock_timestamp(),
    safety=jsonb_build_object('valve',true,'seal',true,'photo_proof',p_photo_path),
    updated_at=clock_timestamp() where id=p_order_id;
  return 'ok';
end;
$$;

-- Keep the historic boolean endpoint but make it share the real secret/lock;
-- the previously installed body referred to columns no longer in production.
create or replace function public.complete_delivery(p_order_id uuid,p_code text,p_safety jsonb)
returns boolean language sql security invoker set search_path='' as $$
  select public.complete_delivery(p_order_id,p_code,
    (p_safety->>'valve')::boolean,(p_safety->>'seal')::boolean,
    coalesce(p_safety->>'photo_path',p_safety->>'photo_proof'))='ok';
$$;

revoke all on function public.admin_support_requeue_order(uuid,uuid,text,boolean),
  public.list_driver_offers(text),public.list_open_offers(),public.accept_order(uuid),
  public.publish_driver_location(uuid,double precision,double precision),
  public.complete_delivery(uuid,text,boolean,boolean,text),public.complete_delivery(uuid,text,jsonb)
  from public,anon,authenticated;
grant execute on function public.admin_support_requeue_order(uuid,uuid,text,boolean),
  public.list_driver_offers(text),public.list_open_offers(),public.accept_order(uuid),
  public.publish_driver_location(uuid,double precision,double precision),
  public.complete_delivery(uuid,text,boolean,boolean,text),public.complete_delivery(uuid,text,jsonb)
  to authenticated;

commit;
