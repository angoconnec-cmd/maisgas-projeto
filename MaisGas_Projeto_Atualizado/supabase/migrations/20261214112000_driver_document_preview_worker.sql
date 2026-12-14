-- Service-only worker queue. Normal users and admins cannot request originals here.
create function public.worker_driver_preview_jobs(p_limit integer default 2)
returns table(driver_id uuid, document_kind text, original_object_id uuid,
  original_updated_at timestamptz, bucket_id text, original_path text)
language sql stable security definer set search_path = '' as $$
  select d.id, v.kind, o.id, o.updated_at, o.bucket_id, o.name
  from public.drivers d
  cross join lateral (values ('bi', d.doc_bi_path), ('licence', d.doc_licence_path), ('vehicle', d.doc_vehicle_path)) v(kind, original)
  join storage.objects o on o.name = v.original
    and o.bucket_id = case when pg_catalog.split_part(v.original,'/',2) = 'driver-docs'
      then 'private-delivery-files' else 'driver-docs' end
  where d.approval_status::text = 'pending' and pg_catalog.split_part(o.name,'/',1) = d.id::text
    and not exists (select 1 from public.driver_document_preview_batches p
      where p.driver_id = d.id and p.document_kind = v.kind
        and p.original_object_id = o.id and p.original_updated_at = o.updated_at)
  order by o.updated_at, d.id, v.kind
  limit least(greatest(coalesce(p_limit,2),1),5);
$$;
revoke all on function public.worker_driver_preview_jobs(integer) from public, anon, authenticated;
grant execute on function public.worker_driver_preview_jobs(integer) to service_role;

create function public.worker_register_driver_preview(p_driver_id uuid,p_kind text,p_original_id uuid,
  p_original_updated_at timestamptz,p_page_paths text[])
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_original text;
begin
  if p_kind is null or p_kind not in ('bi','licence','vehicle') or
      p_page_paths is null or pg_catalog.cardinality(p_page_paths) not between 1 and 8 then
    return false;
  end if;
  select case p_kind when 'bi' then doc_bi_path when 'licence' then doc_licence_path else doc_vehicle_path end
     into v_original from public.drivers where id=p_driver_id and approval_status::text='pending';
  if v_original is null or pg_catalog.split_part(v_original,'/',1) <> p_driver_id::text or not exists (
    select 1 from storage.objects o where o.id=p_original_id and o.name=v_original
      and o.updated_at=p_original_updated_at
      and o.bucket_id = case when pg_catalog.split_part(v_original,'/',2) = 'driver-docs'
        then 'private-delivery-files' else 'driver-docs' end
  ) then return false; end if;
  if exists (
    select 1 from pg_catalog.unnest(p_page_paths) with ordinality as f(path,i)
      where path is null
        or path !~ ('^' || p_driver_id::text || '/' || p_kind || '/[a-f0-9]{64}/0' || i::text || '\.png$')
        or pg_catalog.split_part(path,'/',3) <> pg_catalog.split_part(p_page_paths[1],'/',3)
        or not exists (select 1 from storage.objects where bucket_id='driver-document-previews' and name=f.path)
  ) then return false; end if;
  insert into public.driver_document_preview_batches(driver_id,document_kind,original_object_id,original_updated_at,page_paths)
  values(p_driver_id,p_kind,p_original_id,p_original_updated_at,p_page_paths)
  on conflict(driver_id,document_kind) do update
    set original_object_id=excluded.original_object_id, original_updated_at=excluded.original_updated_at,
        page_paths=excluded.page_paths, created_at=now();
  return true;
end;
$$;
revoke all on function public.worker_register_driver_preview(uuid,text,uuid,timestamptz,text[]) from public, anon, authenticated;
grant execute on function public.worker_register_driver_preview(uuid,text,uuid,timestamptz,text[]) to service_role;
