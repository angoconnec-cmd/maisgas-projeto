# +Gás · Piloto de navegação Google para Android

Aplicação de teste separada, sem Supabase, contas ou encomendas. Instala lado a
lado com o +Gás oficial: pacote `ao.maisgas.mais_gas.navpilot` (o oficial termina
em `.app`). Não publicar este APK no canal Android do +Gás nem substituir
`android.json`. Destino fixo de teste no centro de Moçâmedes, modo carro.
O piloto usa o GPS só depois de tocar em **Abrir teste do Google**. A origem
precisa de estar na área de Moçâmedes e a rota só é pedida por acção explícita.
Não se usa o modo mota: a cobertura oficial em Angola indica rotas de carro,
mas não rotas dedicadas de duas rodas.

## Preparar o Google Cloud antes de colocar qualquer chave no APK

1. Usar um projecto Google Cloud dedicado ao piloto, separado do login Google.
   Faturação activa é exigida pelo Google. Não associar uma conta de faturação
   sem aprovação do proprietário. Ver [configuração do SDK][setup].
2. Activar **Navigation SDK** e **Maps SDK for Android**, limitando a chave
   a essas APIs. Em **Restrições da aplicação → Apps Android**, indicar
   o pacote `ao.maisgas.mais_gas.navpilot` e o **SHA-1 do certificado que
   assina o APK piloto**. Verificar com `apksigner verify --print-certs`.
   Se houver outro certificado de desenvolvimento, usar uma chave separada.
3. Em **Google Maps Platform → Quotas**, confirmar que o limite diário de
   destinos/Navigation Request ficou em **10 por dia** no projecto do piloto
   antes de distribuir o APK. Se o limite não puder ser aplicado ou verificado,
   não distribuir a variante habilitada. A guarda local de uma rota por sessão
   não é um limite de faturação. Alerta de orçamento é aviso, não bloqueio.
   Rever também o uso agregado no perfil de faturação. Ver [cobrança e quotas][billing].
4. Guardar a chave de modo privado e fornecê-la ao processo de compilação pela
   variável de ambiente `MAISGAS_PILOT_NAV_KEY`. Não colocá-la no Git,
   em capturas ou em mensagens. Sem a variável, o APK fica bloqueado e não
   abre o SDK nem pede GPS. A restrição Android é essencial porque uma chave
   incluída num APK pode ser extraída.
5. Antes de compilar com chave, colocar os ficheiros oficiais **NOTICE.txt** e
   **LICENSES.txt** da distribuição do Navigation SDK Android 8.1.0 em
   `android/app/src/main/assets/google_navigation/`. O menu **Licenças**
   inclui esses avisos. Ver [instruções do Google][notices].
6. O teste inicial é de sete dias e dois telemóveis. No fim, desactivar a chave
   do piloto, salvo aprovação explícita para continuar.

## Compilar e testar

Flutter 3.44+, Android 7+ (API 24), compileSdk 36, Play Services, JDK 17+.
Este projecto usa AGP 9 e o SDK 8.1 por meio do [plugin oficial][plugin].

```bash
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm,android-arm64
```

Assinar o APK **com o certificado cujo SHA-1 foi configurado para o piloto**
e verificar assinatura e ID antes de instalar. Manter ficheiros de assinatura
fora do repositório. Não misturar APK habilitado com os APK de demonstração.

### Validação no terreno

- Num Android autorizado e com o carro parado, abre **+Gás · Piloto**,
  lê a explicação sobre o GPS e confirma o diálogo oficial do Google.
- Em Moçâmedes, aguarda **GPS pronto**, toca uma vez em **Calcular rota
  de teste** e confirma a linha da rota, a próxima curva e a estimativa
  em minutos. Depois de arrancar em segurança, confirma que o mapa segue
  a posição e que o ETA acompanha o movimento. Usa um passageiro/segundo
  testador para olhar para o ecrã e registar resultados.
- Confirma que recusar GPS ou termos não inicia a rota; sem rede ou com
  limite esgotado, não se inventa ETA e não se repete a chamada.
- Sai do ecrã, reinicia o app e verifica que não há navegação velha activa.
- Verifica a contagem de destinos no Google Cloud. Não subir o cap para
  corrigir falta de cobertura.
- Só depois disto considerar a integração no fluxo de entregas reais.
  O cliente mantém o mapa do +Gás nesta fase: não se enviam moradas
  de clientes, identificadores ou dados de encomendas para este piloto.

[setup]: https://developers.google.com/maps/documentation/navigation/android-sdk/get-api-key
[billing]: https://developers.google.com/maps/documentation/navigation/android-sdk/pricing
[plugin]: https://pub.dev/packages/google_navigation_flutter/versions/0.13.0

[notices]: https://developers.google.com/maps/documentation/navigation/android-sdk/android-studio-setup#include_the_required_attributions_in_your_app
