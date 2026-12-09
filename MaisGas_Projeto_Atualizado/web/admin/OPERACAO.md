# Central operacional do +Gás

A administração continua a ser uma aplicação HTML no endereço `/admin/index.html`. O cliente e o entregador abrem **Mensagens do +Gás** no topo dos respectivos ecrãs iniciais. Não há SMS, envio em massa, reatribuição manual nem estornos.

## Dados apresentados

- O dia operacional segue a hora de Angola (`Africa/Luanda`). **Clientes activos** conta clientes que iniciaram sessão hoje, não utilizadores ligados neste momento. **Em curso** conta a carteira ainda por concluir.
- O alerta de atraso usa 90 minutos desde a aceitação (ou desde a criação se a aceitação não tiver data), apenas para encomendas atribuídas e ainda em curso. Trata-se de um critério operacional inicial, não de um prazo prometido ao cliente.
- A linha do tempo importa apenas datas antigas guardadas na fonte (criação, aceitação, entrega), e regista novas alterações daqui em diante. Não inventa horas antigas de saída ou cancelamento.

## Consultar uma conversa de pedido

Em **Pedidos → Ver detalhes → Histórico da conversa do pedido**, introduza o motivo da consulta para investigar uma ocorrência concreta. A consulta é só de leitura, fica registada no servidor e pode carregar mensagens anteriores do mesmo pedido. O painel não apresenta uma caixa global nem permite responder ou exportar a conversa.

## Base de dados e pré-visualização

1. Usar um projecto Supabase separado com o esquema-base revisto, utilizadores sintéticos e documentos fictícios. Não restaurar dados de clientes para um projecto de teste.
2. Rever o histórico e as assinaturas das funções antes de aplicar a migração. O painel anterior exige `20261206000200_admin_dashboard.sql`; se as funções equivalentes já tiverem sido instaladas fora do histórico, reconciliar o histórico em vez de reaplicar às cegas.
3. A migração `20261208230046_admin_operations.sql` acrescenta `admin_audit_logs`, `admin_messages` e `admin_order_events`, com RLS, acesso via RPCs autorizadas, trilho das mutações e registo de eventos. Inclui verificação de administrador activo, e os destinatários só podem consultar ou marcar as suas mensagens.
   A interface antiga não envia motivo no bloqueio/desbloqueio; alinhar a janela de migração com a entrada da interface nova antes de promover para produção.
4. Configurar `MAISGAS_STAGING_SUPABASE_URL` e `MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY` no ambiente **Preview** da Vercel para esta branch. O script usa os mesmos valores para Flutter e HTML, e recusa a URL de produção. Nunca configurar uma chave secreta no frontend. Para build local isolado, usar também `MAISGAS_ISOLATED_PREVIEW=1`. Não servir o admin fonte com a configuração normal para testes com dados fictícios.
5. Confirmar que a conta comum não abre o painel e não executa RPCs administrativas. Com contas sintéticas, aprovar candidatura completa, rejeitar outra com motivo, bloquear e desbloquear com motivo e confirmar o histórico, enviar mensagem a um destinatário e verificar que outro não a vê. Abrir a mensagem como destinatário e verificar que o painel passa de **Enviada** para **Lida**. Verificar catálogo, fila e relógio de Angola. Só depois avaliar publicação e migração em produção.

O guard de build pode ser validado com `bash tests/admin-preview-build.sh` na raiz. Os testes Flutter ficam na pasta `test/` do projecto.
