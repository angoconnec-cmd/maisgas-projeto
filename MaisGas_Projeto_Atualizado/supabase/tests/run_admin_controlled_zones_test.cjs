// Run in an isolated PostgreSQL engine with @electric-sql/pglite on NODE_PATH.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const admin = '00000000-0000-4000-8000-000000000031';
const driver = '00000000-0000-4000-8000-000000000032';
const customer = '00000000-0000-4000-8000-000000000033';
const order = '00000000-0000-4000-8000-000000000034';
(async () => {
  const db = new PGlite();
  const as = async (id) => {
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub',$1,false)",[id ?? '']);
    await db.exec(id ? 'set role authenticated' : 'set role anon');
  };
  const rows = async (query,args=[]) => (await db.query(query,args)).rows;
  const result = async (query,args=[]) => (await rows(query,args))[0].value;
  try {
    await db.exec(`
      create role anon;
      create role authenticated;
      create schema auth;
      grant usage on schema auth to public;
      create function auth.uid() returns uuid language sql stable as $$
        select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
      $$;
      create schema maisgas_order_chat_private;
      create function public.is_app_admin() returns boolean language sql stable as $$
        select auth.uid() = '${admin}'::uuid
      $$;
      create function public.is_current_profile_active() returns boolean language sql stable as $$
        select auth.uid() is not null
      $$;
      create function public.maisgas_has_contact_profile(uuid) returns boolean language sql stable as $$
        select $1 = '${driver}'::uuid
      $$;
      create table public.zones (id text primary key, province text not null,
        active boolean not null, availability text not null);
      create table public.drivers (id uuid primary key, approval_status text not null,
        operating_zone_id text references public.zones, online boolean not null, last_seen_at timestamptz);
      create table public.orders (id uuid primary key, zone_id text not null references public.zones, status text not null default 'searching');
      create table public.order_requeue_driver_exclusions(order_id uuid, driver_id uuid);
      insert into public.zones values
        ('central','Namibe',true,'available'),('hidden','Namibe',false,'available'),
        ('outside','Luanda',true,'available'),('unavailable','Namibe',true,'unavailable');
      insert into public.drivers values ('${driver}','approved',null,false,null);
      alter table public.zones enable row level security;
      grant select,update on public.zones to anon,authenticated;
      create policy "Admins manage zones" on public.zones for all to authenticated using(is_app_admin());
      create policy "Active signed-in catalog accounts" on public.zones as restrictive
        for all to authenticated using(is_current_profile_active());
      create policy "Anyone can read active zones" on public.zones for select using(active);
      create policy "Approved drivers read all zones" on public.zones for select to authenticated using(true);
      create policy zones_public_read_active on public.zones for select using(active);
      create policy zones_read on public.zones for select to anon,authenticated using(true);
      create function public.refresh_zone_activity() returns void language plpgsql as $$
        begin update public.zones set active=false; end;
      $$;
      create function public.refresh_zone_activity_trigger() returns trigger language plpgsql as $$
        begin if pg_trigger_depth() = 1 then perform public.refresh_zone_activity(); end if; return null; end;
      $$;
      create trigger refresh_zone_activity_after_driver_change after update on public.drivers
        for each statement execute function public.refresh_zone_activity_trigger();
      create trigger refresh_zone_activity_after_zone_availability_change after update of availability on public.zones
        for each statement execute function public.refresh_zone_activity_trigger();
      create trigger refresh_zone_activity_after_zone_insert after insert on public.zones
        for each statement execute function public.refresh_zone_activity_trigger();
      -- Stand-ins for the existing audited catalog RPC and heartbeat, to exercise role checks and old triggers.
      create function public.admin_save_catalog(text,boolean) returns void language plpgsql
      security definer set search_path='' as $$
        begin if not coalesce(public.is_app_admin(),false) then raise insufficient_privilege; end if;
        update public.zones set active=$2 where id=$1;
        end;
      $$;
      create function public.heartbeat_driver() returns void language sql security definer
      set search_path='' as $$
        update public.drivers set last_seen_at=now() where id=(select auth.uid())
      $$;
    `);
    await db.exec(fs.readFileSync(path.join(__dirname,'../migrations/20261209171542_admin_controlled_zones.sql'),'utf8'));
    const all = async () => (await rows('select id from public.zones order by id')).map(r=>r.id);
    await as(null);
    assert.deepEqual(await all(), ['central']);
    await assert.rejects(result("select public.set_driver_operating_zone('central') as value"), {code:'42501'});
    await as(driver);
    assert.deepEqual(await all(), ['central']);
    await assert.rejects(db.exec("update public.zones set active=true where id='hidden'"), {code:'42501'});
    await assert.rejects(db.exec("select public.admin_save_catalog('hidden',true)"), {code:'42501'});
    await assert.rejects(result("select public.set_driver_operating_zone('hidden') as value"), /zone unavailable/);
    await assert.rejects(result("select public.set_driver_operating_zone('outside') as value"), /zone unavailable/);
    await assert.rejects(result("select public.set_driver_operating_zone('unavailable') as value"), /zone unavailable/);
    assert.equal(await result("select public.set_driver_operating_zone('central') as value"),true);
    await db.exec('select public.heartbeat_driver()');
    assert.deepEqual(await all(), ['central'], 'available to choose even when the only driver stays offline');
    assert.equal(await result('select public.set_driver_online(true) as value'),true);
    await db.exec('reset role');
    const eligible=() => result("select maisgas_order_chat_private.eligible_offer_driver($1,$2,'central',$3) as value",[order,driver,customer]);
    assert.equal(await eligible(),true);
    await db.exec("insert into public.orders(id,zone_id,status) values ('"+order+"','central','accepted')");
    await as(admin);
    assert.deepEqual(await all(), ['central','hidden','outside','unavailable']);
    await db.exec("select public.admin_save_catalog('central',false)");
    await as(driver);
    assert.deepEqual(await all(), []);
    await db.exec('select public.heartbeat_driver()');
    assert.deepEqual(await all(), [], 'a heartbeat cannot turn a closed zone back on');
    assert.equal(await result('select public.set_driver_online(true) as value'),false);
    assert.equal(await result('select public.set_driver_online(false) as value'),true);
    await db.exec('reset role');
    assert.equal(await eligible(),false);
    await assert.rejects(db.exec("insert into public.orders(id,zone_id) values (gen_random_uuid(),'central')"),/zone_unavailable/);
    await assert.rejects(db.exec("insert into public.orders(id,zone_id) values (gen_random_uuid(),'outside')"),/zone_unavailable/);
    await db.exec("update public.orders set status='delivered' where id='"+order+"'");
    assert.equal(await result("select status as value from public.orders where id=$1",[order]),'delivered');
    await as(admin);
    await db.exec("select public.admin_save_catalog('central',true)");
    await as(customer);
    assert.deepEqual(await all(), ['central']);
    console.log('PASS admin-only zones: persistent activation without drivers, RLS, zone selection, heartbeat, offers and orders');
  } finally { await db.close(); }
})().catch(error=>{console.error(error);process.exitCode=1;});
