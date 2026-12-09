// Serve the compiled Flutter web directory locally. All Supabase calls are mocked.
const assert = require('node:assert/strict');
const path = require('node:path');
const {chromium} = require('playwright');
const wasm = process.env.CANVASKIT_DIR;
const id='00000000-0000-4000-8000-000000000096';
const origin=process.env.APP_ORIGIN || 'http://127.0.0.1:8805';
const project='lnitaxomqdeadhzxduqf';
const now=Math.floor(Date.now()/1000);
const token=[{alg:'HS256',typ:'JWT'},{sub:id,iat:now,exp:now+3600,aud:'authenticated'},'local-simulation'].map(v=>Buffer.from(typeof v==='string'?v:JSON.stringify(v)).toString('base64url')).join('.');
const user={id,aud:'authenticated',role:'authenticated',email:'synthetic@example.invalid',app_metadata:{provider:'email'},user_metadata:{requested_driver:true},created_at:new Date().toISOString()};
const session={access_token:token,refresh_token:'synthetic-only',expires_at:now+3600,expires_in:3600,token_type:'bearer',user};
(async()=>{
 const browser=await chromium.launch({...(process.env.CHROMIUM_PATH ? {executablePath:process.env.CHROMIUM_PATH} : {}),headless:true,args:['--no-sandbox','--force-renderer-accessibility']});
 try {
  const page=await browser.newPage({serviceWorkers:'block',viewport:{width:Number(process.env.WIDTH||1366),height:880}});
  const events=[];
  let blocked=false, appeal=null;
  const errors=[];
  page.on('pageerror',error=>errors.push(error.message));
  if(page.routeWebSocket) await page.routeWebSocket('**/*', ws => ws.close());
  await page.addInitScript(({project,session})=>{
   localStorage.setItem('sb-'+project+'-auth-token', JSON.stringify(session));
   localStorage.setItem('flutter.splash_intro_seen','true');
   localStorage.setItem('flutter.onboarding_complete','true');
  },{project,session});
  await page.route('**/*',async route=>{
   const u=new URL(route.request().url());
   if (u.protocol==='wss:') return route.abort();
   if(wasm && u.hostname==='www.gstatic.com' && u.pathname.startsWith('/flutter-canvaskit/')) {
     const file=u.pathname.split('/').slice(3).join('/');
     return route.fulfill({path:path.join(wasm,file),headers:{'Access-Control-Allow-Origin':'*'}});
   }
   if(!u.hostname.endsWith('.supabase.co')) return route.continue();
   const p=u.pathname;
   events.push(p);
   const headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Methods':'GET,POST,PUT,DELETE,OPTIONS','Access-Control-Allow-Headers':'*'};
   if(route.request().method()==='OPTIONS') return route.fulfill({status:200,headers,body:''});
   const ret=(json,status=200)=>route.fulfill({status,headers,json});
   if(p.endsWith('/auth/v1/user')) return ret(user);
   if(p.endsWith('/rpc/my_account_access')) return ret(blocked?{state:'suspended',category:'terms',reason:'Motivo público da conta de teste',appeal}:{state:'active'});
   if(p.endsWith('/rpc/submit_suspension_appeal')) { appeal={status:'open',messages:[]}; return ret(id); }
   if(p.endsWith('/rpc/current_profile_is_complete')) return ret(true);
   if(p.endsWith('/profiles')) return ret({id,name:'Entregador fictício',phone:'900000001',avatar_path:'fixture.jpg',role:'driver',is_blocked:blocked});
   if(p.endsWith('/drivers')) return ret(blocked?null:{id,approval_status:'approved',online:false,training_completed:true});
   return ret([]);
  });
  await page.goto(origin+'/',{waitUntil:'domcontentloaded'});
  await page.waitForFunction(()=>document.querySelector('flt-semantics-placeholder'),{},{timeout:45000});
  await page.locator('flt-semantics-placeholder').evaluate(el=>el.click());
  await page.getByRole('button',{name:'Abrir menu'}).waitFor({timeout:20000});
  assert(events.some(path=>path.endsWith('/rpc/my_account_access')));
  // Simulate switching focus to an admin window before suspending the driver.
  await page.evaluate(()=>window.dispatchEvent(new Event('blur')));
  await page.waitForTimeout(300);
  const initialReads=events.filter(x=>x.includes('my_account_access')).length;
  blocked=true;
  await page.locator('[aria-label*="A tua conta foi suspensa"]').first().waitFor({timeout:12000});
  assert(events.filter(x=>x.includes('my_account_access')).length > initialReads);
  assert.equal(await page.getByRole('button',{name:'Abrir menu'}).count(),0);
  assert.match(await page.locator('body').ariaSnapshot(), /Motivo público da conta de teste/);
  await page.getByRole('button',{name:'Ver como contestar'}).click();
  await page.getByRole('button',{name:'Contestar suspensão',exact:true}).waitFor();
  assert.match(await page.locator('body').ariaSnapshot(), /Como pedir uma revisão/);
  assert.equal(await page.getByRole('button',{name:'Sair da conta'}).count(),1);
  assert.equal(events.filter(x=>x.includes('submit_suspension_appeal')).length,0);
  if (process.env.SCREENSHOT) await page.screenshot({path:process.env.SCREENSHOT});
  assert.deepEqual(errors,[]);
  console.log('PASS: real Flutter web replaces the existing driver dashboard with persistent suspension while unfocused, with instructions and private appeal controls.');
 } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1});
