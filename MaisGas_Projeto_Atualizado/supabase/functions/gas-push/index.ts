import { importPKCS8, SignJWT } from "npm:jose@5.10.0";

const messages: Record<string,string> = {
  offer: "Novo pedido disponível na sua zona. Abra o +Gás para consultar.",
  accepted: "O seu pedido foi aceite.",
  on_the_way: "O entregador está a caminho.",
  arrived: "O entregador chegou. Prepare-se para receber a botija.",
  approved: "O seu cadastro de entregador foi aprovado.",
  rejected: "O seu cadastro foi rejeitado. Consulte o motivo no +Gás.",
};

async function authorize(account: {private_key:string; client_email:string}) {
  const key = await importPKCS8(account.private_key, "RS256");
  const endpoint = "https://oauth2.googleapis.com/token";
  const assertion = await new SignJWT({scope:"https://www.googleapis.com/auth/firebase.messaging"})
    .setProtectedHeader({alg:"RS256"}).setIssuer(account.client_email)
    .setAudience(endpoint).setIssuedAt().setExpirationTime("5m").sign(key);
  const response = await fetch(endpoint, {method:"POST", body:new URLSearchParams({
    grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer", assertion,
  })});
  if (!response.ok) throw new Error("oauth");
  return (await response.json()).access_token;
}

Deno.serve(async request => {
  const secret = request.headers.get("x-gas-hook");
  if (request.method !== "POST" || !secret || !/^[a-f0-9]{64}$/.test(secret))
    return new Response(null,{status:403});
  try {
    const {id, validateOnly} = await request.json();
    const probe = validateOnly === true;
    if (probe && id !== "00000000-0000-0000-0000-000000000000")
      return new Response(null,{status:400});
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const claim = await fetch(Deno.env.get("SUPABASE_URL")+"/rest/v1/rpc/claim_gas_push", {
      method:"POST",headers:{apikey:serviceKey,Authorization:"Bearer "+serviceKey,"Content-Type":"application/json"},
      body:JSON.stringify({p_id:id,p_secret:secret}),
    });
    if (!claim.ok) return new Response(null,{status:403});
    const rows: {kind:string;token:string}[] = await claim.json();
    if (!probe && !rows.length) return new Response(null,{status:204});
    const config = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
    if (!config) return new Response("Firebase por configurar",{status:503});
    const account = JSON.parse(config);
    const access = await authorize(account);
    const endpoint = "https://fcm.googleapis.com/v1/projects/"+encodeURIComponent(account.project_id)+"/messages:send";
    if (probe) {
      if (account.project_id !== "maisgas-440d8") return new Response("project mismatch",{status:409});
      const result = await fetch(endpoint, {method:"POST",
        headers:{Authorization:"Bearer "+access,"Content-Type":"application/json"},
        body:JSON.stringify({validate_only:true,message:{topic:"gas-config-check",data:{check:"1"}}}),
      });
      await result.body?.cancel();
      return Response.json({validated:result.ok,fcmStatus:result.status},{status:result.ok?200:502});
    }
    let failed = 0;
    for (let i=0;i<rows.length;i+=10) {
      await Promise.all(rows.slice(i,i+10).map(async ({kind,token})=>{
        const offer = kind === "offer";
        const body = JSON.stringify({message:{token,data:{kind},
          notification:{title:offer ? "Novo pedido · +Gás" : "+Gás",body:messages[kind]},
          android:{priority:"HIGH",ttl:offer?"60s":"600s",notification:{
            channel_id:offer?"gas_offers":"gas_updates",sound:"default",icon:"ic_gas_notification",tag:id,
          }},
        }});
        for(let attempt=0;attempt<3;attempt++){
          try {
            const response = await fetch(endpoint,{method:"POST",body,
              headers:{Authorization:"Bearer "+access,"Content-Type":"application/json"}});
            await response.body?.cancel();
            if(response.ok) return;
            if(response.status<500 && response.status!==429) break;
          } catch { /* Retry transient network failures. */ }
          await new Promise(resolve=>setTimeout(resolve,500*(attempt+1)));
        }
        failed++;
      }));
    }
    return Response.json({failed},{status:failed?502:200});
  } catch { return new Response("Falha no envio",{status:500}); }
});
