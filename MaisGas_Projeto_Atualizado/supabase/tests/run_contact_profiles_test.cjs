// From the Flutter project root:
// npm install --prefix /tmp/maisgas-profile-sql --no-save @electric-sql/pglite@0.6.3
// NODE_PATH=/tmp/maisgas-profile-sql/node_modules node supabase/tests/run_contact_profiles_test.cjs
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const client = '956928c0-a512-4aa1-b000-000000000001';
const driver = '956928c0-a512-4aa1-b000-000000000002';
const outsider = '956928c0-a512-4aa1-b000-000000000003';
const old = '956928c0-a512-4aa1-b000-000000000010';
const order = '956928c0-a512-4aa1-b000-000000000011';
const avatar = id => id + '/00000000000000000000000000000001.png';
const revised = id => id + '/00000000000000000000000000000002.png';
const read = filename => fs.readFileSync(path.resolve(__dirname, filename), 'utf8');

function readMigration(name) {
  const directory = path.resolve(__dirname, '../migrations');
  const candidates = fs.readdirSync(directory).filter(file => file.endsWith('_' + name + '.sql'));
  assert.equal(candidates.length, 1, 'Expected one migration named ' + name);
  return fs.readFileSync(path.join(directory, candidates[0]), 'utf8');
}

async function run() {
  const db = new PGlite();
  const sql = statement => db.exec(statement);
  const query = (statement, params = []) => db.query(statement, params);
  const login = id => sql(`reset role; set request.jwt.claim.sub = '${id}'; set role authenticated;`);
  const bits = async (statement, params = []) => (await query(statement, params)).rows;
  const photoRows = async () => (await bits('select name from storage.objects order by name')).map(m => m.name);
  const upload = (name, owner) => query("insert into storage.objects (bucket_id,name,owner_id,metadata) values ('profile-avatars',$1,$2,jsonb_build_object('mimetype','image/png','size',1234))", [name, owner]);
  const save = (name, phone, image) => query('select public.save_contact_profile($1,$2,$3) as saved', [name, phone, image]);
  const orderRow = newId => `insert into public.orders(id,customer_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total) values ('${newId}','${client}','G',1,'Z','{}',1000,200,1200)`;
  try {
    await sql(read('admin_operations_bootstrap.sql'));
    await sql(read('../migrations/20261208230046_admin_operations.sql'));
    await sql(readMigration('order_conversations'));
    await sql(`
      alter table storage.objects add column owner_id text;
      alter table storage.objects add column metadata jsonb;
      create table storage.buckets(id text primary key,name text,public bool,file_size_limit bigint,allowed_mime_types text[]);
      grant usage on schema storage to anon, authenticated;
      grant select, insert, update, delete on storage.objects to anon, authenticated;
      alter table storage.objects enable row level security;
      create policy simulated_broad_storage_policy on storage.objects for all to anon,authenticated
        using (true) with check (true);
      create policy profile_owner_read on public.profiles for select to authenticated using(id=auth.uid());
      insert into auth.users(id) values ('${client}'),('${driver}'),('${outsider}');
      insert into public.profiles(id,name,role) values
        ('${client}','Legacy Client','customer'),('${driver}','Legacy Driver','driver'),('${outsider}','Unrelated User','customer');
      insert into public.drivers(id,approval_status,online) values ('${driver}','approved',false);
      insert into public.products(id,name,size,price,active) values ('G','Gás',6,1000,true);
      insert into public.zones(id,province,name,delivery_fee,availability,active) values ('Z','Namibe','Teste',200,'available',true);
      ${orderRow(old)};
      update public.orders set driver_id='${driver}',status='accepted',accepted_at=clock_timestamp() where id='${old}';
    `);
    await sql(readMigration('contact_profiles'));
    assert.deepEqual((await bits("select public, file_size_limit::int as size from storage.buckets where id='profile-avatars'"))[0], {public:false,size:5242880});
    await sql(readMigration('contact_profile_gates'));

    await assert.rejects(sql(orderRow(order)), /profile_incomplete/);
    await assert.rejects(sql(`update public.drivers set online=true where id='${driver}'`), /profile_incomplete/);
    // A previously assigned legacy delivery can still finish without a photo.
    await sql(`update public.orders set status='on_the_way' where id='${old}'`);
    await sql(`update public.orders set status='delivered' where id='${old}'`);

    await login(client);
    assert.equal((await bits('select current_profile_is_complete() as ok'))[0].ok, false);
    await assert.rejects(upload(avatar(driver),client), /row-level security/);
    await assert.rejects(upload(avatar(client),driver), /row-level security/);
    await upload(avatar(client),client);
    await assert.rejects(save('Cliente Teste','not a phone',avatar(client)), /invalid_profile_phone/);
    await assert.rejects(save('Cliente Teste','923456789',revised(client)), /invalid_profile_photo/);
    assert.equal((await save('Cliente Teste','923 456 789',avatar(client))).rows[0].saved,true);
    assert.equal((await bits('select current_profile_is_complete() as ok'))[0].ok, true);
    assert.equal((await bits('select phone from public.profiles where id=$1', [client]))[0].phone, '+244923456789');
    await assert.rejects(query('update public.profiles set phone=null where id=$1', [client]), /permission denied/);
    await query("delete from storage.objects where name=$1",[avatar(client)]);
    assert.deepEqual(await photoRows(),[avatar(client)],'owners cannot remove a used photo');
    await upload(revised(client),client);

    await login(driver);
    await upload(avatar(driver),driver);
    await assert.rejects(save('Motorista Teste','933456789',avatar(client)), /invalid_profile_photo/);
    await save('Motorista Teste', '+244 933456789',avatar(driver));
    assert.deepEqual(await photoRows(),[avatar(driver)],'closed order does not share avatar');
    await sql('reset role');
    await sql(orderRow(order));
    await sql(`update public.drivers set online=true where id='${driver}'`);
    await sql(`update public.orders set driver_id='${driver}', status='accepted', accepted_at=clock_timestamp() where id='${order}'`);

    await login(driver);
    assert.deepEqual(await photoRows(),[avatar(client),avatar(driver)],'only current profile photo is shared');
    await login(outsider);
    assert.deepEqual(await photoRows(),[]);
    await sql('reset role;set role anon');
    assert.deepEqual(await photoRows(),[]);
    await login(client);
    await save('Cliente Teste','923456789',revised(client));
    await query('delete from storage.objects where name=$1',[avatar(client)]);
    assert.deepEqual(await photoRows(),[revised(client),avatar(driver)]);
    await login(driver);
    assert.deepEqual(await photoRows(),[revised(client),avatar(driver)]);
    await sql(`reset role; update public.profiles set is_blocked=true where id='${driver}'`);
    await login(driver);
    assert.deepEqual(await photoRows(),[],'blocked users cannot retrieve private photos');
    console.log('PASS: required profiles, Angola phone normalization, legacy orders, protected photos and participant isolation.');
  } finally {
    await db.close();
  }
}

run().catch(error => {
  console.error(error.message, error.code, error.where || '');
  process.exitCode = 1;
});
