-- Isolated fixture test only. This script populates fake users, then rolls back.
begin;
alter table public.profiles add column avatar_path text;
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-000000000001','customer@example.test'),
 ('00000000-0000-0000-0000-000000000002','driver@example.test'),
 ('00000000-0000-0000-0000-000000000003','outsider@example.test'),
 ('00000000-0000-0000-0000-000000000004','moderator@example.test'),
 ('00000000-0000-0000-0000-000000000005','blocked-admin@example.test');
insert into public.profiles(id,name,phone,role,avatar_path,is_blocked) values
 ('00000000-0000-0000-0000-000000000001','Cliente Local','923 000 001','customer','customer/photo.jpg',false),
 ('00000000-0000-0000-0000-000000000002','Entregador Local','00244 922 000 002','driver','driver/photo.jpg',false),
 ('00000000-0000-0000-0000-000000000003','Pessoa Sem Pedido',null,'customer',null,false),
 ('00000000-0000-0000-0000-000000000004','Moderação',null,'customer',null,false),
 ('00000000-0000-0000-0000-000000000005','Admin bloqueado',null,'customer',null,true);
insert into public.app_admins(user_id) values
 ('00000000-0000-0000-0000-000000000004'),('00000000-0000-0000-0000-000000000005');
insert into public.drivers(id,plate,approval_status) values
 ('00000000-0000-0000-0000-000000000002','NM TESTE','approved'),
 ('00000000-0000-0000-0000-000000000003','NM RESERVA','approved');
insert into public.zones(id,province,name,delivery_fee,availability,active)
 values ('chat-zone','Namibe','Teste',1800,'available',true);
insert into public.products(id,name,size,price,active)
 values ('chat-gas','Teste',6,2000,true);
insert into public.orders(id,customer_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,status)
 values ('00000000-0000-0000-0000-000000000080',
 '00000000-0000-0000-0000-000000000001','chat-gas',1,'chat-zone','{}',2000,1800,3800,'searching');

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080';
begin
  begin
    perform public.order_conversation_access(o);
    raise exception 'before acceptance, access must be denied';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.send_order_message(o,'Não enviar antes da aceitação');
    raise exception 'before acceptance, sending must be denied';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

update public.orders set driver_id='00000000-0000-0000-0000-000000000002',
  accepted_at=now(),status='accepted' where id='00000000-0000-0000-0000-000000000080';

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080'; report jsonb;
begin
  report := public.order_conversation_access(o);
  if report->>'phone' is distinct from '+244922000002'
    or report->>'avatar_path' is distinct from 'driver/photo.jpg'
    or report->>'plate' is distinct from 'NM TESTE'
    or report->>'can_send' is distinct from 'true' or report->>'can_call' is distinct from 'true'
  then raise exception 'accepted customer contact fields wrong: %',report; end if;
  if not public.profile_avatar_visible('00000000-0000-0000-0000-000000000002') then
    raise exception 'active assigned profile photo not available';
  end if;
  perform public.send_order_message(o,E' \t  À entrada, por favor. \n');
  begin
    perform public.send_order_message(o,E' \r\n\t ');
    raise exception 'whitespace-only content accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.send_order_message(o,repeat('á',1001));
    raise exception 'oversized content accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    insert into public.order_conversation_messages(order_id,sender_id,recipient_id,body)
       values(o,'00000000-0000-0000-0000-000000000002',auth.uid(),'forjado');
    raise exception 'direct sender impersonation permitted';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.admin_list_order_messages(o,'not an admin');
    raise exception 'non-admin accessed review RPC';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080'; marker bigint;
begin
  if public.order_conversation_access(o)->>'phone' is distinct from '+244923000001'
     or public.order_conversation_access(o)->>'plate' is not null then
    raise exception 'driver received wrong customer phone or arbitrary plate';
  end if;
  marker := public.send_order_message(o,'A caminho.');
  if not exists(select 1 from public.list_order_messages(o,null,1) m where m.id=marker and m.sender_id=auth.uid()) then
    raise exception 'latest driver message or authorship missing';
  end if;
  if not exists(select 1 from public.list_order_messages(o,marker,1) m
    where m.sender_id='00000000-0000-0000-0000-000000000001' and m.body='À entrada, por favor.') then
    raise exception 'customer message text, authorship or cursor wrong';
  end if;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080';
begin
  begin
    perform public.order_conversation_access(o);
    raise exception 'outsider can retrieve phone';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.list_order_messages(o);
    raise exception 'outsider can read messages';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.send_order_message(o,'Intrusão');
    raise exception 'outsider can send';
  exception when insufficient_privilege then null;
  end;
  if public.profile_avatar_visible('00000000-0000-0000-0000-000000000002') then
    raise exception 'outsider can see an assigned avatar';
  end if;
end $$;
reset role;

-- Direct privileged fixture reassignment must not reveal another driver's chat.
update public.orders set driver_id='00000000-0000-0000-0000-000000000003'
  where id='00000000-0000-0000-0000-000000000080';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',true);
do $$ begin
  if exists(select 1 from public.list_order_messages('00000000-0000-0000-0000-000000000080')) then
    raise exception 'replacement driver can read the previous conversation';
  end if;
end $$;
reset role;
update public.orders set driver_id='00000000-0000-0000-0000-000000000002'
  where id='00000000-0000-0000-0000-000000000080';

-- Blocking a counterpart disables interaction without deleting the evidence.
update public.profiles set is_blocked=true where id='00000000-0000-0000-0000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080'; report jsonb;
begin
  report := public.order_conversation_access(o);
  if report->>'can_send' is distinct from 'false' or report->>'can_call' is distinct from 'false'
    or report->>'phone' is not null or report->>'avatar_path' is not null then
    raise exception 'blocked peer still available: %',report;
  end if;
  begin
    perform public.send_order_message(o,'Não repetir problema');
    raise exception 'send to blocked peer accepted';
  exception when insufficient_privilege then null;
  end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
do $$ begin
  begin
    perform public.list_order_messages('00000000-0000-0000-0000-000000000080');
    raise exception 'blocked actor can read messages';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

update public.profiles set is_blocked=false where id='00000000-0000-0000-0000-000000000002';
update public.orders set status='delivered',delivered_at=now()
  where id='00000000-0000-0000-0000-000000000080';

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080'; report jsonb;
begin
  report := public.order_conversation_access(o);
  if report->>'can_send' is distinct from 'false' or report->>'can_call' is distinct from 'false'
    or report->>'phone' is not null or report->>'avatar_path' is not null
    or (select phone from public.order_counterparty(o)) is not null
    or public.profile_avatar_visible('00000000-0000-0000-0000-000000000002')
    or (select count(*) from public.list_order_messages(o))<>2 then
    raise exception 'closed contact gate or history mismatch';
  end if;
  begin
    perform public.send_order_message(o,'Fora de horas');
    raise exception 'send accepted for closed order';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',true);
do $$
declare o uuid := '00000000-0000-0000-0000-000000000080'; review_roles text[];
begin
  begin
    perform public.admin_list_order_messages(o,' ');
    raise exception 'audit must require a reason';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.list_order_messages(o);
    raise exception 'moderator bypassed audit';
  exception when insufficient_privilege then null;
  end;
  select array_agg(sender_role order by id desc) into review_roles
    from public.admin_list_order_messages(o,'   Rever um incidente.   ');
  if review_roles is distinct from array['driver','customer'] then
    raise exception 'audited review missing participants: %',review_roles;
  end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',true);
do $$ begin
  begin
    perform public.admin_list_order_messages('00000000-0000-0000-0000-000000000080','Incident');
    raise exception 'blocked moderator can review';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

do $$ begin
  if (select count(*) from public.admin_audit_logs where action='review_order_conversation')<>1
    or not exists(select 1 from public.admin_audit_logs where
      action='review_order_conversation' and reason='Rever um incidente.'
      and target_ref='orders:00000000-0000-0000-0000-000000000080'
      and admin_id='00000000-0000-0000-0000-000000000004') then
    raise exception 'review audit does not match authorized read';
  end if;
end $$;
rollback;
