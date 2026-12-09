-- No row is seeded: existing pilot continues, and draft text cannot be accepted.
-- Publish reviewed versioned text and activate only after users have supported builds.
begin;
create table public.legal_releases (
  version text primary key check (length(version) between 1 and 80),
  terms text not null check (length(btrim(terms)) > 0),
  privacy text not null check (length(btrim(privacy)) > 0),
  active boolean not null default false,
  published_at timestamptz
);
create unique index legal_releases_single_active on public.legal_releases(active)
  where active;
create table public.legal_acceptances (
  user_id uuid not null references auth.users(id) on delete cascade,
  version text not null references public.legal_releases(version),
  accepted_at timestamptz not null default clock_timestamp(),
  primary key (user_id, version)
);
alter table public.legal_releases enable row level security;
alter table public.legal_acceptances enable row level security;
revoke all on public.legal_releases, public.legal_acceptances
  from public, anon, authenticated;
grant select on public.legal_releases to anon, authenticated;
create policy legal_release_read on public.legal_releases
  for select to anon, authenticated using (active);

create function public.maisgas_guard_terms_release()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.published_at := case when new.active then clock_timestamp() else null end;
    return new;
  end if;
  if new.version is distinct from old.version or new.terms is distinct from old.terms
     or new.privacy is distinct from old.privacy then
    raise exception 'create_a_new_legal_version';
  end if;
  if new.active and old.published_at is null then
    new.published_at := clock_timestamp();
  else
    new.published_at := old.published_at;
  end if;
  return new;
end;
$$;
create trigger maisgas_legal_release_immutable before insert or update
on public.legal_releases for each row execute function public.maisgas_guard_terms_release();

create function public.maisgas_record_email_terms()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  active_version text;
begin
  select version into active_version from public.legal_releases where active for share;
  if active_version is not null and coalesce(new.raw_app_meta_data->>'provider', '') = 'email' then
    -- The version in the signup request is an affirmative assertion, not a
    -- trusted acceptance status. The authenticated identity and time are server-set.
    if new.raw_user_meta_data->>'accepted_terms_version' is distinct from active_version then
      raise exception 'terms_acceptance_required';
    end if;
    insert into public.legal_acceptances (user_id, version) values (new.id, active_version);
  end if;
  return new;
end;
$$;
create trigger maisgas_email_signup_terms after insert
on auth.users for each row execute function public.maisgas_record_email_terms();

create function public.maisgas_accept_terms(p_version text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  account_id uuid := auth.uid();
begin
  if account_id is null or not exists (select 1 from auth.users
    where id = account_id and email_confirmed_at is not null) then
    raise exception 'verified_account_required';
  end if;
  perform 1 from public.legal_releases where active and version = p_version for share;
  if not found then raise exception 'terms_version_changed'; end if;
  insert into public.legal_acceptances (user_id, version) values (account_id, p_version)
    on conflict do nothing;
end;
$$;

create function public.maisgas_terms_satisfied_for(p_user uuid, p_version text)
returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (
    select 1 from public.legal_releases l
    where l.active and (p_version is null or l.version = p_version)
      and not exists (select 1 from auth.users u
        where u.id = p_user and u.created_at <
          (select min(previous.published_at) from public.legal_releases previous))
      and not exists (select 1 from public.legal_acceptances a
        where a.user_id = p_user and a.version = l.version)
  );
$$;

create function public.maisgas_terms_satisfied(p_version text)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and
    (not exists (select 1 from public.legal_releases where active)
      or (exists (select 1 from public.legal_releases where active and version=p_version)
        and public.maisgas_terms_satisfied_for(auth.uid(), p_version)));
$$;

create function public.maisgas_guard_operation_terms()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'orders' then
    if (tg_op = 'INSERT' or new.customer_id is distinct from old.customer_id)
       and not public.maisgas_terms_satisfied_for(new.customer_id, null) then
      raise exception 'terms_acceptance_required';
    end if;
    if new.driver_id is not null
       and (tg_op = 'INSERT' or new.driver_id is distinct from old.driver_id)
       and not public.maisgas_terms_satisfied_for(new.driver_id, null) then
      raise exception 'terms_acceptance_required';
    end if;
  elsif tg_op = 'INSERT' or (new.online and not old.online)
      or (new.approval_status = 'pending' and old.approval_status = 'rejected') then
    if not public.maisgas_terms_satisfied_for(new.id, null) then
      raise exception 'terms_acceptance_required';
    end if;
  end if;
  return new;
end;
$$;
create trigger maisgas_order_requires_terms before insert or update of customer_id, driver_id
on public.orders for each row execute function public.maisgas_guard_operation_terms();
create trigger maisgas_driver_requires_terms before insert or update of online, approval_status
on public.drivers for each row execute function public.maisgas_guard_operation_terms();

revoke all on function public.maisgas_guard_terms_release(),
  public.maisgas_record_email_terms(), public.maisgas_terms_satisfied_for(uuid,text),
  public.maisgas_guard_operation_terms(), public.maisgas_accept_terms(text),
  public.maisgas_terms_satisfied(text) from public, anon, authenticated;
grant execute on function public.maisgas_accept_terms(text),
  public.maisgas_terms_satisfied(text) to authenticated;
commit;
