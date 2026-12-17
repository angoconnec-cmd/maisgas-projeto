create table public.app_admin_grantors (
  user_id uuid primary key references public.app_admins(user_id) on delete cascade
);

create table public.app_admin_grant_events (
  id bigint generated always as identity primary key,
  actor_id uuid not null,
  target_id uuid not null,
  granted_at timestamptz not null default now()
);

alter table public.app_admin_grantors enable row level security;
alter table public.app_admin_grant_events enable row level security;
revoke all on public.app_admin_grantors, public.app_admin_grant_events
  from public, anon, authenticated;

-- Delegation is opt-in for existing admins, never inherited by new admins.
create function public.admin_can_grant_panel_access()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select public.admin_panel_allowed()
    and exists(select 1 from public.app_admin_grantors g where g.user_id = auth.uid());
$$;

-- Without a target UID, preview one exact email; with a UID, confirm that same
-- identity. Membership and its audit event are written in one transaction.
create function public.admin_grant_panel_access(p_email text, p_target uuid default null)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_target uuid;
begin
  if public.admin_can_grant_panel_access() is distinct from true then
    raise exception 'admin_grant_forbidden' using errcode = '42501';
  end if;
  if char_length(v_email) > 254 or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+$' then
    return jsonb_build_object('status', 'invalid_email');
  end if;
  begin
    select u.id into strict v_target
    from auth.users u join public.profiles p on p.id = u.id
    where lower(u.email) = v_email and u.email_confirmed_at is not null
      and not p.is_blocked and p.deleted_at is null
      and exists (
        select 1 from auth.identities i where i.user_id = u.id and i.provider = 'google'
          and i.identity_data->>'email_verified' = 'true'
          and lower(i.identity_data->>'email') = v_email
      )
    for share of u, p;
  exception
    when no_data_found or too_many_rows then
      return jsonb_build_object('status', 'not_eligible');
  end;
  if p_target is not null and p_target <> v_target then
    return jsonb_build_object('status', 'not_eligible');
  end if;
  if exists(select 1 from public.app_admins where user_id = v_target) then
    return jsonb_build_object('status', 'already_admin');
  end if;
  if p_target is null then
    return jsonb_build_object('status', 'ready', 'email', v_email, 'user_id', v_target);
  end if;

  insert into public.app_admins(user_id) values (v_target)
  on conflict (user_id) do nothing;
  if not found then
    return jsonb_build_object('status', 'already_admin');
  end if;
  insert into public.app_admin_grant_events(actor_id, target_id)
  values (auth.uid(), v_target);
  return jsonb_build_object('status', 'granted');
end;
$$;

revoke all on function public.admin_can_grant_panel_access() from public, anon, authenticated;
revoke all on function public.admin_grant_panel_access(text, uuid) from public, anon, authenticated;
grant execute on function public.admin_can_grant_panel_access() to authenticated;
grant execute on function public.admin_grant_panel_access(text, uuid) to authenticated;
