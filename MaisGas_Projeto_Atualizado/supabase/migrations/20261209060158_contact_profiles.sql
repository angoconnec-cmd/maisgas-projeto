-- Add private contact profiles before the frontend release. Hard gates follow separately.
-- Apply after 20261209005700_order_conversations.sql.
begin;

alter table public.profiles add column avatar_path text;
alter table public.profiles add constraint profiles_avatar_path_owned check (
  avatar_path is null or
  (split_part(avatar_path, '/', 1) = id::text and
   avatar_path ~ '^[0-9a-f-]{36}/[a-f0-9]{32}[.](jpg|png|webp)$')
);
create unique index profiles_avatar_path_idx on public.profiles(avatar_path)
  where avatar_path is not null;

-- Account creation and privileged admin/registration routines remain intact.
-- Changes to the operational phone and photo are only through the checked RPC.
revoke update (phone, avatar_path) on public.profiles from public, anon, authenticated;
drop policy if exists "Users create own active customer profile" on public.profiles;
create policy "Users create own active customer profile" on public.profiles
  for insert to authenticated
  with check (
    id = (select auth.uid()) and role = 'customer' and not is_blocked and
    deleted_at is null and avatar_path is null
  );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('profile-avatars','profile-avatars',false,5242880,
          array['image/jpeg','image/png','image/webp']);

-- Private download only. Owners may preview drafts; an assigned counterpart
-- may see only the currently selected image, while the order remains active.
create function public.profile_avatar_object_visible(p_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles p
    where p.avatar_path = p_name and public.profile_avatar_visible(p.id)
  )
$$;

create function public.profile_avatar_is_selected(p_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.avatar_path = p_name
  )
$$;

revoke all on function public.profile_avatar_object_visible(text) from public, anon, authenticated;
revoke all on function public.profile_avatar_is_selected(text) from public, anon, authenticated;
grant execute on function public.profile_avatar_object_visible(text) to authenticated;
grant execute on function public.profile_avatar_is_selected(text) to authenticated;

-- Restrictive policies make sure even a broader existing or future Storage
-- grant cannot make this bucket public to all authenticated accounts.
create policy profile_avatars_select_guard on storage.objects as restrictive
  for select to authenticated using (
    bucket_id <> 'profile-avatars' or
    (public.is_current_profile_active() and (
       owner_id = (select auth.uid())::text or public.profile_avatar_object_visible(name)
    ))
  );
create policy profile_avatars_select on storage.objects for select to authenticated
  using (bucket_id = 'profile-avatars' and (
    owner_id = (select auth.uid())::text or public.profile_avatar_object_visible(name)
  ));
create policy profile_avatars_insert_guard on storage.objects as restrictive
  for insert to authenticated with check (
    bucket_id <> 'profile-avatars' or
    (public.is_current_profile_active() and
     owner_id = (select auth.uid())::text and
     split_part(name, '/', 1) = (select auth.uid())::text and
     name ~ '^[0-9a-f-]{36}/[a-f0-9]{32}[.](jpg|png|webp)$')
  );
create policy profile_avatars_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'profile-avatars' and owner_id = (select auth.uid())::text);
create policy profile_avatars_immutable on storage.objects as restrictive
  for update to authenticated
  using (bucket_id <> 'profile-avatars') with check (bucket_id <> 'profile-avatars');
create policy profile_avatars_delete_guard on storage.objects as restrictive
  for delete to authenticated using (
    bucket_id <> 'profile-avatars' or
    (public.is_current_profile_active() and owner_id = (select auth.uid())::text
     and not public.profile_avatar_is_selected(name))
  );
create policy profile_avatars_delete on storage.objects for delete to authenticated
  using (bucket_id = 'profile-avatars' and owner_id = (select auth.uid())::text);
create policy profile_avatars_anon_denied on storage.objects as restrictive
  for all to anon using (bucket_id <> 'profile-avatars') with check (bucket_id <> 'profile-avatars');

create function public.maisgas_normalize_contact_phone(p_phone text)
returns text language sql immutable set search_path = '' as $$
  select case
    when p_phone is null or p_phone !~ '^[+0-9()[:space:].-]+$' then null
    when d.n ~ '^9[0-9]{8}$' then '+244' || d.n
    when d.n ~ '^2449[0-9]{8}$' then '+' || d.n
    else null
  end
  from (select regexp_replace(p_phone,'[^0-9]','','g') as n) d
$$;

create function public.maisgas_has_contact_profile(p_profile_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.profiles p
    join storage.objects o on o.bucket_id = 'profile-avatars' and o.name = p.avatar_path
      and o.owner_id = p.id::text
    where p.id = p_profile_id and not p.is_blocked and p.deleted_at is null and
      char_length(btrim(p.name)) between 3 and 80 and
      public.maisgas_normalize_contact_phone(p.phone) is not null
  )
$$;

create function public.current_profile_is_complete()
returns boolean language sql stable security definer set search_path = '' as $$
  select public.maisgas_has_contact_profile((select auth.uid()))
$$;

create function public.save_contact_profile(p_name text, p_phone text, p_avatar_path text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_name text := btrim(coalesce(p_name,''));
  v_phone text := public.maisgas_normalize_contact_phone(p_phone);
begin
  if v_uid is null or not public.is_current_profile_active() then
    raise exception 'active account required' using errcode = '42501';
  end if;
  if char_length(v_name) not between 3 and 80 then
    raise exception 'invalid_profile_name';
  end if;
  if v_phone is null then raise exception 'invalid_profile_phone'; end if;
  if p_avatar_path is null or split_part(p_avatar_path,'/',1) <> v_uid::text or
    p_avatar_path !~ '^[0-9a-f-]{36}/[a-f0-9]{32}[.](jpg|png|webp)$' or
    not exists (
      select 1 from storage.objects o
      where o.bucket_id='profile-avatars' and o.name = p_avatar_path and o.owner_id = v_uid::text
        and (o.metadata->>'mimetype') in ('image/jpeg','image/png','image/webp')
        and case when o.metadata->>'size' ~ '^[0-9]{1,7}$'
          then (o.metadata->>'size')::numeric between 1 and 5242880 else false end
    ) then raise exception 'invalid_profile_photo';
  end if;
  update public.profiles set name=v_name, phone=v_phone, avatar_path=p_avatar_path
    where id=v_uid and not is_blocked and deleted_at is null;
  if not found then raise exception 'active account required' using errcode = '42501'; end if;
  return true;
end;
$$;

revoke all on function public.maisgas_normalize_contact_phone(text) from public, anon, authenticated;
revoke all on function public.maisgas_has_contact_profile(uuid) from public, anon, authenticated;
revoke all on function public.current_profile_is_complete() from public, anon, authenticated;
revoke all on function public.save_contact_profile(text,text,text) from public, anon, authenticated;
grant execute on function public.current_profile_is_complete() to authenticated;
grant execute on function public.save_contact_profile(text,text,text) to authenticated;

create function public.maisgas_clear_deleted_avatar()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.deleted_at is not null then new.avatar_path := null; end if;
  return new;
end;
$$;
create trigger maisgas_clear_deleted_avatar
  before update of deleted_at on public.profiles
  for each row execute function public.maisgas_clear_deleted_avatar();

revoke all on function public.maisgas_clear_deleted_avatar() from public, anon, authenticated;

commit;
