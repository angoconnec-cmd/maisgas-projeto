# Avisos do +Gás no navegador

O site usa o endpoint de registo autenticado `register_gas_push` e os eventos de
encomendas já configurados no Supabase. Não é necessário expor a chave do
servidor, mudar o Android nem configurar Firebase Auth no site.

1. No projecto Firebase `maisgas-440d8`, registe a aplicação **Web**. O Firebase
   Hosting é opcional; o site continua na Vercel.
2. Nas definições de Cloud Messaging, use o par Web Push existente. Se não
   existir, gere um par uma única vez. Copie apenas a chave VAPID pública.
3. Em Production na Vercel, defina `MAISGAS_FIREBASE_WEB_CONFIG` para um JSON
   com os campos públicos do SDK: `apiKey`, `projectId`, `messagingSenderId`,
   `appId` e `vapidKey`. Não inclua ficheiros de conta de serviço. A variável
   é opcional; sem configuração, o cartão e os pedidos de permissão ficam
   desligados. Para Preview é obrigatória a separação do Supabase e Firebase
   de teste; use `MAISGAS_STAGING_FIREBASE_WEB_CONFIG` no Preview.
4. Confirme, com contas de teste, «Agora não», «Permitir notificações»,
   «Desactivar avisos» e saída da conta. Uma encomenda de teste deve avisar só
   entregadores elegíveis; mudar para «A caminho» deve avisar apenas o cliente
   do pedido. Teste em primeiro plano e com o site numa aba em segundo plano.
   Clicar no aviso volta ao site; não abre automaticamente um pedido específico.

Testes de lógica do navegador: `node --test scripts/test-web-push.cjs`.
