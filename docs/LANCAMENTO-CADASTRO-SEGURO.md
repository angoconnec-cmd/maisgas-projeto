# +Gás | Activar cadastro seguro em produção

Este guia é operacional. Não converte o [rascunho legal](TERMOS-E-PRIVACIDADE-RASCUNHO.md) em termos publicados e não autoriza recolha adicional de documentos.

## Confirmação de endereço por e-mail

Estado verificado em 9/12/2026: a produção aceita cadastro por e-mail com confirmação automática do Supabase (`mailer_autoconfirm=true`). O provedor Google está activo. Não alterar contas existentes nem limpar sessões dos utilizadores para simular um teste.

1. Configurar **Authentication → Emails → SMTP Settings** com um remetente autorizado num domínio gerido pelo +Gás. Configurar SPF/DKIM com o fornecedor; verificar DMARC, TLS, quotas e tratamento de devoluções. Guardar os segredos exclusivamente no painel de produção. O SMTP padrão do Supabase está restrito a endereços da equipa do projecto e não é apropriado para cadastro público.
2. Em ambiente de teste, usar o modelo **Confirm signup** com o código `{{ .Token }}`, sem URL de autenticação clicável, **se** todos os clientes suportados tiverem entrada de código. O código também é temporário e de uso único; o botão de reenviar deve pedir um código novo, respeitar os limites do servidor e explicar como tentar novamente. Se ainda existirem versões Android sem entrada de código, manter um percurso web funcional (testado incluindo entrada em novo dispositivo) ou exigir a actualização antes de trocar o modelo. Não trocar o modelo de recuperação de senha, de convite ou de alteração de e-mail junto com o modelo de cadastro.
3. Fazer o ensaio em ambiente isolado: novo endereço de teste fora da equipa, envio recebido, tentativa de senha antes da confirmação recusada, código recente aceite, código usado/expirado recusado, novo código funciona, conta existente e Google continuam a entrar. Testar recuperação separadamente, em web e Android. Verificar que o Site URL e os Redirect URLs de cada ambiente são exactos e que os cliques não são reescritos pelo SMTP.
4. Em produção, distribuir os clientes compatíveis e preparar reversão. Guardar a configuração actual (sem exportar segredos), activar **Confirm email** e testar com endereço de teste autorizado fora da equipa. Se houver falha de entrega ou incompatibilidade num cadastro legítimo, restaurar configuração anterior, informar a equipa e corrigir antes de reactivar. A aceitação de Termos e a confirmação de e-mail são etapas distintas: aceitar os Termos, por si só, não confirma um e-mail.

## Documentos de entregadores e consentimento

- Nenhum BI ou carta deve ser pedido aos clientes como parte desta alteração. Verificar, com assessoria local, se a compra por menores requer autorização de responsável ou outras condições; não inferir capacidade de celebrar o contrato a partir da ausência de um bloqueio de idade.
- Apenas no fluxo de entregador: data de nascimento (calendário), bloqueio de candidatura abaixo dos 18 anos validado no servidor, BI, carta de condução para carro e carrinha. Uma data declarada não constitui prova de idade; o administrador compara com o BI antes de aprovar. Rever separadamente os requisitos aplicáveis aos demais veículos e ao transporte de GPL.
- Antes de permitir novas recolhas reais: confirmar operador, finalidades/base legal, responsáveis autorizados, prazo de conservação, processo de eliminação, e formalidades da APD para alojamento e acesso fora de Angola. A região verificada do Supabase de produção é `eu-west-3`. Inventariar documentos do fluxo anterior sem descarregar ficheiros reais para ambientes de teste; combinar separadamente revisão, migração ou eliminação autorizada desses dados.
- Em ambiente isolado, usar ficheiros fictícios para provar que cliente comum, outro entregador, utilizador bloqueado e pedido sem sessão não lêem documentos. Confirmar acesso apenas no processo de revisão, com auditoria, sem links públicos. Validar candidatura de menor e o dia exacto em que faz 18, documento em falta, carro/carrinha sem carta, cliente sem data/BI e tentativas pela versão antiga/API. Simular a transição sem interromper entregas em curso.
- Só activar o registo de aceite quando o operador aprovar os Termos e a política final, com versão/data e texto consultável antes do cadastro. O aceite não vem pré-marcado. Registar conta, versão e hora no servidor. No Google, testar também quem inicia pelo botão de login pela primeira vez; a conta não deve aceder à app sem o aceite. Nunca substituir o aviso próprio sobre tratamento de documentos por uma caixa genérica.

## Pausa do banco

A edição gratuita pode pausar após cerca de uma semana com pouca actividade real. Não há uma opção no Free que dê a garantia de não pausar. Para o piloto, acompanhar avisos e reactivar pelo Dashboard quando necessário, sem simular actividade. O plano Pro remove a pausa por inactividade; não activar uma subscrição sem autorização.

- [Supabase: SMTP personalizado](https://supabase.com/docs/guides/auth/auth-smtp)
- [Supabase: modelos de e-mail e prefetch](https://supabase.com/docs/guides/auth/auth-email-templates)
- [Supabase: pausa do projecto](https://supabase.com/docs/guides/platform/free-project-pausing)
- [APD: legalização do tratamento](https://apd.ao/ao/catalogo/formularios-apd/legalizacao-do-tratamento-de-dados/)
