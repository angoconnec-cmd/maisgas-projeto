import 'package:flutter/material.dart';

enum LegalDocument { terms, privacy }

typedef _LegalSection = ({String title, String body});

const _terms = <_LegalSection>[
  (
    title: 'Serviço e operador',
    body: 'O +Gás permite encomendar botijas e acompanhar a entrega. A entidade responsável, o NIF, a morada, o contacto oficial e a identificação de quem vende, entrega e factura precisam de confirmação.',
  ),
  (
    title: 'Conta e utilização',
    body: 'Protege a tua senha e o código de entrega. Não uses a plataforma para fraude, assédio ou divulgação indevida de dados. A candidatura a entregador não constitui aprovação para trabalhar.',
  ),
  (
    title: 'Encomendas e pagamento',
    body: 'Confere o produto, a quantidade, a morada, o total em Kz, a taxa de entrega e a forma de pagamento antes de confirmar. As regras de cancelamento, devolução, reembolso, comprovativos e eventual troca de botija ainda precisam de aprovação.',
  ),
  (
    title: 'Entrega, apoio e reclamações',
    body: 'Usa o chat ou a chamada para coordenar o pedido, sem partilhar senhas ou códigos. Confirma a entrega só depois de a receber. O canal oficial de apoio, o horário e o procedimento de reclamação ainda precisam de confirmação. O rascunho não limita os direitos legais do consumidor.',
  ),
];

const _privacy = <_LegalSection>[
  (
    title: 'Entidade responsável',
    body: 'O nome da entidade responsável, a morada e o contacto de privacidade ainda precisam de confirmação.',
  ),
  (
    title: 'Conta, pedidos e fotografias',
    body: 'Nome, e-mail, telefone, foto de perfil, registos de acesso e dados de conta servem para identificar e apoiar o utilizador. A morada, as referências e a foto de entrega, quando recolhida, servem para cumprir ou comprovar a encomenda. O acesso deve limitar-se às pessoas que precisam dos dados para o pedido ou suporte.',
  ),
  (
    title: 'Localização',
    body: 'A localização do cliente pode centrar o mapa quando a funcionalidade está activa. A do entregador pode servir para gerir a disponibilidade e acompanhar uma entrega. O uso em segundo plano, a visibilidade, a duração e os efeitos de recusar a permissão devem corresponder ao funcionamento verificado na versão publicada.',
  ),
  (
    title: 'Telefone, chat e apoio',
    body: 'O cliente e o entregador vinculados podem usar a conversa ou a chamada quando o pedido o permitir. A revisão administrativa de conversas deve limitar-se a casos justificados e ficar registada. As mensagens de apoio e o estado de leitura podem ser tratados para acompanhar o pedido ou a conta.',
  ),
  (
    title: 'Documentos de entregador',
    body: 'Os documentos pedidos na candidatura destinam-se à avaliação por pessoal autorizado. Não devem ser expostos a clientes nem recolhidos além do necessário.',
  ),
  (
    title: 'Fornecedores, conservação e direitos',
    body: 'As entidades que recebem dados, os locais de alojamento, os prazos de conservação e os procedimentos de eliminação estão por validar. O texto final indicará um canal para acesso, rectificação e outros direitos aplicáveis, bem como a possibilidade de contactar a Agência de Protecção de Dados.',
  ),
];

/// Shows published documents only when a server release is available.
class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({
    required this.document,
    this.publishedVersion,
    this.publishedContent,
    super.key,
  });

  final LegalDocument document;
  final String? publishedVersion;
  final String? publishedContent;

  @override
  Widget build(BuildContext context) {
    final isTerms = document == LegalDocument.terms;
    final title = isTerms ? 'Termos de Utilização' : 'Política de Privacidade';
    final sections = isTerms ? _terms : _privacy;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                if (publishedVersion != null && publishedContent != null) ...[
                  Text(
                    'Versão ${publishedVersion!}',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    publishedContent!,
                    style: theme.textTheme.bodyLarge,
                  ),
                ] else ...[
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rascunho para revisão',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Não é a versão oficial e não pede aceitação.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  for (final section in sections) ...[
                    const SizedBox(height: 24),
                    Text(
                      section.title,
                      style: theme.textTheme.titleMedium,
                      semanticsLabel: section.title,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      section.body,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
