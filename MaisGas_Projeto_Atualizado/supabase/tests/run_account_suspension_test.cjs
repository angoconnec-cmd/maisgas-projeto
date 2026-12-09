// Run from the Flutter project with @electric-sql/pglite available on NODE_PATH.
const { PGlite } = require('@electric-sql/pglite');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const sql = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const admin = '00000000-0000-4000-8000-000000000001';
const customer = '00000000-0000-4000-8000-000000000002';
const legacy = '00000000-0000-4000-8000-000000000003';
const active = '00000000-0000-4000-8000-000000000004';

async function run() {
  const db = new PGlite();
  const as = async who => {
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub',$1,false)", [who || '']);
    await db.exec(who ? 'set role authenticated' : 'set role anon');
  };
  const status = async () => (await db.query('select public.my_account_access() as data')).rows[0].data;
  const denied = call => assert.rejects(db.query(call), {code:'42501'});
  try {
    await db.exec(sql('admin_operations_bootstrap.sql'));
    await db.exec(sql('../migrations/20261208230046_admin_operations.sql'));
    await db.exec(sql('../migrations/20261209072612_support_tickets.sql'));
    // Synthetic legacy implementations with real signatures. A sentinel
    // verifies that execution reaches the old body only for active accounts.
    await db.exec(`
create function public.accept_order(p_order_id uuid) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.advance_delivery(p_order_id uuid, p_next_status order_status) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.cancel_order(p_order_id uuid) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.confirm_order(p_order_id uuid) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.create_order(p_product_id text, p_quantity integer, p_zone_id text, p_address jsonb, p_payment_method payment_method DEFAULT 'cash'::payment_method) returns TABLE(order_id uuid, confirmation_code text, gas_price integer, delivery_fee integer, total integer) language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.create_order(p_product_id text, p_quantity integer, p_address_id uuid, p_payment payment_method) returns uuid language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.mark_order_out_of_stock(p_order_id uuid) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.rate_order(p_order_id uuid, p_rating integer, p_comment text DEFAULT NULL::text) returns void language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.refresh_zone_activity() returns void language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.register_driver(p_name text, p_plate text, p_vehicle text, p_identity text, p_bi_path text, p_licence_path text, p_vehicle_path text, p_training boolean) returns void language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.request_driver_registration(p_plate text, p_vehicle text, p_identity_number text, p_phone text, p_doc_bi_path text, p_doc_licence_path text, p_doc_vehicle_path text) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.set_order_status(p_order_id uuid, p_status order_status) returns void language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
create function public.submit_order_rating(p_order_id uuid, p_rating integer, p_comment text DEFAULT ''::text) returns boolean language plpgsql security definer as $$ begin raise exception 'fixture reached' using errcode='P0002'; end $$;
      create policy profile_own_test_read on public.profiles for select to authenticated using (id=auth.uid());
      create policy profile_own_test_write on public.profiles for update to authenticated using (id=auth.uid());
      alter table public.products enable row level security;
      create policy product_public_test on public.products for select using (true);
      grant select on public.products to anon,authenticated;
      insert into public.products(id,name,size,price,active) values('test','Fixture',6,1800,true);
      insert into auth.users(id) values('${admin}'),('${customer}'),('${legacy}'),('${active}');
      insert into public.profiles(id,name) values('${admin}','Admin'),('${customer}','Customer'),('${legacy}','Legacy'),('${active}','Active');
      insert into public.app_admins(user_id) values('${admin}');
      update public.profiles set is_blocked=true where id='${legacy}';
      insert into public.admin_audit_logs(admin_id,target_user_id,action,reason)
        values('${admin}','${legacy}','block_user','Nota antiga confidencial');
    `);
    await db.exec(sql('../migrations/20261209122310_account_suspension.sql'));
    await as(null);
    await denied('select public.my_account_access()');
    assert.equal((await db.query('select id from public.products')).rows.length,1);
    await as(active);
    await denied(`select public.admin_suspend_account('${customer}','privado','terms','Público')`);
    await denied("select public.submit_suspension_appeal('teste')");
    assert.deepEqual(await status(), {state:'active'});
    await assert.rejects(db.query(`select public.cancel_order('${active}')`), {code:'P0002'});
    await as(admin);
    await db.query(`select public.admin_suspend_account('${customer}','Nota confidencial','terms','  Motivo notificado  ')`);
    await as(customer);
    assert.deepEqual(await status(),{state:'suspended',category:'terms',reason:'Motivo notificado',appeal:null});
    assert.equal((await db.query('select id from public.products')).rows.length,0);
    assert.equal((await db.query("update public.profiles set name='bypass' returning id")).rows.length,0);
    const id = customer;
    for (const call of [
      `cancel_order('${id}')`, `confirm_order('${id}')`, `accept_order('${id}')`, `mark_order_out_of_stock('${id}')`,
      `advance_delivery('${id}','buying')`, `set_order_status('${id}','buying')`,
      `submit_order_rating('${id}',5,'x')`, `rate_order('${id}',5)`,
      `create_order('item',1,'${id}'::uuid,'cash')`, `create_order('item',1,'zone','{}','cash')`,
      `register_driver('x','x','x','x','x','x','x',true)`, `request_driver_registration('x','x','x','x','x','x','x')`,
      'refresh_zone_activity()', 'support_list_tickets()',
    ]) await denied('select public.'+call);
    await denied(`select maisgas_suspension_private.cancel_order('${id}')`);
    const first = (await db.query("select public.submit_suspension_appeal('Peço revisão') as id")).rows[0].id;
    assert.equal((await db.query("select public.submit_suspension_appeal('Duplicado') as id")).rows[0].id,first);
    assert.equal((await status()).appeal.messages.length,1);
    await as(legacy);
    assert.deepEqual(await status(),{state:'suspended',category:null,reason:null,appeal:null});
    await as(admin);
    await db.query("select public.admin_support_reply($1,'Resposta para o cliente')",[first]);
    await db.query("select public.admin_suspend_account($1,'Nota actualizada','other','Outro motivo')",[customer]);
    await as(customer);
    assert.equal((await status()).appeal.messages[1].body,'Resposta para o cliente');
    assert.equal((await status()).reason,'Outro motivo');
    await as(admin);
    await db.query("select public.admin_manage_user($1,'unblock','Revisto')",[customer]);
    await as(customer);
    assert.deepEqual(await status(), {state:'active'});
    await denied("select public.submit_suspension_appeal('fora da suspensão')");
    await as(admin);
    await db.query("select public.admin_suspend_account($1,'Nova ocorrência','security','Novo motivo')",[customer]);
    await as(customer);
    assert.equal((await status()).appeal,null);
    console.log('PASS: suspended requests denied, fresh and legacy notices isolated, single appeal, admin reply, access restored and new incident reset.');
  } finally {
    await db.close();
  }
}
run().catch(e => { console.error(e.message,e.code,e.where || ''); process.exitCode=1; });
