begin;

create schema maisgas_admin_notifications_private;
revoke all on schema maisgas_admin_notifications_private from public,anon,authenticated;
create table maisgas_admin_notifications_private.support_receipts (
  admin_id uuid not null references public.app_admins(user_id) on delete cascade,
  ticket_id uuid not null references public.support_tickets(id) on delete cascade,
  last_message_at timestamptz not null,
  last_message_id uuid not null,
  primary key(admin_id,ticket_id)
);
alter table maisgas_admin_notifications_private.support_receipts enable row level security;
revoke all on maisgas_admin_notifications_private.support_receipts from public,anon,authenticated;
create index support_receipts_by_ticket_idx on maisgas_admin_notifications_private.support_receipts(ticket_id);
create index support_latest_incoming_idx on public.support_ticket_messages(ticket_id,created_at desc,id desc)
  where from_team=false;

create function public.admin_notifications(p_include_operations boolean default false)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_admin uuid := (select auth.uid()); v_operations jsonb; v_support jsonb;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  with latest as (
    select distinct on (m.ticket_id) m.ticket_id,m.id as message_id,m.created_at
      from public.support_ticket_messages m where m.from_team=false
      order by m.ticket_id,m.created_at desc,m.id desc
  ), flags as materialized (
    select l.*,
      (r.admin_id is null or (l.created_at,l.message_id)>(r.last_message_at,r.last_message_id)) as unread
      from latest l left join maisgas_admin_notifications_private.support_receipts r
      on r.ticket_id=l.ticket_id and r.admin_id=v_admin
  ), recent as (
    select * from flags order by unread desc,created_at desc,message_id desc limit 40
  )
  select jsonb_build_object(
    'unread',(select count(*) from flags where unread),
    'rows',coalesce((select jsonb_agg(jsonb_build_object(
      'ticket_id',r.ticket_id,'category',t.category,'status',t.status,'created_at',r.created_at,
      'unread',r.unread,'requester_name',coalesce(nullif(btrim(p.name),''),'Conta indisponível'))
      order by r.unread desc,r.created_at desc,r.message_id desc)
      from recent r join public.support_tickets t on t.id=r.ticket_id
      left join public.profiles p on p.id=t.requester_id),'[]'::jsonb)
  ) into v_support;

  if p_include_operations is true then
    v_operations := public.admin_ops_overview();
    return v_support || jsonb_build_object('operations',jsonb_build_object(
      'pending_drivers',v_operations->'pending_drivers','unassigned_orders',v_operations->'unassigned_orders',
      'late_orders',v_operations->'late_orders'));
  end if;
  return v_support;
end;
$$;

create function public.admin_mark_support_seen(p_ticket_id uuid,p_message_id uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_admin uuid := (select auth.uid()); v_created timestamptz;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  select m.created_at into v_created from public.support_ticket_messages m
    where m.ticket_id=p_ticket_id and m.id=p_message_id and m.from_team=false;
  if not found then return false; end if;
  insert into maisgas_admin_notifications_private.support_receipts as receipts
    (admin_id,ticket_id,last_message_at,last_message_id) values(v_admin,p_ticket_id,v_created,p_message_id)
  on conflict(admin_id,ticket_id) do update
    set last_message_at=excluded.last_message_at,last_message_id=excluded.last_message_id
    where (receipts.last_message_at,receipts.last_message_id)<(excluded.last_message_at,excluded.last_message_id);
  return true;
end;
$$;
revoke all on function public.admin_notifications(boolean), public.admin_mark_support_seen(uuid,uuid) from public,anon,authenticated;
grant execute on function public.admin_notifications(boolean), public.admin_mark_support_seen(uuid,uuid) to authenticated;

notify pgrst,'reload schema';
commit;
