-- Order-scoped communication. Only the assigned parties can participate;
-- review by an active administrator is a separate, reasoned, audited action.
begin;

create schema if not exists maisgas_order_chat_private;
revoke all on schema maisgas_order_chat_private from public, anon, authenticated;

-- The iOS/Android/web app loads counterparty information via guarded RPCs.
-- Stop a historical direct SELECT policy from revealing phone/avatar columns.
drop policy if exists "Customers view assigned driver profiles" on public.profiles;
-- The current API grants only SELECT on orders and uses mutation RPCs.
-- Remove the obsolete INSERT policy so future grants cannot forge an assignment.
drop policy if exists orders_customer_insert on public.orders;

create table public.order_conversation_messages (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  sender_id uuid not null,
  recipient_id uuid not null,
  body text not null check (char_length(body) between 1 and 1000 and body ~ '[^[:space:]]'),
  created_at timestamptz not null default pg_catalog.clock_timestamp(),
  check (sender_id<>recipient_id)
);
-- Reading history and rate checks are both bounded, indexed lookups.
create index order_conversation_order_page_idx
  on public.order_conversation_messages(order_id,id desc);
create index order_conversation_sender_rate_idx
  on public.order_conversation_messages(order_id,sender_id,created_at desc);
create index order_conversation_active_pair_idx
  on public.orders(customer_id,driver_id)
  where accepted_at is not null and status in ('accepted','buying','on_the_way');
alter table public.order_conversation_messages enable row level security;
revoke all on public.order_conversation_messages from public, anon, authenticated;
revoke all on sequence public.order_conversation_messages_id_seq from public, anon, authenticated;
-- No direct grants, policies, or Realtime publication: participants and moderators
-- use different RPCs below and cannot forge authorship or bypass moderation audit.

create or replace function maisgas_order_chat_private.parties(p_order_id uuid,p_actor_id uuid)
returns table(peer_id uuid,actor_is_customer boolean,contact_open boolean)
language sql stable set search_path='' as $$
  select peer.id, o.customer_id=p_actor_id,
    o.status in ('accepted','buying','on_the_way') and not peer.is_blocked and peer.deleted_at is null
  from public.orders o
  join public.profiles actor on actor.id=p_actor_id and not actor.is_blocked and actor.deleted_at is null
  join public.profiles peer on peer.id=case when o.customer_id=p_actor_id then o.driver_id else o.customer_id end
  where o.id=p_order_id
    and o.accepted_at is not null
    and o.customer_id<>o.driver_id
    and p_actor_id in (o.customer_id,o.driver_id);
$$;

create or replace function maisgas_order_chat_private.dialable_phone(p_phone text)
returns text language sql immutable set search_path='' as $$
  select case
    when coalesce(p_phone,'') !~ '^[+0-9[:space:]().-]+$' then null
    when digits ~ '^[29][0-9]{8}$' then '+244'||digits
    when digits ~ '^(244|00244)[29][0-9]{8}$' then '+'||right(digits,12)
  end
  from (select regexp_replace(p_phone,'[^0-9]','','g') as digits) s;
$$;

revoke execute on all functions in schema maisgas_order_chat_private from public, anon, authenticated;

-- Storage may check whether the requester and target are active order partners.
-- The profile migration validates object names against the target's current path.
create or replace function public.profile_avatar_visible(p_profile_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists (
    select 1
    from (select auth.uid() as id) u
    join public.profiles actor on actor.id=u.id and not actor.is_blocked and actor.deleted_at is null
    join public.profiles peer on peer.id=p_profile_id and not peer.is_blocked and peer.deleted_at is null
    join public.orders o on (
      (o.customer_id=u.id and o.driver_id=peer.id)
      or (o.driver_id=u.id and o.customer_id=peer.id)
    )
    where u.id<>peer.id and o.accepted_at is not null
      and o.status in ('accepted','buying','on_the_way')
  );
$$;
create or replace function public.order_conversation_access(p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare access_data jsonb;
begin
  select jsonb_build_object(
    'can_send',p.contact_open,
    'can_call',p.contact_open and phone.value is not null,
    'name',peer.name,
    'phone',phone.value,
    'avatar_path',case when p.contact_open then pg_catalog.to_jsonb(peer)->>'avatar_path' end,
    'plate',d.plate,
    'rating',d.rating
  ) into access_data
  from maisgas_order_chat_private.parties(p_order_id,(select auth.uid())) p
  join public.profiles peer on peer.id=p.peer_id
  left join public.drivers d on d.id=p.peer_id and p.actor_is_customer
  cross join lateral (
    select case when p.contact_open then maisgas_order_chat_private.dialable_phone(peer.phone) end as value
  ) phone;
  if not found then
    raise exception 'order conversation access denied' using errcode='42501';
  end if;
  return access_data;
end;
$$;

-- Maintain legacy APK/RPC shape, while applying the same temporary contact gate.
create or replace function public.order_counterparty(p_order_id uuid)
returns table(name text,phone text,plate text,rating numeric)
language sql stable security definer set search_path='' as $$
  select peer.name,
    case when p.contact_open then maisgas_order_chat_private.dialable_phone(peer.phone) end,
    d.plate,d.rating
  from maisgas_order_chat_private.parties(p_order_id,(select auth.uid())) p
  join public.profiles peer on peer.id=p.peer_id
  left join public.drivers d on d.id=p.peer_id and p.actor_is_customer;
$$;

create or replace function public.list_order_messages(
  p_order_id uuid,p_before_id bigint default null,p_limit integer default 50
)
returns table(id bigint,order_id uuid,sender_id uuid,body text,created_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare
  actor uuid := (select auth.uid());
  recipient uuid;
begin
  select p.peer_id into recipient
    from maisgas_order_chat_private.parties(p_order_id,actor) p;
  if not found then
    raise exception 'order conversation access denied' using errcode='42501';
  end if;
  return query
    select m.id,m.order_id,m.sender_id,m.body,m.created_at
    from public.order_conversation_messages m
    where m.order_id=p_order_id and (p_before_id is null or m.id<p_before_id)
      -- A future reassignment must not share the previous driver's history.
      and ((m.sender_id=actor and m.recipient_id=recipient)
        or (m.sender_id=recipient and m.recipient_id=actor))
    order by m.id desc limit greatest(1,least(coalesce(p_limit,50),100));
end;
$$;

create or replace function public.send_order_message(p_order_id uuid,p_body text)
returns bigint language plpgsql security definer set search_path='' as $$
declare
  actor uuid := (select auth.uid());
  recipient uuid;
  normalized_body text := regexp_replace(coalesce(p_body,''),'^[[:space:]]+|[[:space:]]+$','','g');
  sent_id bigint;
begin
  if char_length(normalized_body) not between 1 and 1000 then
    raise exception 'message must contain 1 to 1000 characters' using errcode='22023';
  end if;
  -- Serialize sends with real order transitions and with each other. Do not
  -- let an outsider lock somebody else's order, even momentarily.
  perform 1 from public.orders o
    where o.id=p_order_id and actor in (o.customer_id,o.driver_id)
    and o.status in ('accepted','buying','on_the_way')
    for update;
  if not found then
    raise exception 'order conversation unavailable for writing' using errcode='42501';
  end if;
  select p.peer_id into recipient
    from maisgas_order_chat_private.parties(p_order_id,actor) p where p.contact_open;
  if not found then
    raise exception 'order conversation unavailable for writing' using errcode='42501';
  end if;
  if (select count(*) from public.order_conversation_messages m
      where m.order_id=p_order_id and m.sender_id=actor
        and m.created_at>=pg_catalog.clock_timestamp()-interval '1 minute') >=12 then
    raise exception 'message rate limit exceeded' using errcode='P0001';
  end if;
  insert into public.order_conversation_messages(order_id,sender_id,recipient_id,body)
    values(p_order_id,actor,recipient,normalized_body)
    returning public.order_conversation_messages.id into sent_id;
  return sent_id;
end;
$$;

alter table public.admin_audit_logs drop constraint if exists admin_audit_logs_action_check;
alter table public.admin_audit_logs add constraint admin_audit_logs_action_check
  check(action in ('approve_driver','reject_driver','block_user','unblock_user',
    'delete_user','update_catalog','send_message','review_order_conversation'));
create or replace function public.admin_list_order_messages(
  p_order_id uuid,p_reason text,p_before_id bigint default null,p_limit integer default 50
)
returns table(
  id bigint,order_id uuid,sender_id uuid,body text,created_at timestamptz,
  sender_name text,sender_role text
)
language plpgsql security definer set search_path='' as $$
declare
  reason_text text:=regexp_replace(coalesce(p_reason,''),'^[[:space:]]+|[[:space:]]+$','','g');
  customer uuid;
begin
  if not public.is_app_admin() then
    raise exception 'admin access required' using errcode='42501';
  end if;
  if char_length(reason_text) not between 1 and 500 then
    raise exception 'review reason must contain 1 to 500 characters' using errcode='22023';
  end if;
  select o.customer_id into customer from public.orders o where o.id=p_order_id;
  if not found then raise exception 'order unavailable' using errcode='22023'; end if;

  insert into public.admin_audit_logs(admin_id,action,reason,target_ref)
    values((select auth.uid()),'review_order_conversation',reason_text,'orders:'||p_order_id::text);
  return query
    select m.id,m.order_id,m.sender_id,m.body,m.created_at,
      coalesce(nullif(trim(sender.name),''),'Conta indisponível'),
      case when m.sender_id=customer then 'customer'::text else 'driver'::text end
    from public.order_conversation_messages m
    left join public.profiles sender on sender.id=m.sender_id
    where m.order_id=p_order_id and (p_before_id is null or m.id<p_before_id)
    order by m.id desc limit greatest(1,least(coalesce(p_limit,50),100));
end;
$$;

revoke all on function public.profile_avatar_visible(uuid),
  public.order_conversation_access(uuid),public.order_counterparty(uuid),
  public.list_order_messages(uuid,bigint,integer),public.send_order_message(uuid,text),
  public.admin_list_order_messages(uuid,text,bigint,integer) from public, anon, authenticated;
grant execute on function public.profile_avatar_visible(uuid),
  public.order_conversation_access(uuid),public.order_counterparty(uuid),
  public.list_order_messages(uuid,bigint,integer),public.send_order_message(uuid,text),
  public.admin_list_order_messages(uuid,text,bigint,integer) to authenticated;

commit;
