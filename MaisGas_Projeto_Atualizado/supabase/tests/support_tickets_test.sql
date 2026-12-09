-- Run only against an isolated database. Fixtures are synthetic and rolled back.
begin;
do $$ begin
  if current_setting('maisgas.allow_support_test',true) is distinct from 'yes' then
    raise exception 'set maisgas.allow_support_test=yes only on an isolated database';
  end if;
end; $$;

insert into auth.users(id,email,email_confirmed_at,last_sign_in_at)
values ('65f66d9f-fd84-489d-8100-000000000001','sup-admin@example.invalid',now(),now()),
 ('65f66d9f-fd84-489d-8100-000000000002','sup-owner@example.invalid',now(),now()),
 ('65f66d9f-fd84-489d-8100-000000000003','sup-other@example.invalid',now(),now()),
 ('65f66d9f-fd84-489d-8100-000000000004','sup-driver@example.invalid',now(),now()),
 ('65f66d9f-fd84-489d-8100-000000000005','sup-blocked@example.invalid',now(),now());

insert into public.profiles(id,name,role)
values ('65f66d9f-fd84-489d-8100-000000000001','Team administrator','customer'),
 ('65f66d9f-fd84-489d-8100-000000000002','Synthetic Customer','customer'),
 ('65f66d9f-fd84-489d-8100-000000000003','Another Customer','customer'),
 ('65f66d9f-fd84-489d-8100-000000000004','Assigned Driver','driver'),
 ('65f66d9f-fd84-489d-8100-000000000005','Blocked Customer','customer')
on conflict(id) do update set name=excluded.name,role=excluded.role;
update public.profiles set is_blocked=true where id='65f66d9f-fd84-489d-8100-000000000005';
insert into public.app_admins(user_id) values ('65f66d9f-fd84-489d-8100-000000000001');
insert into public.zones(id,province,name,delivery_fee,active)
values ('support-test-zone','Namibe','Support Fixture',1800,true);
insert into public.products(id,size,name,price,active) values ('support-test-product',6,'Botija Teste',2000,true);
insert into public.drivers(id,plate,vehicle,identity_number,training_completed,approval_status)
values ('65f66d9f-fd84-489d-8100-000000000004','QA-TEST-01','car','QA-TEST-01',true,'approved');
insert into public.orders(id,customer_id,driver_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,status,accepted_at)
values ('357d326a-1d2b-4fa1-8100-000000000001','65f66d9f-fd84-489d-8100-000000000002','65f66d9f-fd84-489d-8100-000000000004','support-test-product',1,'support-test-zone','{}',2000,1800,3800,'on_the_way',now()),
 ('357d326a-1d2b-4fa1-8100-000000000002','65f66d9f-fd84-489d-8100-000000000002','65f66d9f-fd84-489d-8100-000000000004','support-test-product',1,'support-test-zone','{}',2000,1800,3800,'delivered',now());

set local role anon;
do $$ begin
  if has_function_privilege(current_user,'public.support_create_ticket(text,text,uuid)','execute') then
    raise exception 'anonymous RPC execute was granted';
  end if;
  if has_table_privilege(current_user,'public.support_tickets','select') then
    raise exception 'anonymous table access was granted';
  end if;
end; $$;

set local role authenticated;
select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000002',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000002","role":"authenticated"}',true);

do $$
declare
  ticket uuid;
  test_order uuid:='357d326a-1d2b-4fa1-8100-000000000001';
  finished uuid:='357d326a-1d2b-4fa1-8100-000000000002';
  data jsonb;
begin
  if has_table_privilege(current_user,'public.support_tickets','select,insert,update')
    or has_table_privilege(current_user,'public.support_ticket_messages','select,insert,update') then
    raise exception 'support tables directly accessible';
  end if;
  begin
    perform public.support_create_ticket('other',chr(9)||chr(10),null);
    raise exception 'whitespace body was accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.support_create_ticket('change_driver','concluído',finished);
    raise exception 'driver change accepted on inactive order';
  exception when invalid_parameter_value then null; end;
  ticket:=public.support_create_ticket('change_driver','  Preciso de ajuda.  ',test_order);
  perform set_config('maisgas.qa_support_ticket',ticket::text,true);
  data:=public.support_get_ticket(ticket);
  if not (data @> jsonb_build_object('category','change_driver','status','open','order_id',test_order))
    or not (data->'messages' @> '[{"body":"Preciso de ajuda.","from_team":false}]'::jsonb)
    or data#>'{messages,0,author_id}' is not null or data ? 'requester_name' then raise exception 'owner response incorrect'; end if;
  if jsonb_array_length(public.support_list_tickets())<>1 then raise exception 'own list failed'; end if;
  begin
    perform public.support_create_ticket('change_driver','outro pedido',test_order);
    raise exception 'duplicate active driver change allowed';
  exception when unique_violation then null; end;
  begin
    perform public.admin_support_list();
    raise exception 'ordinary customer gained admin access';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_support_reply(ticket,'pretend team');
    raise exception 'ordinary customer could pose as team';
  exception when insufficient_privilege then null; end;
  for i in 1..4 loop perform public.support_create_ticket('other','Pedido de teste '||i,null); end loop;
  begin
    perform public.support_create_ticket('other','Pedido acima do limite',null);
    raise exception 'ticket creation rate limit missing' using errcode='P0100';
  exception when raise_exception then null; end;
end; $$;

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000003',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000003","role":"authenticated"}',true);
do $$
declare ticket uuid:=current_setting('maisgas.qa_support_ticket')::uuid;
begin
  if jsonb_array_length(public.support_list_tickets())<>0 then raise exception 'other users list leaked'; end if;
  begin
    perform public.support_get_ticket(ticket);
    raise exception 'other user ticket disclosed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.support_reply(ticket,'not my ticket');
    raise exception 'foreign ticket reply allowed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.support_create_ticket('delay','not my order','357d326a-1d2b-4fa1-8100-000000000001');
    raise exception 'foreign order was linked';
  exception when insufficient_privilege then null; end;
end; $$;

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000004',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000004","role":"authenticated"}',true);
do $$ begin
  perform public.support_create_ticket('delay','Sou o entregador atribuído.','357d326a-1d2b-4fa1-8100-000000000001');
  begin
    perform public.support_create_ticket('change_driver','pedido inválido','357d326a-1d2b-4fa1-8100-000000000001');
    raise exception 'driver could request driver change';
  exception when invalid_parameter_value then null; end;
end; $$;

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000005',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000005","role":"authenticated"}',true);
do $$ begin
  begin
    perform public.support_list_tickets();
    raise exception 'blocked account accessed support';
  exception when insufficient_privilege then null; end;
end; $$;

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000001',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000001","role":"authenticated"}',true);
do $$
declare ticket uuid:=current_setting('maisgas.qa_support_ticket')::uuid;
begin
  if not public.admin_support_list('open') @> jsonb_build_array(jsonb_build_object('id',ticket,'requester_name','Synthetic Customer'))
     or public.admin_support_get(ticket)->>'requester_name' is distinct from 'Synthetic Customer'
  then raise exception 'admin ticket list not working'; end if;
  perform public.admin_support_set_status(ticket,'in_progress');
  perform public.admin_support_reply(ticket,'A equipa recebeu o seu pedido.');
  if not public.admin_support_list('in_progress') @> jsonb_build_array(jsonb_build_object('id',ticket)) then
    raise exception 'team state update ignored';
  end if;
end; $$;

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000002',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000002","role":"authenticated"}',true);
do $$
declare ticket uuid:=current_setting('maisgas.qa_support_ticket')::uuid;
begin
  if not public.support_get_ticket(ticket)->'messages' @> '[{"body":"A equipa recebeu o seu pedido.","from_team":true}]'::jsonb
    or public.support_get_ticket(ticket)#>'{messages,1,author_id}' is not null then raise exception 'team reply missing or exposes actor'; end if;
  perform public.support_reply(ticket,'Obrigado.');
end; $$;

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000001',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000001","role":"authenticated"}',true);
select public.admin_support_set_status(current_setting('maisgas.qa_support_ticket')::uuid,'resolved');

select set_config('request.jwt.claim.sub','65f66d9f-fd84-489d-8100-000000000002',true);
select set_config('request.jwt.claims','{"sub":"65f66d9f-fd84-489d-8100-000000000002","role":"authenticated"}',true);
do $$
declare ticket uuid:=current_setting('maisgas.qa_support_ticket')::uuid;
begin
  if public.support_get_ticket(ticket)->>'status' is distinct from 'resolved' then raise exception 'resolved state missing'; end if;
  begin
    perform public.support_reply(ticket,'ticket closed');
    raise exception 'reply accepted after resolution';
  exception when invalid_parameter_value then null; end;
end; $$;

reset role;
do $$ begin
  if (select status from public.orders where id='357d326a-1d2b-4fa1-8100-000000000001') is distinct from 'on_the_way'::public.order_status
     or (select driver_id from public.orders where id='357d326a-1d2b-4fa1-8100-000000000001') is distinct from '65f66d9f-fd84-489d-8100-000000000004'::uuid then
    raise exception 'support workflow changed an order or driver';
  end if;
end; $$;
rollback;
