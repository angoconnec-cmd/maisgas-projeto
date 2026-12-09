const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {chromium} = require('playwright');
const root = process.argv[2] || __dirname;
const source = path.join(root, 'MaisGas_Projeto_Atualizado/web/admin');
const fake = function() {
  const now = '2026-12-08T12:14:00Z', id = 'c825cad7-1efd-4d65-9d11-5f32737ff3a1';
  const row = {id,status:'on_the_way', quantity:2,product_id:'p1',product_name:'Botija 12 kg',zone_id:'z1',zone_name:'Namibe',created_at:now,total:3600,gas_price:1800,delivery_fee:0,payment_method:'cash',customer_id:id,driver_id:null,address:{label:'Casa',street:'Rua de teste',reference:'Portão verde',lat:-15.2,lng:12.1,pin_x:null}};
  const account = {id,role:'customer',state:'active',name:'Cliente Teste',email:'user@example.invalid',phone:'0000',last_sign_in_at:now};
  const driver = {id,approval_status:'pending',plate:'TESTE',training_completed:true,doc_bi_path:'one',doc_licence_path:'two',doc_vehicle_path:'three'};
  const events = [{event:'created',created_at:now},{event:'on_the_way',created_at:'2026-12-08T12:15:00Z'}];
  const audit = [], messages = [];
  const orderChat = Array.from({length:51}, (_,index)=>({
    id:index + 1,order_id:id,sender_id:index%2?'driver':'customer',
    sender_role:index%2?'driver':'customer',
    sender_name:index%2?'Entregador Teste':'Cliente Teste',
    body:index===50?'<img src=x onerror=invalid()>\nSegunda linha':`Mensagem ${index + 1}`,
    created_at:now,
  })).reverse();
  window.calls = [];
  window.removalEligibility = "orders";
  let deleted = false;
  window.setOrderAddress = (value) => { row.address = value; };
  window.resetDriver = (fields={}) => Object.assign(driver, {approval_status:"pending", rejection_reason:null, training_completed:true, doc_vehicle_path:"three"}, fields);
  let user = null;
  const result = (data) => ({data});
  const client = {
    auth: {
      async getSession(){return result({session:null})},
      async getUser(){return result({user})},
      async signInWithPassword({email}) { user={id:'administrator',email};return result(true) },
      async signOut(){user=null;return result(true)},
      onAuthStateChange(){},
    },
    rpc(name, p) {
      window.calls.push([name,p]);
      switch(name) {
        case 'admin_panel_allowed':return Promise.resolve(result(user.email.startsWith('admin')));
        case 'admin_ops_overview':return Promise.resolve(result({pending_drivers:1,unassigned_orders:2,late_orders:3,today_orders:4,today_completed:5,in_progress:6,active_customers:7}));
        case 'admin_list_orders':return Promise.resolve(result({total:1,rows:[row]}));
        case 'admin_list_accounts':return Promise.resolve(result(deleted ? {total:0,rows:[]} : {total:1,rows:[account]}));
        case 'admin_account_deletion_status':return Promise.resolve(result(window.removalEligibility));
        case 'admin_delete_account_permanently':
          if (window.removalEligibility !== "ready") return Promise.resolve(result(window.removalEligibility));
          deleted = true;
          return Promise.resolve(result("deleted"));
        case 'admin_account_detail':return Promise.resolve(result({audit,messages}));
        case 'admin_order_timeline':return Promise.resolve(result(events));
        case 'admin_list_order_messages':
          if (p.p_reason==='Sem permissão') return Promise.resolve({error:{code:'42501'}});
          if (p.p_reason==='Sem mensagens') return Promise.resolve(result([]));
          if (p.p_reason==='Resposta demorada') return new Promise(resolve=>{
            window.finishOrderChat=()=>resolve(result([{...orderChat[0],body:'Mensagem de uma consulta fechada'}]));
          });
          return Promise.resolve(result(orderChat.filter(m=>p.p_before_id==null||m.id<p.p_before_id).slice(0,p.p_limit)));
        case 'admin_suspend_account':
          audit.push({action:account.state==='blocked'?'publish_suspension_notice':'block_user',reason:p.p_internal_reason,admin_id:'administrator',created_at:now});
          account.state='blocked';
          return Promise.resolve(result(true));
        case 'admin_manage_user':
          account.state = p.p_action === 'block'?'blocked':'active';
          audit.push({action:p.p_action==='block'?'block_user':'unblock_user',reason:p.p_reason,admin_id:'administrator',created_at:now});
          return Promise.resolve(result(true));
        case 'admin_review_driver':
          driver.approval_status=p.p_approved?'approved':'rejected';
          return Promise.resolve(result(true));
        case 'admin_send_message':
          messages.push({id:messages.length,body:p.p_body,created_at:now,read_at:null});return Promise.resolve(result(true));
        default: return Promise.resolve({error:{code:'unexpected_rpc'}});
      }
    },
    storage: { from: bucket => ({
      async createSignedUrl(file, expires) {
        window.calls.push(["signDriverDocument", {bucket, file, expires}]);
        return result({signedUrl:"http://mock.invalid/admin/fixture-private-document"});
      },
    })},
    from(table) {
      const data = {orders:[row],zones:[{id:'z1',name:'Namibe'}],drivers:[driver],profiles:[account]}[table] || [];
      const chain = {then(onFulfilled,onRejected){return Promise.resolve(chain.singleRequested?result(data[0]):{...result(data),count:data.length}).then(onFulfilled,onRejected);},
        single(){chain.singleRequested=true;return chain;}};
      for (const method of ['select','eq','ilike','in','order','range']) chain[method]=()=>chain;
      return chain;
    },
  };
  window.supabase={createClient:()=>client};
  window.MAISGAS_ADMIN_CONFIG={url:'http://mock.invalid', publishableKey:'no-network'};
};
(async () => {
  const browser = await chromium.launch({...(process.env.CHROMIUM_PATH ? {executablePath:process.env.CHROMIUM_PATH} : {}),headless:true,args:['--no-sandbox']});
  try {
    const page = await browser.newPage({viewport:{width:Number(process.env.TEST_VIEWPORT_WIDTH||375),height:850}});
    const errors = [];
    page.on('pageerror',err=>errors.push(err.message));
    page.on('dialog', dialog=>dialog.accept());
    await page.route('**/*', route=>{
      const u = new URL(route.request().url());
      if(u.hostname!=='mock.invalid') return route.abort();
      const names={'/admin/index.html':'index.html','/admin/styles.css':'styles.css','/admin/admin.js':'admin.js'};
      const m=names[u.pathname];
      if(m) return route.fulfill({contentType:m.endsWith('.js')?'text/javascript':m.endsWith('.css')?'text/css':'text/html', body:fs.readFileSync(path.join(source,m))});
      if(u.pathname.endsWith('/vendor/supabase.js')) return route.fulfill({contentType:'text/javascript', body:'('+fake.toString()+')();'});
      return route.fulfill({contentType:'text/javascript',body:''});
    });
    await page.goto('http://mock.invalid/admin/index.html');
    const login=async(email)=>{await page.locator('input[name=email]').fill(email);await page.locator('input[name=password]').fill('test-only');await page.getByRole('button',{name:'Entrar',exact:true}).click()};
    const seen=async(s)=>await page.getByText(s,{exact:true}).first().waitFor();
    const call=async(name)=>await page.evaluate(n=>window.calls.filter(x=>x[0]===n).at(-1)?.[1],name);
    await login('usuario@example.invalid'); await seen('Esta conta não tem acesso à administração.');
    assert.equal(await page.locator('#app').isVisible(),false);
    assert.equal(await call('admin_ops_overview'),undefined);
    await login('admin@example.invalid');
    await seen('Precisa de atenção');await seen('Pedidos recentes');await seen('2 × Botija 12 kg');
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
    await page.getByRole('button',{name:'Ver entregas atrasadas',exact:true}).click();
    await seen('1 registo');
    assert.equal((await call('admin_list_orders')).p_queue,'late');
    await page.locator('#filter-zone').selectOption('z1');await page.waitForFunction(()=>window.calls.some(x=>x[0]==='admin_list_orders'&&x[1]?.p_zone==='z1'));
    await page.locator('#search').fill('#C825CAD7');
    await page.getByRole('button',{name:'Pesquisar',exact:true}).click();
    await page.waitForFunction(()=>window.calls.some(x=>x[0]==='admin_list_orders'&&x[1]?.p_search==='C825CAD7'));
    await page.getByRole('button',{name:'Ver detalhes do pedido #C825CAD7'}).click();
    await seen('Linha do tempo');await seen('Saiu para entrega');
    const details = page.getByRole('dialog');
    for (const value of ['Cliente Teste','Casa','Rua de teste','Ponto de referência: Portão verde','Dinheiro','3.600 Kz','1.800 Kz','0 Kz','Sem entregador atribuído']) await seen(value);
    assert.equal(await details.getByText(/pin_x|12\.1|sonangol-|\bcash\b/).count(),0);
    assert.equal(await details.evaluate(el=>el.scrollWidth <= el.clientWidth),true);
    assert.equal(await page.locator('#records .table-wrap').evaluate(el=>el.scrollWidth <= el.clientWidth),true);
    assert.equal(await details.locator('code').isVisible(),false);
    await details.getByText('Identificador completo',{exact:true}).click();
    await seen('c825cad7-1efd-4d65-9d11-5f32737ff3a1');
    await details.getByText('Identificador completo',{exact:true}).click();
    if (process.env.ORDERS_SCREENSHOT) {
      await details.evaluate(el=>{el.scrollTop=0});
      await page.screenshot({path:process.env.ORDERS_SCREENSHOT});
    }
    await details.locator('summary').filter({hasText:'Histórico da conversa do pedido'}).click();
    const conversation = page.getByRole('region',{name:'Histórico da conversa do pedido'});
    const reason = conversation.getByLabel('Motivo da consulta');
    const review = conversation.getByRole('button',{name:'Consultar conversa',exact:true});
    const reset = conversation.getByRole('button',{name:'Encerrar consulta',exact:true});
    const older = conversation.getByRole('button',{name:'Carregar mensagens anteriores',exact:true});
    const transcript = conversation.getByRole('list',{name:'Mensagens da conversa'});
    assert.equal(await call('admin_list_order_messages'),undefined);
    await reason.fill('   ');
    await review.click();
    await seen('Indique um motivo para consultar a conversa (até 500 caracteres).');
    assert.equal(await call('admin_list_order_messages'),undefined);
    await reason.fill('Sem permissão');
    await review.click();
    await seen('Não foi possível consultar a conversa. Verifique a ligação e as permissões.');
    assert.equal(await transcript.isVisible(),false);
    await reason.fill('Sem mensagens');
    await review.click();
    await seen('Este pedido não tem mensagens.');
    assert.equal(await older.isVisible(),false);
    await reset.click();
    await reason.fill('  Investigar falha na entrega  ');
    await review.click();
    await seen('50 mensagem(ns) nesta consulta.');
    assert.deepEqual(await call('admin_list_order_messages'),{
      p_order_id:'c825cad7-1efd-4d65-9d11-5f32737ff3a1',p_reason:'Investigar falha na entrega',p_before_id:null,p_limit:50,
    });
    assert.equal(await transcript.locator('img').count(),0);
    assert.equal(await transcript.locator('p').last().textContent(),'<img src=x onerror=invalid()>\nSegunda linha');
    assert.equal(await transcript.locator('p').first().textContent(),'Mensagem 2');
    await seen('Entregador · Entregador Teste');
    assert.equal(await reason.evaluate(el=>el.readOnly),true);
    assert.equal(await older.evaluate(el=>el===document.activeElement),true);
    await older.click();
    await seen('51 mensagem(ns) nesta consulta.');
    assert.equal(await transcript.locator('p').first().textContent(),'Mensagem 1');
    assert.equal((await call('admin_list_order_messages')).p_before_id,2);
    assert.equal((await call('admin_list_order_messages')).p_reason,'Investigar falha na entrega');
    assert.equal(await older.isVisible(),false);
    await reset.click();
    assert.equal(await transcript.locator('li').count(),0);
    assert.equal(await reason.inputValue(),'');
    await reason.fill('Resposta demorada');
    await review.click();
    await page.waitForFunction(()=>typeof window.finishOrderChat==='function');
    await page.getByRole('button',{name:'Fechar',exact:true}).click();
    await page.evaluate(()=>window.finishOrderChat());
    await page.evaluate(()=>window.setOrderAddress(JSON.stringify({street:'Rua antiga',reference:'Escola'})));
    await page.getByRole('button',{name:'Ver detalhes do pedido #C825CAD7'}).click();
    await seen('Rua antiga');
    await seen('Ponto de referência: Escola');
    await page.getByRole('button',{name:'Fechar',exact:true}).click();
    await page.evaluate(()=>window.setOrderAddress({lat:-15.2,lng:12.1}));
    await page.getByRole('button',{name:'Ver detalhes do pedido #C825CAD7'}).click();
    await seen('Morada não disponível');
    await page.getByRole('button',{name:'Fechar',exact:true}).click();
    await page.getByRole('button',{name:'Contas',exact:true}).click();
    assert.equal(await page.locator('.order-chat-review').count(),0);
    assert.equal(await page.getByText('Mensagem de uma consulta fechada',{exact:true}).count(),0);
    await seen('Último acesso');
    await page.locator('#search').fill('user@example.invalid');
    await page.getByRole('button',{name:'Pesquisar',exact:true}).click();
    await page.waitForFunction(()=>window.calls.some(x=>x[0]==='admin_list_accounts'&&x[1]?.p_search==='user@example.invalid'));
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await page.getByRole('button',{name:'Bloquear',exact:true}).click();
    await seen('Indique o motivo interno da suspensão.');
    assert.equal(await call('admin_suspend_account'),undefined);
    await page.getByLabel('Motivo interno (visível só à equipa)').fill('Motivo de teste');
    await page.getByLabel('Categoria da suspensão').selectOption('terms');
    await page.getByRole('button',{name:'Bloquear',exact:true}).click();
    await seen('Escreva o motivo que será apresentado ao utilizador.');
    assert.equal(await call('admin_suspend_account'),undefined);
    await page.getByLabel('Motivo apresentado ao utilizador').fill('Explicação pública');
    await page.getByRole('button',{name:'Bloquear',exact:true}).click();
    await seen('Acesso actualizado.');
    assert.deepEqual(await call('admin_suspend_account'),{p_user_id:'c825cad7-1efd-4d65-9d11-5f32737ff3a1',
      p_internal_reason:'Motivo de teste',p_category:'terms',p_public_reason:'Explicação pública'});
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await seen('Conta bloqueada');
    assert.equal(await page.getByLabel('Nova mensagem no app').count(),0);
    await page.locator('summary').filter({hasText:'Publicar ou actualizar o motivo da suspensão'}).click();
    await page.getByLabel('Motivo interno (visível só à equipa)').fill('Atualização interna');
    await page.getByLabel('Categoria da suspensão').selectOption('security');
    await page.getByLabel('Motivo apresentado ao utilizador').fill('Explicação actualizada');
    await page.getByRole('button',{name:'Publicar motivo',exact:true}).click();
    await seen('Motivo publicado.');
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await seen('Motivo de suspensão publicado');
    const removal = page.locator('.account-removal-panel');
    await removal.locator('summary').click();
    await removal.getByRole('button',{name:'Verificar elegibilidade'}).click();
    await seen('Esta conta tem histórico de pedidos ou entregas. A eliminação foi impedida para proteger o histórico.');
    assert.equal(await removal.getByRole('button',{name:'Confirmar eliminação definitiva'}).isVisible(),false);
    assert.equal(await call('admin_delete_account_permanently'),undefined);
    await page.getByLabel('Motivo do desbloqueio').fill('Fim do teste');
    await page.getByRole('button',{name:'Desbloquear',exact:true}).click();
    await seen('Acesso actualizado.');
    assert.equal((await call('admin_manage_user')).p_action,'unblock');
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await page.getByLabel('Nova mensagem no app').fill('<img src=x onerror=invalid()>');
    await page.getByRole('button',{name:'Enviar mensagem',exact:true}).click();
    await seen('<img src=x onerror=invalid()>');
    assert.equal(await page.locator('.messages-history img').count(),0);
    assert.equal((await call('admin_send_message')).p_body,'<img src=x onerror=invalid()>');
    await page.getByRole('button',{name:'Fechar',exact:true}).click();
    await page.getByRole('button',{name:'Visão geral',exact:true}).click();
    await page.getByRole('button',{name:'Rever cadastros',exact:true}).click();
    const reviewDriver = page.getByRole('button',{name:/Ver candidatura de Cliente Teste/});
    await reviewDriver.waitFor();
    assert.equal(await page.locator('#tbody').getByText('c825cad7-1efd-4d65-9d11-5f32737ff3a1',{exact:true}).count(),0);
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth),true);
    await reviewDriver.click();
    await seen('Dados do entregador');
    await seen('3 de 3 enviados. Abra cada ficheiro para conferir a legibilidade e os dados.');
    const reviewDialog=page.getByRole('dialog');
    assert.equal(await reviewDialog.evaluate(el=>el.scrollWidth<=el.clientWidth),true);
    assert.equal(await reviewDialog.locator('a').count(),0);
    await reviewDialog.getByRole('button',{name:'Consultar Bilhete de identidade',exact:true}).click();
    const privateLink=reviewDialog.getByRole('link',{name:'Abrir Bilhete de identidade numa nova aba'});
    await privateLink.waitFor();
    assert.equal(await privateLink.getAttribute('rel'),'noopener noreferrer');
    assert.deepEqual(await call('signDriverDocument'),{bucket:'driver-docs',file:'one',expires:60});
    await reviewDialog.getByRole('button',{name:'Rejeitar…',exact:true}).click();
    assert.equal(await reviewDialog.getByRole('button',{name:'Aprovar entregador',exact:true}).isVisible(),false);
    await reviewDialog.getByRole('button',{name:'Confirmar rejeição',exact:true}).click();
    await seen('Indique o motivo da rejeição.');
    assert.equal(await call('admin_review_driver'),undefined);
    await reviewDialog.getByRole('button',{name:'Voltar',exact:true}).click();
    await reviewDialog.getByRole('button',{name:'Aprovar entregador',exact:true}).click();
    await seen('Entregador aprovado.');
    assert.deepEqual(await call('admin_review_driver'),{p_id:'c825cad7-1efd-4d65-9d11-5f32737ff3a1',p_approved:true,p_reason:null});
    await page.evaluate(()=>window.resetDriver({doc_vehicle_path:null}));
    await page.getByRole('button',{name:'Actualizar',exact:true}).click();
    await reviewDriver.click();
    await seen('2 de 3 enviados. Abra cada ficheiro para conferir a legibilidade e os dados.');
    assert.equal(await reviewDialog.getByRole('button',{name:'Aprovar entregador',exact:true}).isDisabled(),true);
    await reviewDialog.getByRole('button',{name:'Rejeitar…',exact:true}).click();
    await reviewDialog.getByLabel('Motivo da rejeição').fill('Documento do veículo em falta');
    await reviewDialog.getByRole('button',{name:'Confirmar rejeição',exact:true}).click();
    await seen('Candidatura rejeitada.');
    assert.deepEqual(await call('admin_review_driver'),{p_id:'c825cad7-1efd-4d65-9d11-5f32737ff3a1',p_approved:false,p_reason:'Documento do veículo em falta'});
    await page.getByRole('button',{name:'Contas',exact:true}).click();
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    assert.equal(await removal.count(),0);
    await page.getByLabel('Motivo interno (visível só à equipa)').fill('Limpeza solicitada');
    await page.getByLabel('Categoria da suspensão').selectOption('other');
    await page.getByLabel('Motivo apresentado ao utilizador').fill('Encerramento da conta');
    await page.getByRole('button',{name:'Bloquear',exact:true}).click();
    await seen('Acesso actualizado.');
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await page.evaluate(()=>window.removalEligibility="ready");
    await removal.locator('summary').click();
    await removal.getByRole('button',{name:'Verificar elegibilidade'}).click();
    await seen('Conta elegível. Confirme a referência e indique o motivo.');
    const erase=removal.getByRole('button',{name:'Confirmar eliminação definitiva'});
    assert.equal(await erase.isDisabled(),true);
    await removal.getByLabel('Motivo da eliminação definitiva').fill('Teste sintético');
    await removal.getByLabel('Escreva ELIMINAR 737FF3A1 para confirmar').fill('ELIMINAR errado');
    assert.equal(await erase.isDisabled(),true);
    await removal.getByLabel('Escreva ELIMINAR 737FF3A1 para confirmar').fill('ELIMINAR 737FF3A1');
    await erase.click();
    await seen('Conta eliminada definitivamente.');
    await seen('0 registos');
    assert.deepEqual(await call('admin_delete_account_permanently'),{
      p_user_id:'c825cad7-1efd-4d65-9d11-5f32737ff3a1',p_confirmation:'ELIMINAR 737FF3A1',p_reason:'Teste sintético',
    });
    await page.getByRole('button',{name:'Sair da conta',exact:true}).click();
    await seen('Sessão terminada.');
    assert.equal(await page.locator('#app').isVisible(),false);
    assert.deepEqual(errors,[]);
    console.log('PASS: login denial, overview, queue/zone/reference filters, readable order details, timeline, scoped order chat review (reason, paging, access rejection, safe rendering, modal cleanup), mobile fit, account search, reason gating, block/unblock, audit, literal individual message, approval and logout (isolated mocks).');
  } finally { await browser.close(); }
})().catch(err=>{console.error(err);process.exit(1)});
