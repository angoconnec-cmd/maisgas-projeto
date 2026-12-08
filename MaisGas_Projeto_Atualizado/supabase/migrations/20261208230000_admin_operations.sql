-- +Gás admin operations. Apply only after reviewing the required base migrations
-- (including 20261206000200_admin_dashboard.sql) in an isolated environment.
begin;

-- Reuse the existing membership source, but reject disabled administrator profiles
-- on all established policy paths as well as on the new RPCs.
create or replace function public.is_app_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.app_admins a
    join public.profiles p on p.id=a.user_id
    where a.user_id=(select auth.uid()) and not p.is_blocked and p.deleted_at is null
  );
$$;

create or replace function public.admin_panel_allowed()
returns boolean language sql stable security invoker set search_path='' as $$
  select public.is_app_admin();
$$;

-- The existing broad profile UPDATE grant would otherwise undermine blocking.
-- Keep profile editing in the app; administrative flags/role use server RPCs.
revoke update on public.profiles from public, anon, authenticated;
revoke update (id,role,is_blocked,deleted_at,created_at) on public.profiles from public, anon, authenticated;
grant update (name,phone,avatar_url) on public.profiles to authenticated;
drop policy if exists profiles_own_insert on public.profiles;
drop policy if exists "Users create own customer profile" on public.profiles;
create policy "Users create own active customer profile" on public.profiles for insert to authenticated
  with check (id=(select auth.uid()) and role='customer' and not is_blocked and deleted_at is null);

create table public.admin_audit_logs (
  id bigint generated always as identity primary key,
  admin_id uuid not null,
  target_user_id uuid,
  action text not null check(action in ('approve_driver','reject_driver','block_user','unblock_user','delete_user','update_catalog','send_message')),
  reason text,
  target_ref text,
  created_at timestamptz not null default clock_timestamp()
);
-- Preserve audit attribution even when a referenced Auth account is deleted.
create index admin_audit_target_recent_idx on public.admin_audit_logs(target_user_id,created_at desc,id desc);
alter table public.admin_audit_logs enable row level security;
revoke all on public.admin_audit_logs from public, anon, authenticated;

create table public.admin_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  admin_id uuid not null,
  body text not null check (char_length(body) between 1 and 2000 and body ~ '[^[:space:]]'),
  read_at timestamptz,
  created_at timestamptz not null default clock_timestamp()
);
create index admin_messages_recipient_recent_idx on public.admin_messages(user_id,created_at desc,id desc);
alter table public.admin_messages enable row level security;
revoke all on public.admin_messages from public, anon, authenticated;
-- All reads/writes are through guarded RPCs. No direct authenticated policies
-- are deliberately provided; read receipts can only be set by the recipient.

create table public.admin_order_events (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  event text not null check(event in ('created','assigned','buying','on_the_way','delivered','cancelled','out_of_stock')),
  created_at timestamptz not null
);
create index admin_order_timeline_idx on public.admin_order_events(order_id,created_at,id);
alter table public.admin_order_events enable row level security;
revoke all on public.admin_order_events from public, anon, authenticated;

-- Backfill only dates that the historical schema actually captured. We do not
-- guess prior cancellation or transit dates using orders.updated_at.
insert into public.admin_order_events(order_id,event,created_at)
select o.id,e.event,e.at_time from public.orders o cross join lateral
  (values ('created',o.created_at),('assigned',o.accepted_at),('delivered',o.delivered_at)) e(event,at_time)
where e.at_time is not null;

create or replace function public.maisgas_capture_order_event()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if tg_op='INSERT' then
    insert into public.admin_order_events(order_id,event,created_at)
    values(new.id,'created',new.created_at);
  else
    if new.driver_id is not null and new.driver_id is distinct from old.driver_id then
      insert into public.admin_order_events(order_id,event,created_at)
      values(new.id,'assigned',case when new.accepted_at is distinct from old.accepted_at
        then coalesce(new.accepted_at,clock_timestamp()) else clock_timestamp() end);
    end if;
    if new.status is distinct from old.status and new.status in ('buying','on_the_way','delivered','cancelled','out_of_stock') then
      insert into public.admin_order_events(order_id,event,created_at)
      values(new.id,new.status::text,case when new.status='delivered' and new.delivered_at is distinct from old.delivered_at
        then coalesce(new.delivered_at,clock_timestamp()) else clock_timestamp() end);
    end if;
  end if;
  return new;
end;
$$;
create trigger maisgas_capture_order_event after insert or update of driver_id,status on public.orders
  for each row execute function public.maisgas_capture_order_event();

create or replace function public.maisgas_order_admin_queue(p_status public.order_status,p_driver_id uuid,p_accepted_at timestamptz,p_created_at timestamptz)
returns text language sql stable security invoker set search_path='' as $$
  select case
    when p_driver_id is null and p_status in ('created','searching') then 'unassigned'
    when p_driver_id is not null and p_status in ('accepted','buying','on_the_way')
      and coalesce(p_accepted_at,p_created_at)<statement_timestamp()-interval '90 minutes' then 'late'
  end;
$$;

create or replace function public.admin_ops_overview()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_start timestamptz; v_end timestamptz;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  v_start := date_trunc('day',statement_timestamp() at time zone 'Africa/Luanda') at time zone 'Africa/Luanda';
  v_end := v_start + interval '24 hours';
  return (
    select jsonb_build_object(
      'pending_drivers',(select count(*) from public.drivers d where d.approval_status='pending'),
      'unassigned_orders',count(*) filter (where q.queue='unassigned'),
      'late_orders',count(*) filter (where q.queue='late'),
      'today_orders',count(*) filter(where o.created_at>=v_start and o.created_at<v_end),
      'today_completed',count(*) filter(where o.delivered_at>=v_start and o.delivered_at<v_end and o.status='delivered'),
      'in_progress',count(*) filter(where o.status in ('accepted','buying','on_the_way')),
      'active_customers',(select count(*) from public.profiles p join auth.users u on u.id=p.id
        where p.role='customer' and not p.is_blocked and p.deleted_at is null
        and u.last_sign_in_at>=v_start and u.last_sign_in_at<v_end),
      'late_after_minutes',90)
    from public.orders o cross join lateral
      (select public.maisgas_order_admin_queue(o.status,o.driver_id,o.accepted_at,o.created_at) as queue) q
  );
end; $$;
comment on function public.admin_ops_overview() is 'Calendar metrics use Africa/Luanda. Active customers are customers who signed in today; in progress is the current live backlog. Provisional late rule: an assigned active order older than 90 minutes from acceptance (fallback: creation).';

create or replace function public.admin_list_orders(p_queue text default '',p_status text default '',p_zone text default '',p_search text default '',p_offset int default 0,p_limit int default 25)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if coalesce(p_queue,'') not in ('','late','unassigned') then raise exception 'invalid queue' using errcode='22023'; end if;
  return (
    with matching as materialized (
      select o.id,o.status,o.quantity,o.total,o.zone_id,o.created_at,o.driver_id,o.product_id,z.name zone_name,p.name product_name
      from public.orders o left join public.zones z on z.id=o.zone_id left join public.products p on p.id=o.product_id
      where (coalesce(p_queue,'')='' or public.maisgas_order_admin_queue(o.status,o.driver_id,o.accepted_at,o.created_at)=p_queue)
        and (coalesce(p_status,'')='' or o.status::text=p_status)
        and (coalesce(p_zone,'')='' or o.zone_id=p_zone)
        and (coalesce(btrim(p_search),'')='' or strpos(lower(o.id::text),lower(left(btrim(p_search),100)))>0)
    ), page as (
      select * from matching order by created_at desc,id desc
      offset greatest(coalesce(p_offset,0),0) limit greatest(1,least(coalesce(p_limit,25),100))
    )
    select jsonb_build_object('total',(select count(*) from matching),
      'rows',coalesce((select jsonb_agg(to_jsonb(page) order by created_at desc,id desc) from page),'[]'::jsonb))
  );
end; $$;

create or replace function public.admin_order_timeline(p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('event',e.event,'created_at',e.created_at) order by e.created_at,e.id)
    from public.admin_order_events e where e.order_id=p_order_id),'[]'::jsonb);
end; $$;

create or replace function public.admin_list_accounts(p_search text default '',p_role text default '',p_state text default '',p_offset int default 0,p_limit int default 25)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_search text := lower(left(btrim(coalesce(p_search,'')),120)); v_digits text;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if coalesce(p_role,'') not in ('','customer','driver','admin') or coalesce(p_state,'') not in ('','active','blocked','pending') then
    raise exception 'invalid account filter' using errcode='22023';
  end if;
  if v_search ~ '^[+0-9 .()-]+$' then v_digits := nullif(regexp_replace(v_search,'[^0-9]','','g'),''); end if;
  return (
    with users as (
      select p.id,p.name,u.email,coalesce(p.phone,u.phone) as phone,
        case when a.user_id is not null then 'admin' else p.role::text end as role,
        case when p.is_blocked then 'blocked'
             when (u.email_confirmed_at is null and u.phone_confirmed_at is null)
                or (p.role='driver' and (d.approval_status is null or d.approval_status<>'approved'))
             then 'pending' else 'active' end as state,
        u.last_sign_in_at,p.created_at,p.is_blocked,d.approval_status as driver_approval_status
      from public.profiles p join auth.users u on u.id=p.id
      left join public.app_admins a on a.user_id=p.id left join public.drivers d on d.id=p.id
      where p.deleted_at is null
        and (v_search=''
          or strpos(lower(p.name),v_search)>0
          or strpos(lower(coalesce(u.email,'')),v_search)>0
          or strpos(lower(coalesce(p.phone,u.phone,'')),v_search)>0
          or strpos(p.id::text,v_search)>0
          or (v_digits is not null and strpos(regexp_replace(coalesce(p.phone,u.phone,''),'[^0-9]','','g'),v_digits)>0))
    ), matching as materialized (
      select * from users where (coalesce(p_role,'')='' or role=p_role) and (coalesce(p_state,'')='' or state=p_state)
    ), page as (
      select * from matching order by created_at desc,id desc
      offset greatest(coalesce(p_offset,0),0) limit greatest(1,least(coalesce(p_limit,25),100))
    )
    select jsonb_build_object('total',(select count(*) from matching),
      'rows',coalesce((select jsonb_agg(to_jsonb(page) order by created_at desc,id desc) from page),'[]'::jsonb))
  );
end; $$;

create or replace function public.admin_account_detail(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if not exists(select 1 from public.profiles p where p.id=p_user_id) then raise exception 'profile not found'; end if;
  return jsonb_build_object(
    'audit',coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id desc)
      from (select id,action,reason,created_at,admin_id from public.admin_audit_logs where target_user_id=p_user_id
            order by created_at desc,id desc limit 50) x),'[]'::jsonb),
    'messages',coalesce((select jsonb_agg(to_jsonb(y) order by y.created_at asc,y.id asc)
      from (select id,body,read_at,created_at from public.admin_messages where user_id=p_user_id
            order by created_at desc,id desc limit 100) y),'[]'::jsonb)
  );
end; $$;

create or replace function public.admin_send_message(p_user_id uuid,p_body text)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid; v_body text:=regexp_replace(coalesce(p_body,''),'^[[:space:]]+|[[:space:]]+$','','g');
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if char_length(v_body) not between 1 and 2000 then raise exception 'invalid message length' using errcode='22023'; end if;
  if not exists(select 1 from public.profiles p where p.id=p_user_id and p.role in ('customer','driver')
      and p.deleted_at is null and not p.is_blocked) then raise exception 'active recipient required' using errcode='22023'; end if;
  insert into public.admin_messages(user_id,admin_id,body) values(p_user_id,(select auth.uid()),v_body) returning id into v_id;
  insert into public.admin_audit_logs(admin_id,target_user_id,action,target_ref)
    values((select auth.uid()),p_user_id,'send_message',v_id::text);
  return v_id;
end; $$;

create or replace function public.list_my_admin_messages(p_before timestamptz default null,p_limit int default 30,p_before_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_current_profile_active() then raise exception 'active account required' using errcode='42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(m) order by m.created_at desc,m.id desc)
      from (select id,body,read_at,created_at from public.admin_messages
        where user_id=(select auth.uid()) and (p_before is null or created_at<p_before or (p_before_id is not null and created_at=p_before and id<p_before_id))
        order by created_at desc,id desc limit greatest(1,least(coalesce(p_limit,30),100))) m),'[]'::jsonb);
end; $$;

create or replace function public.mark_admin_message_read(p_id uuid)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  if not public.is_current_profile_active() then raise exception 'active account required' using errcode='42501'; end if;
  update public.admin_messages m set read_at=coalesce(m.read_at,clock_timestamp())
    where m.id=p_id and m.user_id=(select auth.uid());
  return found;
end; $$;

-- Wrap the existing reviewed implementations so their business rules remain
-- unchanged. Internal implementations are no longer callable via client RPC.
alter function public.admin_manage_user(uuid,text) rename to maisgas_admin_manage_user_impl;
alter function public.admin_review_driver(uuid,boolean,text) rename to maisgas_admin_review_driver_impl;
alter function public.admin_save_catalog(text,text,jsonb,boolean) rename to maisgas_admin_save_catalog_impl;
revoke all on function public.maisgas_admin_manage_user_impl(uuid,text) from public,anon,authenticated,service_role;
revoke all on function public.maisgas_admin_review_driver_impl(uuid,boolean,text) from public,anon,authenticated,service_role;
revoke all on function public.maisgas_admin_save_catalog_impl(text,text,jsonb,boolean) from public,anon,authenticated,service_role;

create or replace function public.admin_manage_user(p_user_id uuid,p_action text,p_reason text)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_reason text:=nullif(regexp_replace(coalesce(p_reason,''),'^[[:space:]]+|[[:space:]]+$','','g'),''); v_action text;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if p_action is null or p_action not in ('block','unblock','delete') then raise exception 'invalid account action' using errcode='22023'; end if;
  if p_action in ('block','unblock') and v_reason is null then raise exception 'reason required' using errcode='22023'; end if;
  if char_length(v_reason)>1000 then raise exception 'reason too long' using errcode='22023'; end if;
  v_action:=case p_action when 'block' then 'block_user' when 'unblock' then 'unblock_user' else 'delete_user' end;
  if not public.maisgas_admin_manage_user_impl(p_user_id,p_action) then return false; end if;
  insert into public.admin_audit_logs(admin_id,target_user_id,action,reason) values((select auth.uid()),p_user_id,v_action,v_reason);
  return true;
end; $$;

-- Retain the older signature without allowing it to bypass mandatory reasons.
create or replace function public.admin_manage_user(p_user_id uuid,p_action text)
returns boolean language sql security invoker set search_path='' as $$
  select public.admin_manage_user(p_user_id,p_action,null);
$$;

create or replace function public.admin_review_driver(p_id uuid,p_approved boolean,p_reason text default null)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_reason text:=nullif(regexp_replace(coalesce(p_reason,''),'^[[:space:]]+|[[:space:]]+$','','g'),'');
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if p_approved is null then raise exception 'decision required' using errcode='22023'; end if;
  if not p_approved and v_reason is null then raise exception 'reason required' using errcode='22023'; end if;
  if char_length(v_reason)>1000 then raise exception 'reason too long' using errcode='22023'; end if;
  if not public.maisgas_admin_review_driver_impl(p_id,p_approved,v_reason) then return false; end if;
  insert into public.admin_audit_logs(admin_id,target_user_id,action,reason)
    values((select auth.uid()),p_id,case when p_approved then 'approve_driver' else 'reject_driver' end,v_reason);
  return true;
end; $$;

create or replace function public.admin_save_catalog(p_table text,p_id text,p_values jsonb,p_create boolean)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if not public.maisgas_admin_save_catalog_impl(p_table,p_id,p_values,p_create) then return false; end if;
  insert into public.admin_audit_logs(admin_id,action,target_ref)
    values((select auth.uid()),'update_catalog',p_table||':'||p_id);
  return true;
end; $$;

revoke all on function public.maisgas_order_admin_queue(public.order_status,uuid,timestamptz,timestamptz), public.maisgas_capture_order_event()
  from public,anon,authenticated;
revoke all on function public.admin_panel_allowed(),public.admin_ops_overview(),
  public.admin_list_orders(text,text,text,text,int,int),public.admin_order_timeline(uuid),
  public.admin_list_accounts(text,text,text,int,int),public.admin_account_detail(uuid),public.admin_send_message(uuid,text),
  public.list_my_admin_messages(timestamptz,int,uuid),public.mark_admin_message_read(uuid),
  public.admin_manage_user(uuid,text,text),public.admin_manage_user(uuid,text),
  public.admin_review_driver(uuid,boolean,text),public.admin_save_catalog(text,text,jsonb,boolean)
  from public,anon;
grant execute on function public.admin_panel_allowed(),public.admin_ops_overview(),
  public.admin_list_orders(text,text,text,text,int,int),public.admin_order_timeline(uuid),
  public.admin_list_accounts(text,text,text,int,int),public.admin_account_detail(uuid),public.admin_send_message(uuid,text),
  public.list_my_admin_messages(timestamptz,int,uuid),public.mark_admin_message_read(uuid),
  public.admin_manage_user(uuid,text,text),public.admin_manage_user(uuid,text),
  public.admin_review_driver(uuid,boolean,text),public.admin_save_catalog(text,text,jsonb,boolean)
  to authenticated;

notify pgrst,'reload schema';
commit;
