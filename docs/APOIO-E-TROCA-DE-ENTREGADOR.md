# Apoio e troca de entregador no +Gás

## O que este lançamento acrescenta

- Em **Ajuda → Falar com a equipa +Gás**, o utilizador abre um pedido de apoio,
  vê o estado e pode receber e responder a mensagens dentro da app.
- Em **Pedidos → Acompanhar pedido → Pedir ajuda**, a encomenda é associada
  automaticamente. O cliente pode **Pedir outro entregador**, o que encaminha
  o caso à equipa, mas não muda por si só o estado da encomenda.
- A equipa acompanha os pedidos de apoio no painel, responde e marca a
  resolução. Não há SMS nem envio de mensagens em massa.
- No menu, **Termos de Utilização** e **Política de Privacidade** são
  rascunhos para revisão. Não recolhem aceitação nesta versão. Não se deve
  abrir o serviço ao público sem validar a identificação do operador, os
  contactos e as regras descritas nos documentos.

## Troca segura no painel

O cliente pede uma troca; não atribui o pedido directamente. Um administrador
confirma que o primeiro entregador ainda não recolheu a botija e regista o
motivo antes de devolver a encomenda à procura. A app apresenta-a nas
ofertas normais, e outro entregador elegível tem de a aceitar. Esta versão
não inclui a escolha manual de uma pessoa específica.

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


## Validação e operação

- Instalar primeiro as migrações de apoio e de reatribuição num ambiente de
  teste e validar com utilizadores fictícios de cliente, entregador e admin.
  Confirmar separação das conversas de apoio e das conversas de entrega.
- Validar a troca apenas antes de se iniciar a compra/recolha e com
  confirmação explícita de que não houve recolha. Uma resposta ao cliente
  não deve prometer uma hora nem declarar uma troca antes de outro
  entregador aceitar.
- Depois de validar web e painel, assinar um APK com a mesma chave Android
  oficial. A instalação é confirmada no telefone, pelo botão **Actualizar**.
