const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {chromium} = require('playwright');
const root = process.argv[2] || __dirname;
const source = path.join(root, 'MaisGas_Projeto_Atualizado/web/admin');
const fake = function() {
  const now = '2026-12-08T12:14:00Z', id = 'c825cad7-1efd-4d65-9d11-5f32737ff3a1';
  const row = {id,status:'on_the_way', quantity:2,product_id:'p1',product_name:'Botija 12 kg',zone_id:'z1',zone_name:'Namibe',created_at:now,total:3000};
  const account = {id,role:'customer',state:'active',name:'Cliente Teste',email:'user@example.invalid',phone:'0000',last_sign_in_at:now};
  const driver = {id,approval_status:'pending',plate:'TESTE',training_completed:true,doc_bi_path:'one',doc_licence_path:'two',doc_vehicle_path:'three'};
  const events = [{event:'created',created_at:now},{event:'on_the_way',created_at:'2026-12-08T12:15:00Z'}];
  const audit = [], messages = [];
  window.calls = [];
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
        case 'admin_list_accounts':return Promise.resolve(result({total:1,rows:[account]}));
        case 'admin_account_detail':return Promise.resolve(result({audit,messages}));
        case 'admin_order_timeline':return Promise.resolve(result(events));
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
    from(table) {
      const data = {orders:[row],zones:[{id:'z1',name:'Namibe'}],drivers:[driver],profiles:[account]}[table] || [];
      const chain = {then(onFulfilled,onRejected){return Promise.resolve(chain.singleRequested?result(data[0]):{...result(data),count:data.length}).then(onFulfilled,onRejected);},
        single(){chain.singleRequested=true;return chain;}};
      for (const method of ['select','eq','ilike','order','range']) chain[method]=()=>chain;
      return chain;
    },
  };
  window.supabase={createClient:()=>client};
  window.MAISGAS_ADMIN_CONFIG={url:'http://mock.invalid', publishableKey:'no-network'};
};
(async () => {
  const browser = await chromium.launch({...(process.env.CHROMIUM_PATH ? {executablePath:process.env.CHROMIUM_PATH} : {}),headless:true,args:['--no-sandbox']});
  try {
    const page = await browser.newPage({viewport:{width:375,height:850}});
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
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await seen('Linha do tempo');await seen('Saiu para entrega');
    await page.getByRole('button',{name:'Fechar',exact:true}).click();
    await page.getByRole('button',{name:'Contas',exact:true}).click();
    await seen('Último acesso');
    await page.locator('#search').fill('user@example.invalid');
    await page.getByRole('button',{name:'Pesquisar',exact:true}).click();
    await page.waitForFunction(()=>window.calls.some(x=>x[0]==='admin_list_accounts'&&x[1]?.p_search==='user@example.invalid'));
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await page.getByRole('button',{name:'Bloquear',exact:true}).click();
    await seen('Indique o motivo da alteração de acesso.');
    assert.equal(await call('admin_manage_user'),undefined);
    await page.getByLabel('Motivo do bloqueio').fill('Motivo de teste');
    await page.getByRole('button',{name:'Bloquear',exact:true}).click();
    await seen('Acesso actualizado.');
    assert.equal((await call('admin_manage_user')).p_reason,'Motivo de teste');
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await seen('Conta bloqueada');
    assert.equal(await page.getByLabel('Nova mensagem no app').count(),0);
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
    await page.getByRole('button',{name:'Ver detalhes',exact:true}).click();
    await page.getByRole('button',{name:'Rejeitar',exact:true}).click();
    await seen('Indique o motivo da rejeição.');
    assert.equal(await call('admin_review_driver'),undefined);
    await page.getByRole('button',{name:'Aprovar',exact:true}).click();
    await seen('Decisão guardada.');
    assert.equal((await call('admin_review_driver')).p_approved,true);
    await page.getByRole('button',{name:'Sair da conta',exact:true}).click();
    await seen('Sessão terminada.');
    assert.equal(await page.locator('#app').isVisible(),false);
    assert.deepEqual(errors,[]);
    console.log('PASS: login denial, overview, queue/zone filters, timeline, mobile fit, account search, reason gating, block/unblock, audit, literal individual message, approval and logout (isolated mocks).');
  } finally { await browser.close(); }
})().catch(err=>{console.error(err);process.exit(1)});
