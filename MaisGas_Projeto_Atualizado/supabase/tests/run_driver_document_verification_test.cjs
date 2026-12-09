// npm install --prefix /tmp/maisgas-pg --no-save @electric-sql/pglite@0.6.3
// NODE_PATH=/tmp/maisgas-pg/node_modules node supabase/tests/run_driver_document_verification_test.cjs
const { PGlite } = require("@electric-sql/pglite");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

async function run() {
  const db = new PGlite();
  const sql = (...parts) => fs.readFileSync(path.join(__dirname, ...parts), "utf8");
  const applicant = "10000000-0000-4000-8000-000000000001";
  const operator = "20000000-0000-4000-8000-000000000001";
  const other = "30000000-0000-4000-8000-000000000001";
  const operatorSession = "20000000-0000-4000-8000-000000000002";
  const unrelatedSession = "30000000-0000-4000-8000-000000000002";
  async function role(id, session = unrelatedSession, op = "object.upload") {
    await db.exec(`reset role; set role authenticated;
      set request.jwt.claim.sub='${id}';
      set request.jwt.claim.session='${session}';
      set request.storage.operation='${op}'`);
  }
  const bucket = "driver-verification-private";
  const name = (kind, id = applicant) => `${id}/${kind}-${"1".repeat(32)}.jpg`;
  const upload = (kind, owner = applicant, file = name(kind), bucketId = bucket) =>
    db.query("insert into storage.objects(bucket_id,name,owner_id) values($1,$2,$3)", [bucketId,file,owner]);
  const submit = (vehicle, birthday = "1997-06-06", licence = name("licence")) =>
    db.query("select public.submit_driver_application_verified($1,'AB-123',$2,$3,$4,$5,true)",
      [vehicle,birthday,name("bi"),licence,name("vehicle")]);
  const count = async () => (await db.query("select count(*)::int as n from storage.objects where bucket_id=$1", [bucket])).rows[0].n;
  try {
    await db.exec(sql("admin_operations_bootstrap.sql"));
    await db.exec(`
      create function auth.jwt() returns jsonb language sql stable as
        $$select jsonb_build_object('session_id',current_setting('request.jwt.claim.session',true))$$;
      create function storage.allow_only_operation(p text) returns boolean language sql stable as
        $$select p=current_setting('request.storage.operation',true)$$;
      create table storage.buckets(id text primary key,name text,public bool,file_size_limit int,allowed_mime_types text[]);
      alter table storage.objects add column owner_id text, add column created_at timestamptz not null default now();
      alter table storage.objects enable row level security;
      grant usage on schema storage,auth to authenticated,anon;
      grant select,insert,delete,update on storage.objects to authenticated,anon;
      create policy permissive_legacy on storage.objects for all to authenticated using (true) with check(true);
      create function public.register_driver(text,text,text,text,text,text,text,boolean) returns void language sql as $$select$$;
    `);
    await db.exec(sql("..","migrations","20261206000100_driver_application.sql"));
    await db.exec(sql("..","migrations","20261208230046_admin_operations.sql"));
    await db.exec(sql("..","migrations","20261209100000_driver_document_verification.sql"));
    await db.query("insert into auth.users(id) values($1),($2),($3)",[applicant,operator,other]);
    await db.query("insert into public.profiles(id) values($1),($2),($3)",[applicant,operator,other]);
    await db.query("insert into public.app_admins(user_id) values($1)",[operator]);
    const get = async q => (await db.query(q)).rows[0].result;
    await role(applicant);
    assert.equal((await get("select public.driver_document_enrolment() result")).accepting,false);
    await assert.rejects(upload("bi"), /row-level security/i);
    await assert.rejects(upload("bi",applicant,`${applicant}/driver-docs/old`,"private-delivery-files"), /row-level security/i);
    await assert.rejects(db.exec("select public.register_driver('a','b','c','d','e','f','g',true)"), /permission denied/i);
    await assert.rejects(db.exec("select public.submit_driver_application('a','b','c','d','e','f','g','h',true)"), /actualize/i);

    await db.exec("reset role; update maisgas_driver_private.settings set accepting=true");
    await role(other);
    await assert.rejects(upload("bi",other), /row-level security/i);
    await role(applicant, unrelatedSession, "object.sign_upload_url");
    await assert.rejects(upload("bi"), /row-level security/i);

    await role(applicant);
    for (const kind of ["bi","vehicle"]) await upload(kind);
    assert.equal(await count(), 0);
    await assert.rejects(submit("van","2017-06-06"), /minimum age/i);
    await assert.rejects(submit("car","1997-06-06",null), /documents missing/i);
    await assert.rejects(submit("tricycle","1997-06-06"), /documents missing/i);
    await upload("licence");
    await submit("van");
    await assert.rejects(upload("bi"), /row-level security/i);
    await assert.rejects(db.query("select public.admin_driver_verification($1)",[applicant]), /admin access required/i);
    await assert.rejects(db.exec("select * from maisgas_driver_private.verifications"), /permission denied/i);

    await role(operator,operatorSession,"object.get_authenticated");
    const {rows: [{result: {revision, birth_date, licence}}]} = await db.query(
      "select public.admin_driver_verification($1) as result",[applicant]);
    assert.equal(birth_date,"1997-06-06");
    assert.equal(licence,true);
    assert.equal(await count(),0);
    await assert.rejects(db.query("select public.admin_review_driver($1,true,null)",[applicant]),/updated document review/i);
    await assert.rejects(db.query("select public.admin_approve_verified_driver($1,$2,true)",[applicant,revision]),/inspect all/i);
    await db.query("select public.admin_access_driver_document($1,$2,'bi')",[applicant,revision]);
    assert.equal(await count(),1);
    await role(operator, unrelatedSession,"object.get_authenticated");
    assert.equal(await count(),0);
    await role(operator,operatorSession,"object.sign");
    assert.equal(await count(),0);
    await role(operator,operatorSession,"object.list");
    assert.equal(await count(),0);
    await role(operator,operatorSession,"object.get_authenticated");
    for (const kind of ["licence","vehicle"]) {
      await db.query("select public.admin_access_driver_document($1,$2,$3)",[applicant,revision,kind]);
    }
    assert.equal(await count(),3);
    await assert.rejects(db.query("select public.admin_approve_verified_driver($1,$2,false)",[applicant,revision]),/independent document review/i);
    await db.query("select public.admin_approve_verified_driver($1,$2,true)",[applicant,revision]);
    assert.equal(await count(),0);
    await db.exec("reset role");
    assert.equal(await get("select count(*)::int as result from maisgas_driver_private.document_access"),3);
    assert.equal(await get("select count(*)::int as result from public.admin_audit_logs where action='approve_driver'"),1);
    console.log("PASS: closed by default, ownership, 18+, licence, legacy guards, session-scoped photos, no signed URLs/listing, audited approval");
  } finally {
    await db.close();
  }
}
run().catch(error => { console.error(error.message, error.code, error.where || ""); process.exitCode = 1; });
