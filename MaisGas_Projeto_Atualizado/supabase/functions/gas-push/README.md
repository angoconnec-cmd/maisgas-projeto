# Notificações +Gás para Android

1. Registar ao.maisgas.mais_gas.app no Firebase e fornecer android/app/google-services.json antes da compilação. O Gradle exige este ficheiro para gerar o APK. Fornecer o ficheiro também em cada ambiente de compilação, fora do Git. A recolha pelo Analytics fica desactivada por omissão.
2. Activar Firebase Cloud Messaging API v1 e guardar o JSON de uma conta de serviço dedicada com cloudmessaging.messages.create no segredo FCM_SERVICE_ACCOUNT_JSON das Edge Functions. Nunca incluir a chave privada no APK ou no Git.
3. A migração 20261214000300_gas_push.sql e a função gas-push já foram instaladas no projecto +Gás. O endereço da função na migração pertence a esse projecto. Para ambientes isolados trocar o endereço antes de aplicar. A função usa --no-verify-jwt e valida x-gas-hook através da RPC reservada ao servidor e do Vault.
4. Testar com contas fictícias em dois Android. Autorizar notificações e confirmar aprovação e rejeição em cadastros separados. Colocar o entregador aprovado online na zona do cliente. Com a app em segundo plano, criar um pedido e verificar o som. Aceitar, iniciar percurso e tocar em Cheguei. Verificar os três avisos do cliente e a ausência de duplicação na segunda chegada. Repetir com a app aberta e depois fechada normalmente. Confirmar que o logout revoga a sessão e remove o registo do dispositivo.

O Android pode silenciar ou impedir avisos quando o utilizador bloqueia notificações, força a paragem da app ou restringe a bateria. Ofertas expiram no FCM em 60 segundos.
