// Isolated synthetic fixture; never points to a remote project.
// NODE_PATH=/tmp/maisgas-support-node/node_modules node supabase/tests/run_safe_order_reassignment_test.cjs
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const id = n => '11000000-0000-0000-0000-' + n.toString().padStart(12,'0');
const [customer, former, replacement, otherZone, admin, blockedAdmin] = [1,2,3,4,5,6].map(id);
const [order, buying, enRoute] = [20,21,22].map(id);
const avatar = who => who + '/00112233445566778899aabbccddeeff.png';
const read = filename => fs.readFileSync(path.resolve(__dirname, filename), 'utf8');
function migration(name) {
  const directory=path.resolve(__dirname, '../migrations');
  const filenames=fs.readdirSync(directory).filter(n=>n.endsWith('_'+name+'.sql'));
  assert.equal(filenames.length,1,name);
  return fs.readFileSync(path.join(directory,filenames[0]),'utf8');
}

async function run() {
  const db=new PGlite();
  const sql=s=>db.exec(s);
  const rows=async(s,params=[]) => (await db.query(s,params)).rows;
  const first=async(s,params=[]) => (await rows(s,params))[0];
  const login=user=>sql("reset role;set request.jwt.claim.sub='"+user+"';set role authenticated;");
  const accept=async who=>(await first('select public.accept_order($1) as ok',[who])).ok;
  const gps=async who=>(await first('select public.publish_driver_location($1,-15.198,12.16) as ok',[who])).ok;
  const requeue=(orderId,driver,reason='  Não apareceu.  ',confirm=true)=>
    first('select public.admin_support_requeue_order($1,$2,$3,$4) as data',[orderId,driver,reason,confirm]);
  const offers=()=>rows("select order_id from public.list_driver_offers('NAM')");
  const legacyOffers=()=>rows('select id from public.list_open_offers()');
  try {
    await sql(read('admin_operations_bootstrap.sql'));
    await sql(read('../migrations/20261208230046_admin_operations.sql'));
    await sql(migration('order_conversations'));
    await sql(
      'alter table storage.objects add column owner_id text;' +
      'alter table storage.objects add column metadata jsonb;' +
      'create table storage.buckets(id text primary key,name text,public bool,file_size_limit bigint,allowed_mime_types text[]);' +
      'create table public.order_secrets(order_id uuid primary key references public.orders(id) on delete cascade,code text not null,attempts smallint not null default 0);'+
      'create table public.driver_locations(order_id uuid primary key references public.orders(id) on delete cascade,driver_id uuid not null,latitude double precision not null,longitude double precision not null,updated_at timestamptz not null default now());'+
      'grant select on public.orders to authenticated; alter table public.orders enable row level security;'+
      'create policy seeded_orders_read on public.orders for select to authenticated using (auth.uid() in(customer_id,driver_id) or public.is_app_admin());'+
      'grant select,insert,update,delete on public.driver_locations to authenticated; alter table public.driver_locations enable row level security;'+
      'create policy "Participants read order driver location" on public.driver_locations for select to authenticated using (driver_id=auth.uid());'
    );
    await sql(migration('contact_profiles'));
    await sql(migration('contact_profile_gates'));
    await sql(migration('safe_order_reassignment'));
    await sql("insert into public.zones(id,province,name,delivery_fee,availability,active) values ('NAM','Namibe','Namibe',200,'available',true),('OTHER','Namibe','Outra Zona',200,'available',true);"+
      "insert into public.products(id,name,size,price,active) values ('GAS','Botija',6,1000,true);");
    for (const [i, who] of [customer,former,replacement,otherZone,admin,blockedAdmin].entries()) {
      await rows('insert into auth.users(id,email) values($1,$2)',[who,'subject'+i+'@example.test']);
      await rows('insert into public.profiles(id,name,phone,role,avatar_path,is_blocked) values($1,$2,$3,$4,$5,$6)',
        [who,'Perfil '+i,'+24492345678'+i,[former,replacement,otherZone].includes(who)?'driver':'customer',avatar(who),who===blockedAdmin]);
      await rows("insert into storage.objects(bucket_id,name,owner_id,metadata) values('profile-avatars',$1,$2,jsonb_build_object('mimetype','image/png','size',1234))",[avatar(who),who]);
    }
    for (const who of [former,replacement,otherZone])
      await rows("insert into public.drivers(id,plate,approval_status,online,operating_zone_id) values ($1,'FIXTURE','approved',true,$2)",[who,who===otherZone?'OTHER':'NAM']);
    await rows('insert into public.app_admins(user_id) values($1),($2)',[admin,blockedAdmin]);
    for (const [orderId,status] of [[order,'accepted'],[buying,'buying'],[enRoute,'on_the_way']]) {
      await rows("insert into public.orders(id,customer_id,driver_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,status,accepted_at) values($1,$2,$3,'GAS',1,'NAM','{}',1000,200,1200,$4,now())",[orderId,customer,former,status]);
      await rows("insert into public.order_secrets(order_id,code,attempts) values ($1,'1234',0)",[orderId]);
    }

    await login(former);
    assert.equal(await gps(order),true);
    await rows("select public.send_order_message($1,'Histórico reservado ao par anterior')",[order]);
    await assert.rejects(requeue(order,former), /admin access required/);
    await login(blockedAdmin);
    await assert.rejects(requeue(order,former), /admin access required/);
    await login(admin);
    await assert.rejects(requeue(order,former,'',true), /confirm_no_pickup_and_reason_required/);
    await assert.rejects(requeue(order,former,'Não apareceu.',false), /confirm_no_pickup_and_reason_required/);
    await assert.rejects(requeue(order,replacement), /assignment_changed/);
    await assert.rejects(requeue(buying,former), /order_not_safe_to_requeue/);
    await assert.rejects(requeue(enRoute,former), /order_not_safe_to_requeue/);

    assert.deepEqual((await requeue(order,former)).data,{order_id:order,status:'searching',previous_driver_id:former,eligible_driver_count:1});
    await assert.rejects(requeue(order,former), /assignment_changed/);
    await sql('reset role');
    const released=await first('select driver_id,status,accepted_at,total from public.orders where id=$1',[order]);
    assert.deepEqual(released,{driver_id:null,status:'searching',accepted_at:null,total:1200});
    const pin=await first('select code,attempts from public.order_secrets where order_id=$1',[order]);
    assert.match(pin.code,/^\d{4}$/);
    assert.notEqual(pin.code,'1234');
    assert.equal(pin.attempts,0);
    assert.deepEqual(await rows('select * from public.driver_locations where order_id=$1',[order]),[]);
    assert.deepEqual(await rows("select admin_id,target_user_id,reason,target_ref from public.admin_audit_logs where action='requeue_order'"),[
      {admin_id:admin,target_user_id:former,reason:'Não apareceu.',target_ref:'orders:'+order},
    ]);
    assert.equal((await first("select count(*)::int n from public.admin_order_events where order_id=$1 and event='requeued'",[order])).n,1);

    await login(former);
    assert.deepEqual(await offers(),[]);
    assert.deepEqual(await legacyOffers(),[]);
    assert.equal(await accept(order),false);
    assert.equal(await gps(order),false);
    assert.deepEqual(await rows('select id from public.orders where id=$1',[order]),[]);
    assert.deepEqual(await rows('select * from public.driver_locations where order_id=$1',[order]),[]);
    await assert.rejects(rows('insert into public.driver_locations(order_id,driver_id,latitude,longitude) values ($1,$2,-15,12)',[order,former]),/permission denied/);
    await assert.rejects(rows('select public.order_conversation_access($1)',[order]),/access denied/);
    await assert.rejects(rows('select * from public.list_order_messages($1)',[order]),/access denied/);
    await assert.rejects(rows("select public.complete_delivery($1,'1234',true,true,$2)",[order,former+'/proof.jpg']),/not_allowed/);

    await login(otherZone);
    assert.deepEqual(await legacyOffers(),[],'legacy offers must not show another operating zone');
    assert.equal(await accept(order),false);
    await login(replacement);
    assert.deepEqual(await offers(),[{order_id:order}]);
    assert.deepEqual(await legacyOffers(),[{id:order}]);
    assert.equal(await accept(order),true);
    assert.equal(await accept(order),false);
    assert.equal(await gps(order),true);
    assert.deepEqual(await rows('select * from public.list_order_messages($1)',[order]),[]);
    await login(former);
    assert.equal(await gps(order),false,'a stale driver cannot update the new marker');
    assert.deepEqual(await rows('select * from public.driver_locations where order_id=$1',[order]),[]);
    await assert.rejects(rows("select public.complete_delivery($1,'1234',true,true,$2)",[order,former+'/proof.jpg']),/not_allowed/);
    await login(admin);
    assert.equal((await rows("select * from public.admin_list_order_messages($1,'Rever incidente')",[order]))[0].sender_id,former);

    // Exercise active completion without assuming another migration's legacy
    // progress RPC: neither the previous PIN nor NULL can finish the delivery.
    await sql('reset role');
    await rows("update public.orders set status='on_the_way' where id=$1",[order]);
    await login(replacement);
    const complete=code=>first('select public.complete_delivery($1,$2,true,true,$3) as result',[order,code,replacement+'/proof.jpg']);
    assert.equal((await complete('1234')).result,'wrong_code');
    assert.equal((await complete(null)).result,'wrong_code');
    assert.equal((await complete(pin.code)).result,'ok');
    await sql('reset role');
    assert.equal((await first('select status from public.orders where id=$1',[order])).status,'delivered');
    console.log('PASS: audited requeue, accepted-only/CAS, rotated PIN, offer exclusions, GPS quarantine and chat isolation');
  } finally {
    await db.close();
  }
}

run().catch(err=>{
  console.error(err.message,err.code||'',err.where||'');
  process.exitCode=1;
});
