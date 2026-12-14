# Administração +Gás

Página independente em HTML, CSS e JavaScript. Entrada em `admin/index.html` dentro da pasta web do Flutter. O build Flutter copia estes ficheiros para a publicação web, sem alterar scripts/build-web.sh. Na Vercel, abrir `/admin/index.html` para evitar a regra de navegação do Flutter.

## Configuração

`config.js` contém apenas URL e chave publicável do projecto. Nunca colocar service_role, chaves secretas ou palavras-passe neste ficheiro. A sessão fica em sessionStorage, separada da aplicação Flutter.

O utilizador precisa de uma conta Supabase Auth e de autorização já atribuída em `public.app_admins`. A interface valida `is_app_admin`, e o backend aplica as permissões. Atribuir acesso administrativo apenas por um processo administrativo autorizado.

Aplicar `supabase/migrations/20261206000200_admin_dashboard.sql` antes de activar edição de catálogo e aprovação de entregadores. A migração está preparada e não foi aplicada em produção. Contém funções SECURITY DEFINER com search_path fixo e verificação explícita de administrador e conta activa. Requer o esquema existente inspeccionado de products, zones, drivers e as funções is_app_admin e is_current_profile_active.

## Funcionalidades

- Indicadores com contagens exactas do Supabase. Online exige aprovação e presença nos últimos 90 segundos.
- Entregadores, filtros de aprovação, consulta privada de documentos por links de 60 segundos, aprovação e rejeição fundamentada.
- Pedidos paginados com filtro, pesquisa por ID e consulta dos detalhes.
- Contas, pesquisa por nome e bloqueio/desbloqueio pela função admin_manage_user existente.
- Criação e edição de produtos, preços, zonas e taxas de entrega. A disponibilidade calculada da zona é apresentada para consulta.
- Exportação CSV da página visível, com protecção contra fórmulas de folha de cálculo.
- Sessão administrativa, saída e limpeza da interface.

## Verificação

Testado em Chromium com respostas de API simuladas para recusa de acesso, login, listagem, escape de conteúdo, edição por RPC, saída e adaptação a ecrã móvel. As respostas de teste ficam fora do código distribuído. A aplicação usa sempre o Supabase configurado.

A validação com uma conta administrativa real e gravações no banco fica pendente da aplicação da migração. Pedidos são consultados neste painel. Reembolsos, distribuição manual de pedidos, pagamentos e auditoria de acções requerem implementação adicional no backend.

Para executar localmente, servir a pasta web por HTTP local, por exemplo `python -m http.server 8090 --directory MaisGas_Projeto_Atualizado/web`, e abrir `http://localhost:8090/admin/index.html`.

SDK Supabase JS 2.49.8 distribuído localmente em vendor, com licença incluída.
