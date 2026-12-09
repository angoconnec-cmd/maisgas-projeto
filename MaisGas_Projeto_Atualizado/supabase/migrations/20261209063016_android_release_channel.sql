begin;
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values (
  'maisgas-android-releases', 'maisgas-android-releases', false, 50000000,
  array['application/json', 'application/vnd.android.package-archive']
)
on conflict (id) do nothing;

create policy "Active users read verified Android release files"
on storage.objects for select to authenticated
using (
  bucket_id = 'maisgas-android-releases'
  and (name = 'android.json' or name ~ '^mais-gas-android-v[1-9][0-9]*[.]apk$')
  and (select public.is_current_profile_active())
);
commit;
