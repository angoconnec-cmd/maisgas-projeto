// Run against an isolated PostgreSQL engine; npm install @electric-sql/pglite.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

(async () => {
  const db = new PGlite();
  const actor = async (id, role = 'authenticated') => {
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub',$1,false)", [id]);
    await db.exec('set role ' + role);
  };
  const value = async (sql) => (await db.query(sql)).rows[0].value;
  const fixes = () => value('select count(*)::int as value from public.driver_locations');
  const online = (zone = 'central') => value("select public.has_online_drivers_in_zone('" + zone + "') as value");
  const status = async (state) => {
    await db.exec('reset role');
    await db.query('update public.orders set status=$1', [state]);
  };
  try {
    await db.exec(`
      create role anon;
      create role authenticated;
      create schema auth;
      grant usage on schema auth to public;
      create function auth.uid() returns text language sql stable as $$
        select nullif(current_setting('request.jwt.claim.sub', true), '')
      $$;
      create function public.is_current_profile_active() returns boolean language sql stable as $$
        select auth.uid() in ('buyer', 'driver', 'other', 'admin')
      $$;
      create function public.is_app_admin() returns boolean language sql stable as $$
        select auth.uid() = 'admin'
      $$;
      create table public.zones(id text, province text, active boolean, availability text);
      create table public.profiles(id text, is_blocked boolean, deleted_at timestamptz);
      create table public.drivers(id text, operating_zone_id text, approval_status text, online boolean, last_seen_at timestamptz);
      create table public.orders(id text, driver_id text, customer_id text, status text);
      create table public.driver_locations(order_id text, driver_id text, latitude float, longitude float);
      alter table public.driver_locations enable row level security;
      grant select on public.orders, public.driver_locations to authenticated;
      create policy "Active accounts only" on public.driver_locations as restrictive
        for select to authenticated using (public.is_current_profile_active());
      create policy "Current participants read order driver location" on public.driver_locations
        for select to authenticated using (true);
      insert into public.zones values ('central','Namibe',true,'available'), ('paused','Namibe',false,'available');
      insert into public.profiles values ('driver',false,null);
      insert into public.drivers values ('driver','central','approved',true,now());
      insert into public.orders values ('order','driver','buyer','accepted');
      insert into public.driver_locations values ('order','driver',-15,12);
    `);
    await db.exec(fs.readFileSync(path.join(__dirname, '../migrations/20261210120518_private_driver_gps_and_zone_presence.sql'), 'utf8'));
    await actor('', 'anon');
    await assert.rejects(online(), {code:'42501'});
    await actor('buyer');
    assert.equal(await online(), true);
    assert.equal(await online('paused'), false);
    assert.equal(await online('unknown'), false);
    assert.equal(await fixes(), 0, 'buyer cannot see fix after acceptance');
    await actor('driver');
    assert.equal(await fixes(), 1, 'assigned driver retains access');
    await status('buying');
    await actor('buyer');
    assert.equal(await fixes(), 0, 'buyer cannot see fix during preparation');
    await status('on_the_way');
    await actor('buyer');
    assert.equal(await fixes(), 1, 'assigned buyer can see fix in transit');
    await actor('other');
    assert.equal(await fixes(), 0, 'other buyers cannot see the fix');
    await actor('blocked');
    assert.equal(await online(), false);
    assert.equal(await fixes(), 0);
    await status('delivered');
    await actor('buyer');
    assert.equal(await fixes(), 0, 'buyer loses access at completion');
    await actor('admin');
    assert.equal(await fixes(), 1, 'existing admin support access is preserved');
    await db.exec("reset role; update public.drivers set last_seen_at=now()-interval '5 minutes'");
    await actor('buyer');
    assert.equal(await online(), false, 'stale online flag is not counted');
    await db.exec("reset role; update public.drivers set last_seen_at=now(); update public.profiles set is_blocked=true");
    await actor('buyer');
    assert.equal(await online(), false, 'blocked driver is not counted');
    console.log('Passed customer GPS, role isolation, and boolean zone presence.');
  } finally { await db.close(); }
})().catch(e => { console.error(e); process.exitCode = 1; });
