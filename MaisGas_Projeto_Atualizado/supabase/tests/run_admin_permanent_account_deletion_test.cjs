// Run with @electric-sql/pglite on NODE_PATH. Uses only fictitious accounts.
const {PGlite} = require('@electric-sql/pglite');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const sql = file => fs.readFileSync(path.join(__dirname,file),'utf8');
const ids = Array.from({length:7},(_,i)=>`0f000000-0000-4000-8000-00000000000${i+1}`);
const [admin, peerAdmin, active, ordered, support, files, candidate] = ids;
const code = id => 'ELIMINAR '+id.slice(-8).toUpperCase();
(async()=>{
  const db = new PGlite();
  const count = async (table, col, id) => (await db.query(`select count(*)::int n from ${table} where ${col}=$1`,[id])).rows[0].n;
  const impersonate = async user => {
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub',$1,false)",[user||'']);
    await db.exec(user?'set role authenticated':'set role anon');
  };
  const status = async id => (await db.query('select public.admin_account_deletion_status($1) s',[id])).rows[0].s;
  const erase = async (id, confirmation=code(id), reason='Teste controlado') =>
    (await db.query('select public.admin_delete_account_permanently($1,$2,$3) s',[id,confirmation,reason])).rows[0].s;
  try {
    await db.exec(sql('admin_operations_bootstrap.sql'));
    await db.exec(sql('../migrations/20261208230046_admin_operations.sql'));
    await db.exec(sql('../migrations/20261209072612_support_tickets.sql'));
    await db.exec(`
      alter table public.profiles drop constraint profiles_id_fkey;
      alter table public.profiles add foreign key(id) references auth.users(id) on delete cascade;
      alter table public.profiles add avatar_path text;
      create table public.addresses (id uuid primary key default gen_random_uuid(),customer_id uuid references public.profiles(id) on delete cascade);
      create table public.order_conversation_messages(sender_id uuid,recipient_id uuid);
      create table public.driver_locations(driver_id uuid);
      create table public.order_requeue_driver_exclusions(driver_id uuid);
      alter table storage.objects add owner uuid, add owner_id text;
      create table storage.s3_multipart_uploads(bucket_id text,key text,owner_id text);
      insert into auth.users(id) values ${ids.map(x=>`('${x}')`).join(',')};
      insert into public.profiles(id) values ${ids.map(x=>`('${x}')`).join(',')};
      insert into public.app_admins(user_id) values('${admin}'),('${peerAdmin}');
      update public.profiles set is_blocked=true where id not in ('${admin}','${peerAdmin}','${active}');
      insert into public.products(id,name,size,price,active) values('fixture','Botija',6,1800,true);
      insert into public.zones(id,province,name,delivery_fee,active) values('fixture','Namibe','Teste',0,true);
      insert into public.orders(customer_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,status)
        values ('${ordered}','fixture',1,'fixture','{}',1800,0,1800,'delivered');
      insert into public.support_tickets(requester_id,category,status)
        values ('${support}','other','open'),('${candidate}','other','resolved');
      insert into public.addresses(customer_id) values('${candidate}');
      insert into storage.objects(bucket_id,name) values('driver-docs','prefix/${files}/document.jpg');
    `);
    await db.exec(sql('../migrations/20261209123233_admin_permanent_account_deletion.sql'));
    await impersonate(null);
    await assert.rejects(status(candidate),{code:'42501'});
    await impersonate(active);
    await assert.rejects(erase(candidate),{code:'42501'});
    await impersonate(admin);
    assert.equal(await status(admin),'protected');
    assert.equal(await erase(peerAdmin),'protected');
    assert.equal(await erase(active),'suspend_first');
    assert.equal(await erase(ordered),'orders');
    assert.equal(await erase(support),'open_support');
    assert.equal(await erase(files),'files');
    await assert.rejects(erase(candidate,'ELIMINAR 11111111'),{code:'22023'});
    await assert.rejects(erase(candidate,code(candidate),'   '),{code:'22023'});
    assert.equal(await status(candidate),'ready');
    await db.exec('reset role');
    await db.query("insert into storage.s3_multipart_uploads values('other','filename',$1)",[candidate]);
    await impersonate(admin);
    assert.equal(await erase(candidate),'files','fresh check must reject a stale eligibility result');
    await db.exec('reset role');
    await db.query('delete from storage.s3_multipart_uploads where owner_id=$1',[candidate]);
    await impersonate(admin);
    assert.equal(await erase(candidate),'deleted');
    await db.exec('reset role');
    for (const [table,col] of [['auth.users','id'],['public.profiles','id'],['public.addresses','customer_id'],['public.support_tickets','requester_id']])
      assert.equal(await count(table,col,candidate),0);
    assert.equal(await count('public.orders','customer_id',ordered),1);
    for (const id of [admin,peerAdmin,active,ordered,support,files]) assert.equal(await count('auth.users','id',id),1);
    const audit = (await db.query('select action,target_ref,reason from public.admin_audit_logs where target_user_id=$1',[candidate])).rows;
    assert.deepEqual(audit,[{action:'delete_user',target_ref:'permanent',reason:'Teste controlado'}]);
    console.log('PASS: exact confirmation, authorised admin only, protects orders, Storage and open support, rechecks dependencies and removes a synthetic Auth account with audit.');
  } finally { await db.close(); }
})().catch(e=>{console.error(e.message,e.code,e.where||'');process.exitCode=1});
