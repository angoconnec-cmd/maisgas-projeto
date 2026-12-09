# Contacto entre cliente e entregador

- Depois da aceitação, o cliente e o entregador atribuído têm **Mensagens** e, quando o contacto está disponível, **Ligar**. A chamada é encaminhada para a aplicação de telefone do dispositivo; não há chamada interna, SMS, WhatsApp, gravação ou transcrição no +Gás.
- As mensagens de texto ficam ligadas ao pedido e ao par de participantes no momento do envio. Só o par vê o seu histórico. Depois de fechar o pedido, não é possível escrever nem obter o número ou a fotografia a partir da conversa.
- No painel, **Pedidos → Ver detalhes → Histórico da conversa do pedido** só fica disponível para administradores activos. Exige motivo, permite leitura e regista a consulta em `admin_audit_logs`. Esta vista não permite enviar mensagens.
- **Meu perfil** permite guardar nome, telefone e uma fotografia. A fotografia fica em armazenamento privado; o app reduz o tamanho e remove metadados antes do envio. O formato do telefone é validado, não a titularidade.
- Após a activação da obrigatoriedade, contas antigas completam o perfil antes de criar ou aceitar novos pedidos. Podem concluir entregas que já lhes estavam atribuídas. A edição do perfil está acessível na web para contas que ainda usam um APK anterior.

## Publicação

1. Aplicar a migração `order_conversations` e depois `contact_profiles`.
2. Publicar e verificar o frontend com edição de perfil e contacto no pedido.
3. Aplicar `contact_profile_gates` para tornar a regra obrigatória no servidor, sem depender da versão do frontend. Não aplicar este passo antes do passo 2.

Para testar sem aceder a pedidos reais, executar os testes Flutter e os runners de `supabase/tests` com PGlite numa base efémera. O teste administrativo usa uma API simulada e verifica motivo, paginação e renderização das mensagens como texto.
