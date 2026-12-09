-- +Gás support tickets. No direct client grants, live writes, or automatic
-- driver reassignments. The mobile and admin clients use the guarded RPCs.
begin;

create schema if not exists maisgas_support_private;
revoke all on schema maisgas_support_private from public,anon,authenticated;

create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users(id) on delete cascade,
  order_id uuid references public.orders(id) on delete set null,
  category text not null check(category in ('delay','no_show','change_driver','complaint','other')),
  status text not null default 'open' check(status in ('open','in_progress','resolved')),
  created_at timestamptz not null default pg_catalog.clock_timestamp(),
  updated_at timestamptz not null default pg_catalog.clock_timestamp()
);
create index support_tickets_requester_recent_idx on public.support_tickets(requester_id,updated_at desc,id desc);
create index support_tickets_requester_rate_idx on public.support_tickets(requester_id,created_at desc);
create index support_tickets_queue_idx on public.support_tickets(status,updated_at desc,id desc);
create index support_tickets_order_fk_idx on public.support_tickets(order_id);
create unique index support_tickets_open_driver_change_idx on public.support_tickets(order_id)
  where category='change_driver' and status in ('open','in_progress') and order_id is not null;

create table public.support_ticket_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets(id) on delete cascade,
  author_id uuid not null,
  from_team boolean not null default false,
  body text not null check(char_length(body) between 1 and 2000 and body ~ '[^[:space:]]'),
  created_at timestamptz not null default pg_catalog.clock_timestamp()
);
create index support_ticket_messages_history_idx on public.support_ticket_messages(ticket_id,created_at desc,id desc);
create index support_ticket_messages_rate_idx on public.support_ticket_messages(author_id,created_at desc);

alter table public.support_tickets enable row level security;
alter table public.support_ticket_messages enable row level security;
revoke all on public.support_tickets,public.support_ticket_messages from public,anon,authenticated;

create or replace function maisgas_support_private.active_actor(p_admin boolean)
returns uuid language plpgsql stable set search_path='' as $$
declare actor_id uuid:=(select auth.uid());
begin
  if actor_id is null or public.is_current_profile_active() is not true or
    (p_admin and public.is_app_admin() is not true) then
    raise exception 'support access denied' using errcode='42501';
  end if;
  return actor_id;
end;
$$;

create or replace function maisgas_support_private.normalized_body(p_body text)
returns text language plpgsql immutable set search_path='' as $$
declare normalized text;
begin
  if char_length(p_body)>4000 then
    raise exception 'message must contain 1 to 2000 characters' using errcode='22023';
  end if;
  normalized:=regexp_replace(coalesce(p_body,''),'^[[:space:]]+|[[:space:]]+$','','g');
  if char_length(normalized) not between 1 and 2000 then
    raise exception 'message must contain 1 to 2000 characters' using errcode='22023';
  end if;
  return normalized;
end;
$$;

create or replace function maisgas_support_private.lock_actor(p_actor_id uuid)
returns void language sql volatile set search_path='' as $$
  select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('maisgas.support:'||p_actor_id::text,0));
$$;

create or replace function maisgas_support_private.ticket_json(p_ticket_id uuid,p_admin boolean)
returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object(
    'id',t.id,'order_id',t.order_id,'category',t.category,'status',t.status,
    'created_at',t.created_at,'updated_at',t.updated_at,
    'messages',coalesce((select jsonb_agg(to_jsonb(m) order by m.created_at,m.id)
      from (select q.id,q.body,q.created_at,q.from_team from public.support_ticket_messages q
            where q.ticket_id=t.id order by q.created_at desc,q.id desc limit 200) m),'[]'::jsonb)
  ) || case when p_admin then jsonb_build_object('requester_name',coalesce(nullif(btrim(p.name),''),'Conta indisponível'))
        else '{}'::jsonb end
  from public.support_tickets t left join public.profiles p on p.id=t.requester_id
  where t.id=p_ticket_id;
$$;

create or replace function public.support_create_ticket(p_category text,p_body text,p_order_id uuid default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor_id uuid:=maisgas_support_private.active_actor(false);
  normalized text:=maisgas_support_private.normalized_body(p_body);
  v_ticket_id uuid;
  v_order public.orders%rowtype;
begin
  if p_category is null or p_category not in ('delay','no_show','change_driver','complaint','other') then
    raise exception 'invalid support category' using errcode='22023';
  end if;
  perform maisgas_support_private.lock_actor(actor_id);
  if (select count(*) from public.support_tickets t where t.requester_id=actor_id
      and t.created_at>=pg_catalog.clock_timestamp()-interval '15 minutes')>=5 then
    raise exception 'support ticket rate limit exceeded' using errcode='P0001';
  end if;
  if (select count(*) from public.support_tickets t where t.requester_id=actor_id
      and t.status in ('open','in_progress'))>=10 then
    raise exception 'open support ticket limit reached' using errcode='P0001';
  end if;

  if p_order_id is not null then
    select o.* into v_order from public.orders o where o.id=p_order_id
      and actor_id in (o.customer_id,o.driver_id) for share;
    if not found then raise exception 'order not available for support' using errcode='42501'; end if;
  end if;
  if p_category='change_driver' then
    if p_order_id is null or v_order.customer_id is distinct from actor_id or v_order.driver_id is null
       or v_order.status not in ('accepted','buying','on_the_way') then
      raise exception 'change driver requires your current assigned order' using errcode='22023';
    end if;
    if exists(select 1 from public.support_tickets t where t.order_id=p_order_id
      and t.category='change_driver' and t.status in ('open','in_progress')) then
      raise exception 'driver change already requested for order' using errcode='23505';
    end if;
  end if;

  insert into public.support_tickets(requester_id,order_id,category)
    values(actor_id,p_order_id,p_category) returning id into v_ticket_id;
  insert into public.support_ticket_messages(ticket_id,author_id,from_team,body)
    values(v_ticket_id,actor_id,false,normalized);
  return v_ticket_id;
end;
$$;

create or replace function public.support_list_tickets(p_limit int default 40)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor_id uuid:=maisgas_support_private.active_actor(false);
begin
  return coalesce((select jsonb_agg(to_jsonb(t) order by t.updated_at desc,t.id desc)
    from (select q.id,q.order_id,q.category,q.status,q.created_at,q.updated_at
      from public.support_tickets q where q.requester_id=actor_id
      order by q.updated_at desc,q.id desc limit greatest(1,least(coalesce(p_limit,40),100))) t),'[]'::jsonb);
end;
$$;

create or replace function public.support_get_ticket(p_ticket_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor_id uuid:=maisgas_support_private.active_actor(false);
begin
  if not exists(select 1 from public.support_tickets t where t.id=p_ticket_id and t.requester_id=actor_id) then
    raise exception 'support ticket unavailable' using errcode='42501';
  end if;
  return maisgas_support_private.ticket_json(p_ticket_id,false);
end;
$$;

create or replace function maisgas_support_private.reply(p_ticket_id uuid,p_body text,p_from_team boolean)
returns uuid language plpgsql set search_path='' as $$
declare
  actor_id uuid:=maisgas_support_private.active_actor(p_from_team);
  normalized text:=maisgas_support_private.normalized_body(p_body);
  v_id uuid;
  v_at timestamptz;
  v_status text;
  per_minute int:=case when p_from_team then 30 else 12 end;
begin
  -- Lock in the same actor -> ticket order for all writes.
  perform maisgas_support_private.lock_actor(actor_id);
  select t.status into v_status from public.support_tickets t where t.id=p_ticket_id
    and (p_from_team or t.requester_id=actor_id) for update;
  if not found then raise exception 'support ticket unavailable' using errcode='42501'; end if;
  if v_status='resolved' then raise exception 'support ticket resolved' using errcode='22023'; end if;
  if (select count(*) from public.support_ticket_messages m where m.author_id=actor_id
      and m.created_at>=pg_catalog.clock_timestamp()-interval '1 minute')>=per_minute then
    raise exception 'support reply rate limit exceeded' using errcode='P0001';
  end if;
  insert into public.support_ticket_messages(ticket_id,author_id,from_team,body)
    values(p_ticket_id,actor_id,p_from_team,normalized) returning id,created_at into v_id,v_at;
  update public.support_tickets set updated_at=v_at where id=p_ticket_id;
  return v_id;
end;
$$;

create or replace function public.support_reply(p_ticket_id uuid,p_body text)
returns uuid language sql security definer set search_path='' as $$
  select maisgas_support_private.reply(p_ticket_id,p_body,false);
$$;

create or replace function public.admin_support_list(p_status text default null,p_limit int default 60)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  perform maisgas_support_private.active_actor(true);
  if p_status is not null and p_status not in ('open','in_progress','resolved') then
    raise exception 'invalid support status' using errcode='22023';
  end if;
  return coalesce((select jsonb_agg(to_jsonb(t) order by t.updated_at desc,t.id desc)
    from (select q.id,q.order_id,q.category,q.status,q.created_at,q.updated_at,
          coalesce(nullif(btrim(p.name),''),'Conta indisponível') requester_name
      from public.support_tickets q left join public.profiles p on p.id=q.requester_id
      where p_status is null or q.status=p_status
      order by q.updated_at desc,q.id desc limit greatest(1,least(coalesce(p_limit,60),100))) t),'[]'::jsonb);
end;
$$;

create or replace function public.admin_support_get(p_ticket_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare ticket jsonb;
begin
  perform maisgas_support_private.active_actor(true);
  ticket:=maisgas_support_private.ticket_json(p_ticket_id,true);
  if ticket is null then raise exception 'support ticket unavailable' using errcode='22023'; end if;
  return ticket;
end;
$$;

create or replace function public.admin_support_reply(p_ticket_id uuid,p_body text)
returns uuid language sql security definer set search_path='' as $$
  select maisgas_support_private.reply(p_ticket_id,p_body,true);
$$;

create or replace function public.admin_support_set_status(p_ticket_id uuid,p_status text)
returns void language plpgsql security definer set search_path='' as $$
declare current_status text;
begin
  perform maisgas_support_private.active_actor(true);
  if p_status is null or p_status not in ('open','in_progress','resolved') then
    raise exception 'invalid support status' using errcode='22023';
  end if;
  select t.status into current_status from public.support_tickets t where t.id=p_ticket_id for update;
  if not found then raise exception 'support ticket unavailable' using errcode='22023'; end if;
  if current_status is distinct from p_status then
    update public.support_tickets set status=p_status,updated_at=pg_catalog.clock_timestamp() where id=p_ticket_id;
  end if;
end;
$$;

revoke execute on all functions in schema maisgas_support_private from public,anon,authenticated;
revoke all on function public.support_create_ticket(text,text,uuid),public.support_list_tickets(integer),
  public.support_get_ticket(uuid),public.support_reply(uuid,text),public.admin_support_list(text,integer),
  public.admin_support_get(uuid),public.admin_support_reply(uuid,text),public.admin_support_set_status(uuid,text)
  from public,anon;
grant execute on function public.support_create_ticket(text,text,uuid),public.support_list_tickets(integer),
  public.support_get_ticket(uuid),public.support_reply(uuid,text),public.admin_support_list(text,integer),
  public.admin_support_get(uuid),public.admin_support_reply(uuid,text),public.admin_support_set_status(uuid,text)
  to authenticated;

notify pgrst,'reload schema';
commit;
