# +Gás

Aplicação Flutter de encomenda e entrega de gás no Namibe.

## Executar em desenvolvimento

Use Flutter 3.50.1 com Dart 3.14 e execute a partir da pasta do projeto.

```sh
flutter pub get
flutter run
```

A configuração por omissão aponta para o projeto Supabase `maisgas`. Para usar um ambiente de testes, passe `--dart-define=SUPABASE_URL=...` e `--dart-define=SUPABASE_PUBLISHABLE_KEY=...` ao iniciar a app. Use a chave publicável do ambiente selecionado.

## Plano do piloto

1. Alinhar moradas e pedidos com as funções e tabelas existentes do Supabase. A morada inclui a zona. O servidor calcula o preço da botija e a taxa de entrega. O piloto usa numerário.
2. Mostrar ofertas da zona do entregador aprovado. A aceitação, as transições de estado e a confirmação com código e prova fotográfica são feitas pelo servidor.
3. Apresentar o estado do pedido ao cliente e guardar a avaliação após a entrega.
4. Testar num ambiente separado com um produto ativo, uma conta de cliente e dois entregadores aprovados com a mesma zona de trabalho no Namibe. A zona é ativada pelo Supabase quando tem um entregador aprovado, disponível e com presença recente.
5. Testar e assinar a versão Android para o piloto. Depois do piloto, rever pagamentos eletrónicos, notificações e atendimento de reclamações.

## Validação do piloto

- Cliente guarda uma morada, confirma o total estimado e pede uma ou duas botijas.
- Dois entregadores disponíveis da mesma zona tentam aceitar o pedido. Só um deve ficar com a entrega.
- O entregador que aceitou avança para preparação e depois para a entrega. O cliente acompanha o estado a partir da confirmação ou do histórico.
- O entregador verifica válvula e selo, tira uma foto e introduz o código fornecido pelo cliente. O estado final deve persistir depois de reabrir a app e o cliente pode avaliar a entrega.
- Confirmar que outra conta não vê a morada, o código ou a foto privada do pedido.

Os ficheiros SQL em `supabase/` pertencem ao arquivo original. A app usa o contrato das migrações já aplicadas no Supabase. A pasta contém scripts antigos e não fornece uma instalação completa numa base vazia.

Para assinar a compilação Android de distribuição, configure localmente `android/key.properties` com `storeFile`, `storePassword`, `keyAlias` e `keyPassword`. O caminho relativo de `storeFile` parte da pasta `android`. Com a chave configurada, use `flutter build appbundle`.

## Atualizações nas compilações Android de teste

No Android oficial a partir da versão 1.5.0, o botão **Atualizar** lê o
bucket privado `maisgas-android-releases`. Em dispositivos de teste a
compilação pode usar outro bucket com
`--dart-define=MAIS_GAS_APP_UPDATE_BUCKET=<bucket privado>`. O botão lê
`android.json`, com `versionCode`, `versionName`, `apk` e `sha256`.
Use, por exemplo, o nome `mais-gas-android-v8.apk`.

Publique primeiro o APK com um nome novo e atualize o manifesto só depois de
verificar a descarga. Use o mesmo identificador e a mesma chave de assinatura
da versão anterior e incremente o `versionCode`. A app valida a origem HTTPS, o
SHA-256, o identificador, a versão e a assinatura antes de abrir o instalador
do Android. O utilizador confirma a instalação nesse ecrã. Este fluxo é para
distribuição direta de APKs de teste.


## Cadastro guiado de entregadores

Aplicar a migração `supabase/migrations/20261206000100_driver_application.sql` antes de publicar esta versão. A migração depende das funções existentes `register_driver` e `is_current_profile_active`, e do bucket privado `private-delivery-files`. Não foi aplicada automaticamente em produção.

O registo guarda a intenção de ser entregador nos metadados da conta. Depois da confirmação do email, o login retoma o cadastro. A aprovação continua a ser verificada na tabela drivers. O cadastro recolhe nome, telefone, BI, matrícula, veículo e três imagens de documentos, seguido das instruções de utilização. Os tipos de veículo seguem os valores actualmente aceites pelo backend.

Validar com uma conta nova de cliente e outra de entregador, confirmação de email, reabertura da aplicação, envio de documentos, submissão repetida, cadastro pendente e rejeitado, aprovação administrativa e saída de ambas as contas. Verificar também Sair na web.

## Nova distribuição Android oficial

A partir da versão 1.5.0, o APK oficial usa o identificador
`ao.maisgas.mais_gas.app` e a chave nova do proprietário. Esta primeira
versão instala-se ao lado da edição antiga (1.4.1 ou anterior), sem a
substituir nem importar a sessão local. As contas e encomendas permanecem no
Supabase. A entrada na nova aplicação requer iniciar sessão novamente.

Use `android/key.properties` com a chave oficial e compile com
`flutter build apk --release --target-platform android-arm,android-arm64`.
Guarde a chave e a senha separadamente, fora do repositório. Confirme a
assinatura do APK com `apksigner verify --print-certs` antes de distribuir.
Actualizações futuras devem manter este identificador, o certificado e
um código de versão maior.

Não use o bucket/manifesto de actualização da edição 1.4.1 para esta
primeira instalação. As duas aplicações têm identificadores e chaves
diferentes e usam canais separados. Publique os próximos APKs oficiais
com a mesma chave e um código de versão maior, exclusivamente no bucket
`maisgas-android-releases`. Só publique o manifesto depois de verificar o
SHA-256 e o certificado do ficheiro guardado no bucket. Não envie a chave
ou a senha para o Supabase. A confirmação final da instalação é feita no
telemóvel.

## Recuperação de senha

**Esqueci a senha** abre o formulário web. No Android, o formulário abre no
navegador para o pedido e a abertura do e-mail usarem a mesma sessão do
navegador (PKCE). O Supabase Auth precisa de permitir
`https://maisgas-projeto.vercel.app/` como URL de retorno e enviar o e-mail
do modelo de recuperação. Verifique a configuração de envio e teste com
uma conta fictícia ou uma conta autorizada antes de confiar na entrega.

O ecrã de nova senha só abre para um evento válido `passwordRecovery` com
a sessão correspondente. As mensagens do pedido de recuperação não
distinguem endereços registados de não registados. Nunca peça uma senha
por chat. Se o Google OAuth não estiver configurado, não mostre um botão
que pareça funcional.

## Instalação pelo site

Depois de iniciar sessão no site num navegador Android, o painel inicial
sugere **Instalar +Gás** se o canal oficial tiver um manifesto válido.
Dispensar a sugestão para a versão actual não retira o atalho no menu ☰.
O site lê o mesmo manifesto privado do canal oficial Android: publica-se
primeiro o APK assinado e, só depois de o verificar, substitui-se
`android.json`. Não é preciso alterar o site a cada versão.

O APK só começa a descarregar depois da confirmação e usa uma ligação
temporária de leitura. A instalação e as permissões são confirmadas no
próprio telefone. O atalho não aparece no iPhone, no computador, sem sessão
ou na aplicação Android já instalada.

## Login e registo com Google

O botão aparece apenas quando o provedor Google estiver activo no Supabase
de produção. As credenciais OAuth não vão para o código ou para o APK.

1. No Google Auth Platform, crie um cliente OAuth **Aplicação Web**. Origem
   autorizada: `https://maisgas-projeto.vercel.app`. URI de retorno:
   `https://lnitaxomqdeadhzxduqf.supabase.co/auth/v1/callback`.
2. No Supabase, abra **Authentication → Sign In / Providers → Google**,
   cole o Client ID e Client Secret directamente no painel e active Google.
3. Em **Authentication → URL Configuration**, adicione os dois retornos
   exactos e não use padrões abrangentes:
   - `https://maisgas-projeto.vercel.app/auth/google` (site);
   - `https://maisgas-projeto.vercel.app/app/auth/google` (APK oficial).
4. Se a aplicação Google estiver em **Teste**, adicione apenas os testadores
   autorizados. Para abrir ao público, reveja domínio, branding e política
   de privacidade antes de mudar a publicação no Google.
5. Teste uma conta Google nova e uma conta existente com e-mail verificado,
   e confirme a candidatura de entregador. Google autentica a pessoa; não
   actua como aprovação de entregador e não retira os requisitos de perfil.
   No Android, a assinatura oficial confere o vínculo publicado em
   `/.well-known/assetlinks.json`. Teste também o retorno em telefone real.

Referência: https://supabase.com/docs/guides/auth/social-sign-in/auth-google
