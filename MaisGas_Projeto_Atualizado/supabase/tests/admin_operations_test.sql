-- Execute as a privileged role ONLY against an isolated/test database.
-- Rolls back all fixture data and simulated operations.
begin;
do $$
begin
  if current_setting('maisgas.allow_admin_test',true) is distinct from 'yes' then
    raise exception 'set maisgas.allow_admin_test=yes only in an isolated database';
  end if;
end; $$;

insert into auth.users(id,email,email_confirmed_at,last_sign_in_at)
values ('6db5e6da-52c2-4c4c-9000-000000000001','ops-admin@example.invalid',now(),now()),
 ('6db5e6da-52c2-4c4c-9000-000000000002','ops-target@example.invalid',now(),now()),
 ('6db5e6da-52c2-4c4c-9000-000000000003','ops-other@example.invalid',now(),now()),
 ('6db5e6da-52c2-4c4c-9000-000000000004','ops-driver@example.invalid',now(),now()),
 ('6db5e6da-52c2-4c4c-9000-000000000005','ops-rejected@example.invalid',now(),now());

insert into public.profiles(id,name,role)
values ('6db5e6da-52c2-4c4c-9000-000000000001','Ops Admin','customer'),
 ('6db5e6da-52c2-4c4c-9000-000000000002','Test Customer','customer'),
 ('6db5e6da-52c2-4c4c-9000-000000000003','Other Customer','customer'),
 ('6db5e6da-52c2-4c4c-9000-000000000004','Test Driver','driver'),
 ('6db5e6da-52c2-4c4c-9000-000000000005','Other Driver','driver')
on conflict (id) do update set name=excluded.name,role=excluded.role;

insert into public.app_admins(user_id) values ('6db5e6da-52c2-4c4c-9000-000000000001');

insert into public.zones(id,province,name,delivery_fee,active)
values('ops-zone-a','Namibe','Ops A',1800,true),('ops-zone-b','Namibe','Ops B',1800,true);
insert into public.products(id,size,name,price,active) values ('ops-gas',6,'Botija Teste',2000,true);
insert into public.drivers(id,plate,vehicle,identity_number,training_completed,doc_bi_path,doc_licence_path,doc_vehicle_path)
values ('6db5e6da-52c2-4c4c-9000-000000000004','QA-OPS-01','car','QA-OPS-01',true,'qa/bi','qa/lic','qa/vehicle'),
 ('6db5e6da-52c2-4c4c-9000-000000000005','QA-OPS-02','car','QA-OPS-02',true,'qa/bi2','qa/lic2','qa/vehicle2');

insert into public.orders(id,customer_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,created_at)
values ('6aa2102b-c828-4f4c-9000-000000000001','6db5e6da-52c2-4c4c-9000-000000000002','ops-gas',1,'ops-zone-a','{}',2000,1800,3800,now()-interval '3 hours'),
 ('6aa2102b-c828-4f4c-9000-000000000002','6db5e6da-52c2-4c4c-9000-000000000002','ops-gas',1,'ops-zone-b','{}',2000,1800,3800,now()-interval '3 hours'),
 ('6aa2102b-c828-4f4c-9000-000000000003','6db5e6da-52c2-4c4c-9000-000000000002','ops-gas',1,'ops-zone-b','{}',2000,1800,3800,now()-interval '3 hours');
update public.orders set driver_id='6db5e6da-52c2-4c4c-9000-000000000004',status='accepted',accepted_at=now()-interval '91 minutes'
  where id in ('6aa2102b-c828-4f4c-9000-000000000002','6aa2102b-c828-4f4c-9000-000000000003');
update public.orders set status='on_the_way' where id='6aa2102b-c828-4f4c-9000-000000000003';
update public.orders set status='delivered',delivered_at=clock_timestamp() where id='6aa2102b-c828-4f4c-9000-000000000003';

set local role authenticated;
select set_config('request.jwt.claim.sub','6db5e6da-52c2-4c4c-9000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"6db5e6da-52c2-4c4c-9000-000000000002","role":"authenticated"}',true);

do $$
begin
  if public.admin_panel_allowed() then raise exception 'ordinary account saw panel'; end if;
  begin
    perform public.admin_ops_overview();
    raise exception 'ordinary account obtained overview';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_list_accounts('ops-target',null,null,0,20);
    raise exception 'ordinary account obtained Auth fields';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_review_driver('6db5e6da-52c2-4c4c-9000-000000000004',true,null);
    raise exception 'ordinary account reviewed a driver';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_manage_user('6db5e6da-52c2-4c4c-9000-000000000003','block','QA reason');
    raise exception 'ordinary account blocked another user';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_send_message('6db5e6da-52c2-4c4c-9000-000000000003','QA message');
    raise exception 'ordinary account sent an admin message';
  exception when insufficient_privilege then null; end;
  if has_column_privilege(current_user,'public.profiles','is_blocked','UPDATE') then
    raise exception 'ordinary account can change protected profile flags directly';
  end if;
end; $$;

select set_config('request.jwt.claim.sub','6db5e6da-52c2-4c4c-9000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"6db5e6da-52c2-4c4c-9000-000000000001","role":"authenticated"}',true);

do $$
declare
  v_target uuid:='6db5e6da-52c2-4c4c-9000-000000000002';
  v_driver uuid:='6db5e6da-52c2-4c4c-9000-000000000004';
  v_rejected uuid:='6db5e6da-52c2-4c4c-9000-000000000005';
  v_message uuid;
  v_data jsonb;
begin
  if not public.admin_panel_allowed() then raise exception 'admin denied'; end if;
  if (public.admin_list_accounts('ops-admin','admin','active',0,25)->>'total')::int<>1 then raise exception 'admin role filter incorrect'; end if;
  v_data:=public.admin_list_accounts('ops-target','customer','active',0,25);
  if (v_data->>'total')::int<>1 or v_data#>>'{rows,0,last_sign_in_at}' is null then raise exception 'login data missing'; end if;
  if (public.admin_list_orders('unassigned','searching','ops-zone-a',null,0,25)->>'total')::int<>1 then raise exception 'unassigned queue incorrect'; end if;
  if (public.admin_list_orders('late',null,'ops-zone-b',null,0,25)->>'total')::int<>1 then raise exception 'late queue/filter incorrect'; end if;
  if (public.admin_ops_overview()->>'late_orders')::bigint<>(public.admin_list_orders('late',null,null,null,0,25)->>'total')::bigint then
    raise exception 'overview and drilldown differ';
  end if;
  v_data:=public.admin_order_timeline('6aa2102b-c828-4f4c-9000-000000000003');
  if jsonb_path_query_array(v_data,'$[*].event') <> '["created","assigned","on_the_way","delivered"]'::jsonb then raise exception 'timeline incorrect: %',v_data; end if;

  if not public.admin_review_driver(v_driver,true,null) then raise exception 'approval failed'; end if;
  begin
    perform public.admin_review_driver(v_rejected,false,chr(9)||chr(10));
    raise exception 'rejection accepted missing reason';
  exception when invalid_parameter_value then null; end;
  if not public.admin_review_driver(v_rejected,false,'Documento de teste ilegível') then raise exception 'reject failed'; end if;
  begin
    perform public.admin_manage_user(v_target,'block');
    raise exception 'old API accepted missing reason';
  exception when invalid_parameter_value then null; end;
  if not public.admin_manage_user(v_target,'block','Motivo de teste') then raise exception 'block failed'; end if;
  if (public.admin_list_accounts('ops-target','customer','blocked',0,25)->>'total')::int<>1 then raise exception 'block state missing'; end if;
  if not public.admin_manage_user(v_target,'unblock','Revisão de teste') then raise exception 'unblock failed'; end if;
  if not public.admin_save_catalog('products','ops-gas','{"name":"Botija Teste","size":6,"price":2200,"active":true}',false) then raise exception 'catalogue save failed'; end if;
  v_data:=public.admin_account_detail(v_target);
  if not (v_data->'audit' @> '[{"action":"block_user","reason":"Motivo de teste"},{"action":"unblock_user","reason":"Revisão de teste"}]'::jsonb) then
    raise exception 'reason audit missing';
  end if;
  if not (public.admin_account_detail(v_driver)->'audit' @> '[{"action":"approve_driver"}]'::jsonb) then raise exception 'approval audit missing'; end if;
  begin
    perform public.admin_send_message(v_target,chr(9)||chr(10));
    raise exception 'whitespace message accepted';
  exception when invalid_parameter_value then null; end;
  v_message:=public.admin_send_message(v_target,'Mensagem privada de teste');
  perform set_config('maisgas.qa_message_id',v_message::text,true);
  v_data:=public.admin_account_detail(v_target);
  if v_data#>>'{messages,0,body}'<>'Mensagem privada de teste' or v_data#>>'{messages,0,read_at}' is not null then
    raise exception 'sent message not shown correctly';
  end if;
end; $$;

select set_config('request.jwt.claim.sub','6db5e6da-52c2-4c4c-9000-000000000003',true);
select set_config('request.jwt.claims','{"sub":"6db5e6da-52c2-4c4c-9000-000000000003","role":"authenticated"}',true);
do $$
begin
  if jsonb_array_length(public.list_my_admin_messages())<>0 or public.mark_admin_message_read(current_setting('maisgas.qa_message_id')::uuid) then
    raise exception 'message isolation failed';
  end if;
end; $$;

select set_config('request.jwt.claim.sub','6db5e6da-52c2-4c4c-9000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"6db5e6da-52c2-4c4c-9000-000000000002","role":"authenticated"}',true);
do $$
declare v_first text;
begin
  if jsonb_array_length(public.list_my_admin_messages())<>1 then raise exception 'intended inbox missing message'; end if;
  if not public.mark_admin_message_read(current_setting('maisgas.qa_message_id')::uuid) then raise exception 'recipient could not mark read'; end if;
  v_first := public.list_my_admin_messages()#>>'{0,read_at}';
  if v_first is null then raise exception 'receipt was not stored'; end if;
  if not public.mark_admin_message_read(current_setting('maisgas.qa_message_id')::uuid) or v_first is distinct from (public.list_my_admin_messages()#>>'{0,read_at}') then
    raise exception 'receipt was not idempotent';
  end if;
end; $$;

reset role;
update public.profiles set is_blocked=true where id='6db5e6da-52c2-4c4c-9000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','6db5e6da-52c2-4c4c-9000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"6db5e6da-52c2-4c4c-9000-000000000001","role":"authenticated"}',true);
do $$
begin
  if public.admin_panel_allowed() then raise exception 'blocked admin still has panel access'; end if;
end; $$;
reset role;
select set_config('request.jwt.claim.sub','',true);
select set_config('request.jwt.claims','{}',true);
do $$
begin
  if (select approval_status from public.drivers where id='6db5e6da-52c2-4c4c-9000-000000000004')<>'approved'
     or (select price from public.products where id='ops-gas')<>2200
     or not exists(select 1 from public.admin_audit_logs where action='update_catalog' and target_ref='products:ops-gas')
     or not exists(select 1 from public.admin_messages where id=current_setting('maisgas.qa_message_id')::uuid and read_at is not null)
  then raise exception 'persisted state invalid'; end if;
end; $$;
rollback;
