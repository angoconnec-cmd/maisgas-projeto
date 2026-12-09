// Isolated synthetic database: no real accounts, documents or email.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const id = n => '12000000-0000-0000-0000-' + n.toString().padStart(12, '0');
const [pilot, missing, email, google, unverified] = [1, 2, 3, 4, 5].map(id);

async function run() {
  const db = new PGlite();
  const sql = command => db.exec(command);
  const rows = async (q, args=[]) => (await db.query(q,args)).rows;
  const create = (uid, provider, version, confirmed=true) => rows(
    "insert into auth.users(id,raw_app_meta_data,raw_user_meta_data,email_confirmed_at) values($1,jsonb_build_object('provider',$2::text),jsonb_build_object('accepted_terms_version',$3::text),case when $4::bool then now() end)",
    [uid, provider, version, confirmed],
  );
  const auth = uid => sql("reset role; set request.jwt.claim.sub='" + uid + "'; set role authenticated");
  const allowed = async (version='a') => (await rows('select public.maisgas_terms_satisfied($1) as ok',[version]))[0].ok;
  try {
    await sql(`create role anon; create role authenticated; create schema auth;
      create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
      create table auth.users(id uuid primary key, raw_app_meta_data jsonb, raw_user_meta_data jsonb,
        email_confirmed_at timestamptz, created_at timestamptz not null default clock_timestamp());
      create table public.orders(id uuid primary key, customer_id uuid not null, driver_id uuid);
      create table public.drivers(id uuid primary key, online boolean not null default false, approval_status text);
      grant select,insert,update on public.orders,public.drivers to authenticated;`);
    await sql(fs.readFileSync(path.join(__dirname,'../migrations/20261209100300_versioned_registration_terms.sql'),'utf8'));
    await create(pilot,'email',null);
    await sql("insert into legal_releases(version,terms,privacy,active) values ('a','t','p',true)");
    await assert.rejects(create(missing,'email',null), /terms_acceptance_required/);
    await create(email,'email','a');
    await create(google,'google','a'); // user_metadata from OAuth is not acceptance
    await create(unverified,'google',null,false);
    await auth(pilot);
    assert.equal(await allowed(),true);
    await auth(email);
    assert.equal(await allowed(),true);
    await assert.rejects(rows("insert into public.legal_acceptances(user_id,version) values($1,'a')",[email]), /permission denied/);
    await auth(unverified);
    await assert.rejects(rows("select public.maisgas_accept_terms('a')"), /verified_account_required/);
    await auth(google);
    assert.equal(await allowed(),false);
    await assert.rejects(rows('insert into public.orders values($1,$1,null)',[google]), /terms_acceptance_required/);
    await assert.rejects(rows("insert into public.drivers(id,approval_status) values($1,'pending')",[google]), /terms_acceptance_required/);
    await assert.rejects(rows("select public.maisgas_accept_terms('unpublished')"), /terms_version_changed/);
    await rows("select public.maisgas_accept_terms('a')");
    await rows("select public.maisgas_accept_terms('a')");
    assert.equal(await allowed(),true);
    await rows('insert into public.orders values($1,$1,null)',[google]);
    await rows("insert into public.drivers(id,approval_status) values($1,'pending')",[google]);
    await sql('reset role');
    assert.equal((await rows('select count(*)::int n from public.legal_acceptances'))[0].n,2);
    await assert.rejects(sql("update legal_releases set terms='changed' where version='a'"), /create_a_new_legal_version/);
    await sql("update legal_releases set active=false where version='a'; insert into legal_releases(version,terms,privacy,active) values('b','t2','p2',true);");
    await auth(google);
    assert.equal(await allowed(),false);
    assert.equal(await allowed('b'),false);
    await auth(pilot);
    assert.equal(await allowed('b'),true);
    console.log('Terms checks passed: pilot compatibility, email acceptance, OAuth permission, validation, version changes.');
  } finally {
    await db.close();
  }
}
run().catch(error=>{ console.error(error); process.exitCode=1; });
