create table public.app_admin_access_pauses (
  user_id uuid primary key references public.app_admins(user_id) on delete cascade
);
alter table public.app_admin_access_pauses enable row level security;
revoke all on public.app_admin_access_pauses from public, anon, authenticated;

alter table public.app_admin_grant_events
  add column action text not null default 'granted',
  add column reason text,
  add constraint app_admin_access_action_reason check (
    (action = 'granted' and reason is null)
    or (action in ('paused','resumed','revoked') and reason is not null
        and char_length(btrim(reason)) between 5 and 300)
  );

-- Keep membership unchanged (Storage also uses it to quarantine originals).
-- Enforce the pause at the MFA-backed panel gate used by administrative RPCs.
create or replace function public.is_app_admin()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select coalesce(auth.jwt()->>'aal' = 'aal2', false)
    and public.admin_membership()
    and not exists (select 1 from public.app_admin_access_pauses x where x.user_id = auth.uid());
$$;

create function public.admin_access_directory(p_before bigint default null)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_team jsonb := '[]'::jsonb;
  v_events jsonb;
  v_next text;
begin
  if public.admin_can_grant_panel_access() is distinct from true then
    raise exception 'admin_access_forbidden' using errcode = '42501';
  end if;
  if p_before is null then
    select coalesce(jsonb_agg(jsonb_build_object(
      'user_id', a.user_id, 'email', u.email, 'since', a.created_at,
      'manager', g.user_id is not null,
      'paused', x.user_id is not null,
      'account_active', coalesce(not p.is_blocked and p.deleted_at is null, false)
    ) order by (g.user_id is not null) desc, lower(u.email), a.user_id), '[]'::jsonb)
    into v_team
    from public.app_admins a
    join auth.users u on u.id = a.user_id
    left join public.profiles p on p.id = a.user_id
    left join public.app_admin_grantors g on g.user_id = a.user_id
    left join public.app_admin_access_pauses x on x.user_id = a.user_id;
  end if;

  with history as materialized (
    select h.*, actor.email as actor_email, target.email as target_email
    from public.app_admin_grant_events h
    left join auth.users actor on actor.id = h.actor_id
    left join auth.users target on target.id = h.target_id
    where p_before is null or h.id < p_before
    order by h.id desc limit 41
  ), page as (select * from history order by id desc limit 40)
  select coalesce(jsonb_agg(jsonb_build_object(
    'action', action, 'reason', reason, 'at', granted_at,
    'actor', actor_email, 'target', target_email
  ) order by id desc), '[]'::jsonb),
    case when (select count(*) from history) > 40 then min(id)::text end
  into v_events, v_next from page;

  return jsonb_build_object('team', v_team, 'events', v_events, 'next', v_next);
end;
$$;

create function public.admin_change_panel_access(
  p_target uuid, p_since timestamptz, p_action text, p_reason text
)
returns boolean
language plpgsql security definer
set search_path = ''
as $$
declare
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if public.admin_can_grant_panel_access() is distinct from true
    or p_target is null or p_target = auth.uid() then
    raise exception 'admin_access_forbidden' using errcode = '42501';
  end if;
  if p_action is null or p_action not in ('paused','resumed','revoked')
    or char_length(v_reason) not between 5 and 300 then
    raise exception 'admin_access_invalid' using errcode = '22023';
  end if;
  perform 1 from public.app_admins a
    where a.user_id = p_target and a.created_at = p_since
    for update;
  if not found then return false; end if;
  if exists (select 1 from public.app_admin_grantors g where g.user_id = p_target) then
    raise exception 'admin_access_protected' using errcode = '42501';
  end if;

  if p_action = 'paused' then
    insert into public.app_admin_access_pauses(user_id)
      values (p_target) on conflict do nothing;
  elsif p_action = 'resumed' then
    if not exists(select 1 from public.profiles p
      where p.id = p_target and not p.is_blocked and p.deleted_at is null)
    then return false; end if;
    delete from public.app_admin_access_pauses where user_id = p_target;
  else
    delete from public.app_admins where user_id = p_target;
  end if;
  if not found then return false; end if;

  insert into public.app_admin_grant_events(actor_id, target_id, action, reason)
    values (auth.uid(), p_target, p_action, v_reason);
  return true;
end;
$$;

revoke all on function public.admin_access_directory(bigint),
  public.admin_change_panel_access(uuid, timestamptz, text, text)
  from public, anon, authenticated;
grant execute on function public.admin_access_directory(bigint),
  public.admin_change_panel_access(uuid, timestamptz, text, text) to authenticated;
