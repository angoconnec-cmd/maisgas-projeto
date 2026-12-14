create or replace function public.admin_membership()
returns boolean language sql stable security definer set search_path='' as $$
  select exists (select 1 from public.app_admins a join public.profiles p on p.id=a.user_id
    where a.user_id=auth.uid() and not p.is_blocked and p.deleted_at is null);
$$;
revoke all on function public.admin_membership() from public, anon;
grant execute on function public.admin_membership() to authenticated;
create or replace function public.is_app_admin()
returns boolean language sql stable security definer set search_path='' as $$
  select coalesce(auth.jwt()->>'aal' = 'aal2',false) and public.admin_membership();
$$;
