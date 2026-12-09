-- Stage with accepting=false. Enable only after the publication/privacy checklist.
begin;

create schema if not exists maisgas_driver_private;
revoke all on schema maisgas_driver_private from public, anon, authenticated;
create table maisgas_driver_private.settings (
  singleton boolean primary key default true check(singleton),
  accepting boolean not null default false
);
insert into maisgas_driver_private.settings default values;
create table maisgas_driver_private.verifications (
  id uuid primary key references public.drivers(id) on delete cascade,
  revision uuid not null default gen_random_uuid() unique,
  birth_date date not null,
  bi_path text not null,
  licence_path text,
  vehicle_path text not null,
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by uuid
);
create table maisgas_driver_private.document_access (
  id bigint generated always as identity primary key,
  revision uuid not null,
  applicant_id uuid not null,
  admin_id uuid not null,
  session_id uuid not null,
  kind text not null check(kind in ('bi','licence','vehicle')),
  opened_at timestamptz not null default clock_timestamp()
);
create index driver_document_access_lookup on maisgas_driver_private.document_access
  (revision, admin_id, session_id, kind, opened_at desc);
alter table maisgas_driver_private.settings enable row level security;
alter table maisgas_driver_private.verifications enable row level security;
alter table maisgas_driver_private.document_access enable row level security;
revoke all on all tables in schema maisgas_driver_private from public, anon, authenticated, service_role;

create function maisgas_driver_private.accepting() returns boolean language sql stable
set search_path='' as $$
  select accepting from maisgas_driver_private.settings where singleton;
$$;
create function maisgas_driver_private.is_adult(p_date date) returns boolean language sql stable
set search_path='' as $$
  select coalesce(isfinite(p_date) and p_date >= date '1900-01-01'
    and (p_date + interval '18 years')::date <= (statement_timestamp() at time zone 'Africa/Luanda')::date, false);
$$;
create function public.driver_document_enrolment() returns jsonb language plpgsql stable security definer
set search_path='' as $$
begin
  if not public.is_current_profile_active() then raise exception 'active account required' using errcode='42501'; end if;
  return jsonb_build_object(
    'accepting',maisgas_driver_private.accepting(),
    'submitted',exists(select 1 from maisgas_driver_private.verifications where id=auth.uid()),
    'today',(statement_timestamp() at time zone 'Africa/Luanda')::date
  );
end;
$$;
create function public.maisgas_can_upload_driver_document(p_path text) returns boolean language plpgsql security definer
set search_path='' as $$
declare v_uid uuid:=auth.uid();
begin
  if v_uid is null or split_part(p_path,'/',1) is distinct from v_uid::text or
     not maisgas_driver_private.accepting() then return false; end if;
  perform 1 from public.profiles where id=v_uid for update;
  return public.is_current_profile_active()
    and (select count(*) from storage.objects o where o.bucket_id='driver-verification-private'
      and o.owner_id=v_uid::text and o.created_at>statement_timestamp()-interval '1 day') < 12
    and p_path ~ '^[0-9a-f-]{36}/(bi|licence|vehicle)-[0-9a-f]{32}[.](jpg|png|webp)$'
    and not exists (select 1 from public.drivers d where d.id=auth.uid() and
      (d.approval_status='approved' or (d.approval_status='pending' and exists
        (select 1 from maisgas_driver_private.verifications v where v.id=d.id))));
end;
$$;
create function public.maisgas_can_read_driver_document(p_path text) returns boolean language sql stable security definer
set search_path='' as $$
  select public.is_app_admin() and exists (
    select 1 from maisgas_driver_private.verifications v
    join public.drivers d on d.id=v.id and d.approval_status='pending'
    join public.profiles p on p.id=v.id and not p.is_blocked and p.deleted_at is null
    join maisgas_driver_private.document_access a on a.revision=v.revision
    where v.reviewed_at is null
      and a.admin_id=auth.uid() and a.session_id=nullif(auth.jwt()->>'session_id','')::uuid
      and a.opened_at > statement_timestamp()-interval '45 seconds'
      and p_path=case a.kind when 'bi' then v.bi_path when 'licence' then v.licence_path else v.vehicle_path end
  );
$$;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('driver-verification-private','driver-verification-private',false,5242880,array['image/jpeg','image/png','image/webp']);
create policy maisgas_driver_verify_upload on storage.objects for insert to authenticated with check (
  bucket_id='driver-verification-private' and owner_id=auth.uid()::text
  and storage.allow_only_operation('object.upload'));
create policy maisgas_driver_verify_upload_guard on storage.objects as restrictive for insert to authenticated,anon with check (
  bucket_id<>'driver-verification-private' or (
    owner_id=auth.uid()::text and storage.allow_only_operation('object.upload')
    and public.maisgas_can_upload_driver_document(name)));
create policy maisgas_driver_verify_read on storage.objects for select to authenticated using (
  bucket_id='driver-verification-private' and storage.allow_only_operation('object.get_authenticated'));
create policy maisgas_driver_verify_authenticated_only on storage.objects as restrictive for select to authenticated,anon using (
  bucket_id<>'driver-verification-private'
  or (storage.allow_only_operation('object.get_authenticated') and public.maisgas_can_read_driver_document(name)));
create policy maisgas_driver_verify_no_client_delete on storage.objects as restrictive for delete to authenticated,anon using (
  bucket_id<>'driver-verification-private');
create policy maisgas_driver_verify_legacy_read_guard on storage.objects as restrictive for select to authenticated,anon using (
  bucket_id <> 'driver-docs' and not (bucket_id='private-delivery-files' and split_part(name,'/',2)='driver-docs'));
create policy maisgas_driver_verify_legacy_write_guard on storage.objects as restrictive for insert to authenticated,anon with check (
  bucket_id <> 'driver-docs' and not (bucket_id='private-delivery-files' and split_part(name,'/',2)='driver-docs'));
create policy maisgas_driver_verify_objects_immutable on storage.objects as restrictive for update to authenticated,anon using (
  bucket_id not in ('driver-docs','driver-verification-private')
  and not (bucket_id='private-delivery-files' and split_part(name,'/',2)='driver-docs'))
with check (bucket_id not in ('driver-docs','driver-verification-private')
  and not (bucket_id='private-delivery-files' and split_part(name,'/',2)='driver-docs'));

create function maisgas_driver_private.document_exists(p_user uuid,p_kind text,p_path text)
returns boolean language sql stable set search_path='' as $$
  select coalesce(split_part(p_path,'/',1)=p_user::text and
    split_part(split_part(p_path,'/',2),'-',1)=p_kind and
    p_path ~ '^[0-9a-f-]{36}/(bi|licence|vehicle)-[0-9a-f]{32}[.](jpg|png|webp)$' and
    exists(select 1 from storage.objects o where o.bucket_id='driver-verification-private'
    and o.name=p_path and o.owner_id=p_user::text),false);
$$;

-- Old clients must not upload or file requests without the age check.
create or replace function public.submit_driver_application(
  p_name text,p_phone text,p_plate text,p_vehicle text,p_identity text,
  p_bi_path text,p_licence_path text,p_vehicle_path text,p_training boolean
) returns void language plpgsql security invoker set search_path='' as $$
begin raise exception 'actualize o +Gás para fazer o cadastro de entregador' using errcode='22023'; end;
$$;
revoke all on function public.register_driver(text,text,text,text,text,text,text,boolean) from public,anon,authenticated,service_role;

create function public.submit_driver_application_verified(
  p_vehicle text,p_plate text,p_birth_date date,p_bi_path text,p_licence_path text,p_vehicle_path text,p_training boolean
) returns void language plpgsql security definer set search_path='' as $$
declare
  v_uid uuid:=auth.uid();
  v_plate text:=upper(trim(coalesce(p_plate,'')));
begin
  if v_uid is null then raise exception 'active account required' using errcode='42501'; end if;
  perform 1 from public.profiles where id=v_uid for update;
  if not public.is_current_profile_active() then raise exception 'active account required' using errcode='42501'; end if;
  if not maisgas_driver_private.accepting() then raise exception 'driver enrolment unavailable'; end if;
  if not maisgas_driver_private.is_adult(p_birth_date) then raise exception 'minimum age is 18' using errcode='22023'; end if;
  if char_length(v_plate) not between 5 and 24 or p_vehicle is null or p_vehicle not in ('car','van','tricycle') or
     p_training is not true then raise exception 'invalid vehicle or missing training' using errcode='22023'; end if;
  perform 1 from public.drivers where id=v_uid for update;
  if exists(select 1 from public.drivers d where d.id=v_uid and (d.approval_status='approved' or
       (d.approval_status='pending' and exists(select 1 from maisgas_driver_private.verifications v where v.id=v_uid))))
  then raise exception 'application already submitted' using errcode='22023'; end if;
  if not maisgas_driver_private.document_exists(v_uid,'bi',p_bi_path)
     or not maisgas_driver_private.document_exists(v_uid,'vehicle',p_vehicle_path)
     or (p_vehicle in ('car','van') and not maisgas_driver_private.document_exists(v_uid,'licence',p_licence_path))
     or (p_vehicle not in ('car','van') and p_licence_path is not null)
  then raise exception 'required documents missing' using errcode='22023'; end if;

  update public.profiles set role='driver' where id=v_uid;
  -- The photo is sufficient; don't copy a separate BI number into profiles/drivers.
  insert into public.drivers (id,plate,vehicle,identity_number,training_completed,online)
    values(v_uid,v_plate,p_vehicle,'',true,false)
    on conflict(id) do update set plate=excluded.plate,vehicle=excluded.vehicle,identity_number='',
      doc_bi_path=null,doc_licence_path=null,doc_vehicle_path=null,online=false,
      training_completed=true,approval_status='pending',rejection_reason=null;

  insert into maisgas_driver_private.verifications(id,birth_date,bi_path,licence_path,vehicle_path)
    values(v_uid,p_birth_date,p_bi_path,p_licence_path,p_vehicle_path)
    on conflict(id) do update set revision=excluded.revision,birth_date=excluded.birth_date,bi_path=excluded.bi_path,
      licence_path=excluded.licence_path,vehicle_path=excluded.vehicle_path,submitted_at=excluded.submitted_at,
      reviewed_at=null,reviewed_by=null;
end;
$$;

create function public.admin_driver_verification(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  select jsonb_build_object('revision',v.revision,'birth_date',v.birth_date,'licence',v.licence_path is not null)
    into result from maisgas_driver_private.verifications v
    join public.drivers d on d.id=v.id and d.approval_status='pending'
    join public.profiles p on p.id=v.id and not p.is_blocked and p.deleted_at is null
    where v.id=p_id and v.reviewed_at is null;
  return result;
end;
$$;
create function public.admin_access_driver_document(p_id uuid,p_revision uuid,p_kind text)
returns text language plpgsql security definer set search_path='' as $$
declare
  v_session uuid:=nullif(auth.jwt()->>'session_id','')::uuid;
  v_path text;
begin
  if not public.is_app_admin() or v_session is null then raise exception 'admin session required' using errcode='42501'; end if;
  select case p_kind when 'bi' then v.bi_path when 'licence' then v.licence_path when 'vehicle' then v.vehicle_path end
    into v_path from maisgas_driver_private.verifications v
    join public.drivers d on d.id=v.id and d.approval_status='pending'
    join public.profiles p on p.id=v.id and not p.is_blocked and p.deleted_at is null
    where v.id=p_id and v.revision=p_revision and v.reviewed_at is null;
  if v_path is null or not maisgas_driver_private.document_exists(p_id,p_kind,v_path) then
    raise exception 'document unavailable' using errcode='22023'; end if;
  insert into maisgas_driver_private.document_access (revision,applicant_id,admin_id,session_id,kind)
    values(p_revision,p_id,auth.uid(),v_session,p_kind);
  return v_path;
end;
$$;

create function public.admin_approve_verified_driver(p_id uuid,p_revision uuid,p_confirmed boolean)
returns boolean language plpgsql security definer set search_path='' as $$
declare
  v_session uuid:=nullif(auth.jwt()->>'session_id','')::uuid;
  v_driver public.drivers%rowtype;
  v_doc maisgas_driver_private.verifications%rowtype;
  v_expected text[];
begin
  if not public.is_app_admin() or v_session is null then raise exception 'admin session required' using errcode='42501'; end if;
  if p_confirmed is not true or p_id=auth.uid() then raise exception 'independent document review required' using errcode='22023'; end if;
  perform 1 from public.profiles where id=p_id and not is_blocked and deleted_at is null for update;
  if not found then raise exception 'active applicant required' using errcode='22023'; end if;
  select * into v_driver from public.drivers where id=p_id and approval_status='pending' for update;
  if not found then raise exception 'pending registration required' using errcode='22023'; end if;
  select * into v_doc from maisgas_driver_private.verifications where id=p_id and revision=p_revision and reviewed_at is null for update;
  if not found or not maisgas_driver_private.is_adult(v_doc.birth_date) or not v_driver.training_completed or
    not maisgas_driver_private.document_exists(p_id,'bi',v_doc.bi_path) or
    not maisgas_driver_private.document_exists(p_id,'vehicle',v_doc.vehicle_path) or
    (v_driver.vehicle in ('car','van') and not maisgas_driver_private.document_exists(p_id,'licence',v_doc.licence_path))
  then raise exception 'incomplete registration' using errcode='22023'; end if;
  v_expected:=case when v_driver.vehicle in ('car','van') then array['bi','licence','vehicle'] else array['bi','vehicle'] end;
  if exists(select 1 from unnest(v_expected) as required(kind) where not exists(
    select 1 from maisgas_driver_private.document_access a where a.revision=p_revision and a.kind=required.kind
      and a.admin_id=auth.uid() and a.session_id=v_session and a.opened_at>statement_timestamp()-interval '1 day'
  )) then raise exception 'inspect all required documents first' using errcode='22023'; end if;
  update public.drivers set approval_status='approved',rejection_reason=null,online=false where id=p_id;
  update maisgas_driver_private.verifications set reviewed_at=clock_timestamp(),reviewed_by=auth.uid() where id=p_id;
  insert into public.admin_audit_logs(admin_id,target_user_id,action) values(auth.uid(),p_id,'approve_driver');
  return true;
end;
$$;

-- Old admin entry point still supports audited rejection, but cannot approve
-- without the current revision, explicit attest and per-document access records.
create or replace function public.admin_review_driver(p_id uuid,p_approved boolean,p_reason text default null)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_reason text:=nullif(regexp_replace(coalesce(p_reason,''),'^[[:space:]]+|[[:space:]]+$','','g'),'');
begin
  if not public.is_app_admin() then raise exception 'admin access required' using errcode='42501'; end if;
  if p_approved is distinct from false then raise exception 'use the updated document review' using errcode='22023'; end if;
  if v_reason is null or char_length(v_reason)>1000 then raise exception 'invalid reason' using errcode='22023'; end if;
  perform 1 from public.profiles where id=p_id for update;
  if not public.maisgas_admin_review_driver_impl(p_id,false,v_reason) then return false; end if;
  update maisgas_driver_private.verifications set reviewed_at=clock_timestamp(),reviewed_by=auth.uid() where id=p_id;
  insert into public.admin_audit_logs(admin_id,target_user_id,action,reason) values(auth.uid(),p_id,'reject_driver',v_reason);
  return true;
end;
$$;

revoke all on function
  public.driver_document_enrolment(),public.maisgas_can_upload_driver_document(text),
  public.maisgas_can_read_driver_document(text),public.submit_driver_application_verified(text,text,date,text,text,text,boolean),
  public.admin_driver_verification(uuid),public.admin_access_driver_document(uuid,uuid,text),
  public.admin_approve_verified_driver(uuid,uuid,boolean)
from public,anon,authenticated,service_role;
grant execute on function
  public.driver_document_enrolment(),public.maisgas_can_upload_driver_document(text),
  public.maisgas_can_read_driver_document(text),public.submit_driver_application_verified(text,text,date,text,text,text,boolean),
  public.admin_driver_verification(uuid),public.admin_access_driver_document(uuid,uuid,text),
  public.admin_approve_verified_driver(uuid,uuid,boolean)
to authenticated;

commit;
