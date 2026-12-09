// Isolated test. Run with @electric-sql/pglite on NODE_PATH.
const { PGlite } = require('@electric-sql/pglite');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const sql = file => fs.readFileSync(path.join(__dirname,file),'utf8');
const admin1='00000000-0000-4000-8000-000000000011';
const admin2='00000000-0000-4000-8000-000000000012';
const user='00000000-0000-4000-8000-000000000013';
const suspended='00000000-0000-4000-8000-000000000014';
(async()=>{
  const db = new PGlite();
  const as = async id=>{
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub',$1,false)",[id||'']);
    await db.exec(id?'set role authenticated':'set role anon');
  };
  const row = async (q,args=[]) => (await db.query(q,args)).rows[0].data;
  const inbox = (ops=false) => row("select public.admin_notifications($1) data",[ops]);
  const seen = (ticket,m) => row("select public.admin_mark_support_seen($1,$2) data",[ticket,m]);
  try {
    await db.exec(sql('admin_operations_bootstrap.sql'));
    await db.exec(sql('../migrations/20261208230046_admin_operations.sql'));
    await db.exec(sql('../migrations/20261209072612_support_tickets.sql'));
    // Legacy synthetic support setup, including the category introduced by suspension.
    await db.exec(`
      alter table public.support_tickets drop constraint support_tickets_category_check;
      alter table public.support_tickets add check(category in ('delay','no_show','change_driver','complaint','other','suspension_appeal'));
      insert into auth.users(id) values ('${admin1}'),('${admin2}'),('${user}'),('${suspended}');
      insert into public.profiles(id,name,is_blocked) values
        ('${admin1}','Admin A',false),('${admin2}','Admin B',false),('${user}','Cliente',false),('${suspended}','Entregador',true);
      insert into public.app_admins(user_id) values ('${admin1}'),('${admin2}');
    `);
    await db.exec(sql('../migrations/20261209125312_admin_notification_center.sql'));
    const appeal=await row("insert into public.support_tickets(requester_id,category) values($1,'suspension_appeal') returning id data",[suspended]);
    const a1=await row("insert into public.support_ticket_messages(ticket_id,author_id,body) values($1,$2,'Motivo privado') returning id data",[appeal,suspended]);
    await as(null);
    await assert.rejects(inbox(),{code:'42501'});
    await as(user);
    const ticket=await row("select public.support_create_ticket('other','Texto privado',null) data");
    await assert.rejects(inbox(),{code:'42501'});
    await assert.rejects(seen(appeal,a1),{code:'42501'});
    await as(suspended);
    await assert.rejects(inbox(),{code:'42501'});
    await as(admin1);
    const initial=await inbox(true);
    assert.equal(initial.unread,2);
    assert(initial.operations && Object.hasOwn(initial.operations,'pending_drivers'));
    assert.equal(initial.rows.find(x=>x.ticket_id===appeal).category,'suspension_appeal');
    assert(!JSON.stringify(initial).includes('Texto privado')&&!JSON.stringify(initial).includes('Motivo privado'));
    assert.equal(await seen(ticket,a1),false);
    assert.equal(await seen(appeal,a1),true);
    const details=await row("select public.admin_support_get($1) data",[ticket]);
    const m1=details.messages[0].id;
    assert.equal(await seen(ticket,m1),true);
    assert.equal((await inbox()).unread,0);
    const response=await row("select public.admin_support_reply($1,'Resposta da equipa') data",[ticket]);
    assert.equal(await seen(ticket,response),false);
    assert.equal((await inbox()).unread,0);
    await as(admin2);
    assert.equal((await inbox()).unread,2,'read state is per administrator');
    await as(user);
    const m2=await row("select public.support_reply($1,'Nova mensagem') data",[ticket]);
    await as(admin1);
    assert.equal((await inbox()).unread,1);
    assert.equal((await inbox()).rows[0].ticket_id,ticket);
    assert.equal(await seen(ticket,m1),true);
    assert.equal((await inbox()).unread,1,'opening older content never clears newer messages');
    assert.equal(await seen(ticket,m2),true);
    assert.equal(await seen(ticket,m1),true);
    assert.equal((await inbox()).unread,0,'stale receipts never replace a newer one');
    console.log('PASS: admin access, new support and appeals, privacy, monotonic per-admin receipts, incoming-only notifications, operation counts.');
  } finally { await db.close(); }
})().catch(e=>{console.error(e.message,e.code,e.where||'');process.exitCode=1});
