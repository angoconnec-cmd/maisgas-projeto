-- Only recreated images, never original files, may be put in this bucket.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('driver-document-previews','driver-document-previews',false,5242880,array['image/png']);

create table public.driver_document_preview_batches (
  driver_id uuid not null references public.drivers(id) on delete cascade,
  document_kind text not null check (document_kind in ('bi','licence','vehicle')),
  original_object_id uuid not null,
  original_updated_at timestamptz not null,
  page_paths text[] not null check (cardinality(page_paths) between 1 and 8),
  created_at timestamptz not null default now(),
  primary key (driver_id, document_kind)
);
alter table public.driver_document_preview_batches enable row level security;
revoke all on public.driver_document_preview_batches from public, anon, authenticated;
grant select, insert, update, delete on public.driver_document_preview_batches to service_role;

-- Compare the preview to the current Storage object, not simply its file name.
create function public.admin_driver_document_previews(p_driver_id uuid)
returns table(document_kind text, page_paths text[])
language sql stable security definer set search_path = '' as $$
  select p.document_kind, p.page_paths
  from public.driver_document_preview_batches p
  join public.drivers d on d.id = p.driver_id
  cross join lateral (
    select case p.document_kind when 'bi' then d.doc_bi_path
      when 'licence' then d.doc_licence_path when 'vehicle' then d.doc_vehicle_path end as original
  ) f
  join storage.objects o on o.id = p.original_object_id
    and o.updated_at = p.original_updated_at and o.name = f.original
    and o.bucket_id = case when pg_catalog.split_part(f.original,'/',2) = 'driver-docs'
      then 'private-delivery-files' else 'driver-docs' end
  where p.driver_id = p_driver_id and (select public.is_app_admin())
    and not exists (
      select 1 from pg_catalog.unnest(p.page_paths) as page(path)
      where path is null or path !~ ('^' || p.driver_id::text || '/' || p.document_kind || '/[a-f0-9]{64}/0[1-8]\.png$')
    );
$$;
revoke all on function public.admin_driver_document_previews(uuid) from public, anon;
grant execute on function public.admin_driver_document_previews(uuid) to authenticated;

create function public.can_read_driver_preview(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare driver uuid;
begin
  if not public.is_app_admin() or p_path !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/' then
    return false;
  end if;
  driver := pg_catalog.split_part(p_path,'/',1)::uuid;
  return exists (select 1 from public.admin_driver_document_previews(driver) p
    where p_path = any(p.page_paths));
end;
$$;
revoke all on function public.can_read_driver_preview(text) from public, anon;
grant execute on function public.can_read_driver_preview(text) to authenticated;

create policy "Admins can read current recreated document pages"
on storage.objects for select to authenticated
using (bucket_id = 'driver-document-previews' and public.can_read_driver_preview(name));
