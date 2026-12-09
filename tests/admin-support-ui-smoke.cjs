const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const repo = process.argv[2] || path.join(__dirname, "..");
const source = path.join(repo, "MaisGas_Projeto_Atualizado/web/admin");
function fakeBackend() {
  const now = "2026-12-09T08:30:00Z";
  const order = {id:"order-1",driver_id:"driver-1",customer_id:"customer-1",status:"accepted",created_at:now};
  const message = {id:"m0",body:"<img src=x onerror=alert(1)>\nEntregador não veio.",created_at:now,from_team:false};
  const ticket = {id:"ticket-1",order_id:order.id,requester_name:"Cliente Teste",
    category:"no_show",status:"open",created_at:now,updated_at:now,messages:[message]};
  const complaint = {id:"ticket-2",order_id:null,requester_name:"Outra conta fictícia",
    category:"complaint",status:"resolved",created_at:now,updated_at:now,messages:[]};
  const other = {id:"ticket-3",order_id:null,requester_name:"Entregador de teste",
    category:"suspension_appeal",status:"open",created_at:now,updated_at:now,
    messages:[{id:"a1",body:"Peço revisão da decisão",created_at:now,from_team:false}]};
  let inboxStarted = false;
  const receipts = new Map();
  window.newAppeal = () => { inboxStarted = true; };
  window.newSupportReply = () => { ticket.status="open"; ticket.messages.push({id:"m2",body:"Mais informação",created_at:now,from_team:false}); };
  window.calls = [];
  window.testOrder = order;
  window.tryStaleRequeue = true;
  const ok = data => ({data});
  let user;
  window.MAISGAS_ADMIN_CONFIG = {url:"https://mock.invalid",publishableKey:"none"};
  window.supabase = {createClient:() => ({
    auth:{
      async getSession(){return ok({session:null})},
      async getUser(){return ok({user})},
      async signInWithPassword({email}){user={id:"synthetic",email};return ok(true)},
      async signOut(){user=null;return ok(true)},
      onAuthStateChange(){},
    },
    async rpc(name,args={}) {
      window.calls.push([name,args]);
      switch(name) {
        case "admin_panel_allowed": return ok(user?.email.startsWith("admin"));
        case "admin_notifications": {
          const rows = [ticket,...(inboxStarted?[other]:[])].map(t=>{
            const m=t.messages.filter(m=>m.from_team===false).at(-1);
            return {ticket_id:t.id,category:t.category,status:t.status,created_at:m.created_at,requester_name:t.requester_name,
              unread:receipts.get(t.id)!==m.id};
          }).sort((a,b)=>Number(b.unread)-Number(a.unread));
          const operations = args.p_include_operations ? {pending_drivers:1,unassigned_orders:2,late_orders:3} : undefined;
          return ok({unread:rows.filter(r=>r.unread).length,rows,operations});
        }
        case "admin_mark_support_seen":
          receipts.set(args.p_ticket_id,args.p_message_id);
          return ok(true);
        case "admin_ops_overview": return ok({});
        case "admin_list_orders": return ok({rows:[],total:0});
        case "admin_support_list": return ok([ticket,complaint,...(inboxStarted?[other]:[])].filter(t=>!args.p_status||args.p_status===t.status));
        case "admin_support_get": return ok([ticket,complaint,other].find(t=>t.id===args.p_ticket_id));
        case "admin_support_reply":
          assertMock(args.p_ticket_id===ticket.id && args.p_body==="Vamos investigar.");
          ticket.messages.push({id:"m1",body:args.p_body,created_at:now,from_team:true});
          return ok("m1");
        case "admin_support_set_status":
          ticket.status = args.p_status;
          return ok(null);
        case "admin_order_timeline":
          return ok([{event:order.status==="searching"?"requeued":"assigned",created_at:now}]);
        case "admin_support_requeue_order":
          if (window.tryStaleRequeue) {
            window.tryStaleRequeue = false;
            return {error:{code:"22023",message:"assignment_changed"}};
          }
          assertMock(args.p_order_id===order.id && args.p_expected_driver_id===order.driver_id &&
            args.p_reason==="Cliente confirmou o não comparecimento." && args.p_confirm_no_pickup===true);
          order.status="searching";
          order.driver_id=null;
          return ok({order_id:order.id,status:order.status,previous_driver_id:args.p_expected_driver_id,eligible_driver_count:1});
        default:return {error:{code:"unexpected_rpc"}};
      }
    },
    from(name) {
      const q={select:()=>q,eq:()=>q,async in(key, ids) {
        assertMock(name==="profiles" && key==="id" && ids.includes(order.customer_id));
        return ok([{id:order.customer_id,name:"Cliente Teste"}, {id:order.driver_id,name:"Entregador Teste"}]);
      },async single(){return name==="orders"?ok(order):{error:{code:"unexpected_table"}}}};
      return q;
    },
  })};
  function assertMock(condition){if(!condition)throw new Error("unexpected_request")};
}
(async () => {
  const browser = await chromium.launch({headless:true,args:["--no-sandbox"],
    ...(process.env.CHROMIUM_PATH?{executablePath:process.env.CHROMIUM_PATH}:{})});
  try {
    const page = await browser.newPage({viewport:{width:Number(process.env.TEST_VIEWPORT_WIDTH || 375),height:820}});
    const errors=[];
    page.on("pageerror",e=>errors.push(e.message));
    await page.route("**/*", route => {
      const u=new URL(route.request().url());
      if(u.hostname!=="mock.invalid") return route.abort();
      if(u.pathname==="/admin/vendor/supabase.js") return route.fulfill({
        contentType:"text/javascript",body:"("+fakeBackend.toString()+")();"});
      const types={"/admin/index.html":"text/html","/admin/styles.css":"text/css","/admin/admin.js":"text/javascript"};
      if(types[u.pathname]) return route.fulfill({contentType:types[u.pathname],
        body:fs.readFileSync(path.join(source,path.basename(u.pathname)))});
      return route.fulfill({contentType:"text/javascript",body:""});
    });
    await page.clock.install();
    await page.goto("https://mock.invalid/admin/index.html");
    const click = async (name) => page.getByRole("button",{name,exact:true}).click();
    const seen = async (msg) => page.getByText(msg,{exact:true}).first().waitFor();
    const calls = async (name) => page.evaluate(n=>window.calls.filter(c=>c[0]===n).map(c=>c[1]),name);
    const login = async(email)=>{
      await page.locator('input[name="email"]').fill(email);
      await page.locator('input[name="password"]').fill("synthetic-only");
      await click("Entrar");
    };
    await login("visitor@example.invalid");
    await seen("Esta conta não tem acesso à administração.");
    assert.equal((await calls("admin_support_list")).length,0);
    assert.equal((await calls("admin_notifications")).length,0);
    await login("admin@example.invalid");
    await seen("Precisa de atenção");
    await click("Apoio");
    await seen("2 atendimentos");
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
    assert.equal(await page.getByRole("button",{name:"Exportar esta página",exact:true}).isVisible(),false);
    await page.getByLabel("Estado do atendimento",{exact:true}).selectOption("open");
    await seen("1 atendimento");
    await click("Abrir atendimento");
    await seen("Conversa com o cliente");
    assert.equal(await page.locator(".support-ticket img").count(),0);
    assert.equal(await page.locator(".support-ticket .messages-history p").first().textContent(),
      "<img src=x onerror=alert(1)>\nEntregador não veio.");
    await click("Enviar resposta");
    await seen("Escreva a resposta (até 2.000 caracteres).");
    assert.equal((await calls("admin_support_reply")).length,0);
    await page.getByLabel("Resposta da equipa",{exact:true}).fill("  Vamos investigar.  ");
    await click("Enviar resposta");
    await seen("Resposta enviada.");
    await seen("Equipa de apoio");
    await seen("Vamos investigar.");
    await page.getByLabel("Estado deste atendimento",{exact:true}).selectOption("in_progress");
    await click("Guardar estado");
    await seen("Estado do atendimento actualizado.");
    await click("Ver pedido associado");
    await seen("Relançar pedido");
    const relaunch=page.getByRole("button",{name:"Devolver pedido à procura",exact:true});
    assert.equal(await relaunch.isDisabled(),true);
    await page.getByLabel("Motivo para relançar",{exact:true}).fill("Cliente confirmou o não comparecimento.");
    assert.equal(await relaunch.isDisabled(),true);
    await page.getByRole("checkbox",{name:"Confirmei que a botija ainda não foi recolhida.",exact:true}).check();
    await relaunch.click();
    await seen("Não foi possível confirmar o relançamento. Volte a abrir os detalhes e verifique o estado e o entregador antes de tentar novamente.");
    await click("Voltar ao atendimento");
    // Buying and in-transit orders cannot be requeued even from an active no-show ticket.
    await page.evaluate(()=>window.testOrder.status="buying");
    await click("Ver pedido associado");
    assert.equal(await relaunch.count(),0);
    await click("Voltar ao atendimento");
    await page.evaluate(()=>window.testOrder.status="accepted");
    await click("Ver pedido associado");
    await page.getByLabel("Motivo para relançar",{exact:true}).fill("Cliente confirmou o não comparecimento.");
    await page.getByRole("checkbox",{name:"Confirmei que a botija ainda não foi recolhida.",exact:true}).check();
    await relaunch.click();
    await seen("O pedido voltou à procura. Um novo entregador ainda terá de o aceitar.");
    await seen("Devolvido à procura");
    assert.equal(await relaunch.count(),0);
    assert.equal((await calls("admin_support_requeue_order")).at(-1).p_expected_driver_id,"driver-1");
    await click("Voltar ao atendimento");
    await page.getByLabel("Estado deste atendimento",{exact:true}).selectOption("resolved");
    await click("Guardar estado");
    await seen("Este atendimento está resolvido. Altere o estado para retomar a conversa.");
    assert.equal(await page.getByRole("button",{name:"Enviar resposta",exact:true}).count(),0);
    await click("Fechar");
    await page.locator(".support-ticket").waitFor({state:"detached"});
    await click("Pedidos");
    await page.waitForFunction(()=>document.querySelector('#notifications-badge').hidden);
    await page.evaluate(()=>window.newAppeal());
    await page.clock.fastForward(15000);
    await page.getByRole("button",{name:"Notificações: 1 atendimento com novidades"}).click();
    const panel = page.getByRole("region",{name:"Notificações",exact:true});
    await panel.getByRole("button",{name:/Contestação de suspensão.*Por ler/}).waitFor();
    await panel.getByRole("button",{name:/Candidaturas por rever/}).waitFor();
    assert.equal(await panel.evaluate(el=>el.getBoundingClientRect().right <= innerWidth && el.getBoundingClientRect().left >= 0),true);
    if (process.env.NOTIFICATION_SCREENSHOT) await page.screenshot({path:process.env.NOTIFICATION_SCREENSHOT});
    await page.keyboard.press("Escape");
    assert.equal(await panel.isVisible(),false);
    await page.getByRole("button",{name:"Notificações: 1 atendimento com novidades"}).click();
    await panel.getByRole("button",{name:/Contestação de suspensão.*Por ler/}).click();
    await seen("Peço revisão da decisão");
    assert.deepEqual((await calls("admin_mark_support_seen")).at(-1),{p_ticket_id:"ticket-3",p_message_id:"a1"});
    await page.waitForFunction(()=>document.querySelector('#notifications-badge').hidden);
    await click("Fechar");
    await page.evaluate(()=>window.newSupportReply());
    await page.clock.fastForward(15000);
    await page.getByRole("button",{name:"Notificações: 1 atendimento com novidades"}).click();
    await panel.getByRole("button",{name:/Mensagem de apoio.*Por ler/}).waitFor();
    await panel.getByRole("button",{name:/Contestação de suspensão.*Vista/}).waitFor();
    await click("Fechar notificações");
    await click("Sair da conta");
    assert.equal(await panel.isVisible(),false);
    assert.equal(await page.locator('#notifications-list li').count(),0);
    assert.deepEqual(errors,[]);
    console.log("PASS: admin support queue and status filter, synthetic thread, literal text, mandatory reply, status update, reviewed requeue, stale assignment refusal, buying-state restriction, cross-page notifications, unread receipts, polling and logout cleanup.");
  } finally {await browser.close()}
})().catch(error=>{console.error(error);process.exit(1)});
