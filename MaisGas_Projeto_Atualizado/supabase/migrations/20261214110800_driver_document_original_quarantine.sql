-- Quarantine driver documents at the Storage authorization boundary.
-- This only constrains reads; upload and delivery proof policies stay in force.
create policy "Driver document originals stay out of admin sessions"
on storage.objects as restrictive for select to authenticated
using (
  case
    when bucket_id = 'driver-docs'
      or (bucket_id = 'private-delivery-files' and split_part(name, '/', 2) = 'driver-docs')
    then split_part(name, '/', 1) = (select auth.uid())::text
      and not (select public.admin_membership())
    else true
  end
);
