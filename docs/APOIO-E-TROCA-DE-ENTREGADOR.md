# Apoio e troca de entregador no +Gás

## Já disponível

- Menu de conta com **Meu perfil**, **Mensagens da equipa** (recepção),
  **Ajuda** e **Sair**. O cliente tem também **Minhas moradas**.
- Chat e chamada com a outra parte a partir da aceitação do pedido.
- **Ajuda** explica como usar os canais existentes. Não abre uma reclamação
  nem envia mensagens à equipa. Não há troca manual de entregador activa.

## Prioridade antes da abertura ao público

1. Publicar **Termos de utilização** e **Política de privacidade** revistos.
   Confirmar a entidade responsável e o contacto oficial; preencher as regras
   reais de cancelamento, pagamento e reclamação, e explicar os dados do
   perfil, localização e conversas. Guardar a versão e o momento da
   aceitação, se esse fluxo for adoptado.
2. Permitir abrir um pedido de apoio de **Ajuda** ou dos detalhes da
   encomenda, incluindo **Atraso**, **Entregador não compareceu**, **Pedir outro
   entregador** ou **Outro problema**. Ligar a reclamação à encomenda sem
   obrigar a copiar o número; mostrar a referência, estado e resposta da
   equipa dentro da aplicação. Não enviar SMS por defeito.
3. Criar uma fila de apoio no painel: novo, em atendimento e resolvido,
   com permissão por função, registo de mensagens e acções de resolução.

## Troca segura no painel

O cliente pede uma troca; não atribui o pedido directamente. Um administrador
confirma se o primeiro entregador ainda não recolheu a botija e regista o
motivo antes de libertar a encomenda. Depois, envia-a de novo para a fila ou
oferece-a a um entregador elegível, que tem de aceitar.

- Executar a revogação e alteração de estado no servidor, com controlo de
  concorrência e revalidação do estado anterior. Não mudar só o
  `driver_id`; uma troca iniciada duas vezes não pode criar duas entregas.
- Depois da recolha ou se o estado da botija for incerto, tratar a passagem
  com a equipa e não reabrir o pedido automaticamente.
- Retirar ao primeiro entregador o acesso à morada, telefone, GPS e prova de
  entrega; proteger a conversa anterior e criar uma conversa própria para
  a nova atribuição. Rever o PIN e o estado de entrega antes de relançar.
- Mostrar a troca aos participantes e registar no painel quem fez a acção,
  o motivo, os horários e quem passou a aceitar o pedido.
- Validar permissões, cancelamento concorrente, tentativa de troca depois
  da recolha, duas aceitações em simultâneo e perda de acesso da conta antiga
  antes de activar em produção.
