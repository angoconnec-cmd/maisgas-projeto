import 'package:flutter/material.dart';

import '../../features/android_install/android_install_offer.dart';
import '../../features/auth/presentation/registration_terms.dart';
import '../../features/legal/presentation/legal_document_screen.dart';
import '../../features/support/presentation/support_screen.dart';
import 'logout_button.dart';

class AccountMenuButton extends StatelessWidget {
  const AccountMenuButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Abrir menu',
    icon: const Icon(Icons.menu_rounded),
    onPressed: () => Scaffold.of(context).openDrawer(),
  );
}

class AccountMenu extends StatelessWidget {
  const AccountMenu({
    super.key,
    required this.isDriver,
    required this.onProfile,
    required this.onInbox,
    this.onAddresses,
  });

  final bool isDriver;
  final VoidCallback onProfile;
  final VoidCallback onInbox;
  final VoidCallback? onAddresses;

  void _select(BuildContext context, VoidCallback action) {
    Scaffold.of(context).closeDrawer();
    action();
  }

  void _openLegal(BuildContext context, LegalDocument document) {
    final navigator = Navigator.of(context);
    _select(context, () {
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ReleaseLegalDocumentScreen(document: document),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Drawer(
      semanticLabel: 'Menu do +Gás',
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('+Gás', style: theme.textTheme.headlineSmall),
                        Text(
                          isDriver ? 'Conta de entregador' : 'Conta de cliente',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar menu',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: Scaffold.of(context).closeDrawer,
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: const Text('Meu perfil'),
              subtitle: const Text('Nome, telefone e fotografia'),
              onTap: () => _select(context, onProfile),
            ),
            if (onAddresses case final openAddresses?)
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: const Text('Minhas moradas'),
                onTap: () => _select(context, openAddresses),
              ),
            ListTile(
              leading: const Icon(Icons.mail_outline_rounded),
              title: const Text('Mensagens da equipa'),
              subtitle: const Text('Consultar mensagens recebidas'),
              onTap: () => _select(context, onInbox),
            ),
            ListTile(
              leading: const Icon(Icons.help_outline_rounded),
              title: const Text('Ajuda'),
              onTap: () {
                final navigator = Navigator.of(context);
                _select(context, () {
                  navigator.push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => AccountHelpScreen(isDriver: isDriver),
                    ),
                  );
                });
              },
            ),
            if (AndroidInstallOffer.availableOnDevice)
              ListTile(
                leading: const Icon(Icons.install_mobile_outlined),
                title: const Text('Instalar +Gás'),
                onTap: () {
                  final navigator = Navigator.of(context);
                  _select(context, () {
                    navigator.push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Instalar +Gás')),
                          body: ListView(
                            padding: const EdgeInsets.all(20),
                            children: const [
                              AndroidInstallOffer(alwaysShow: true),
                            ],
                          ),
                        ),
                      ),
                    );
                  });
                },
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Termos de Utilização'),
              subtitle: const Text('Consultar documento'),
              onTap: () => _openLegal(context, LegalDocument.terms),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Política de Privacidade'),
              subtitle: const Text('Consultar documento'),
              onTap: () => _openLegal(context, LegalDocument.privacy),
            ),
            const Divider(),
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: EdgeInsetsDirectional.only(start: 10),
                child: LogoutButton(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AccountHelpScreen extends StatelessWidget {
  const AccountHelpScreen({super.key, required this.isDriver});

  final bool isDriver;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ajuda')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Como podemos ajudar?',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.chat_bubble_outline_rounded),
            title: Text(
              isDriver ? 'Contactar o cliente' : 'Contactar o entregador',
            ),
            subtitle: Text(
              isDriver
                  ? 'Depois de aceitares o pedido, abre a entrega para usar Mensagens ou Ligar.'
                  : 'Em Pedidos, abre a encomenda. Depois de um entregador aceitar, podes usar Mensagens ou Ligar.',
            ),
          ),
        ),
        if (!isDriver)
          const Card(
            child: ListTile(
              leading: Icon(Icons.schedule_rounded),
              title: Text('A entrega está atrasada?'),
              subtitle: Text(
                'Abre a encomenda e toca em Pedir ajuda. Se já tiver entregador, podes pedir à equipa que avalie uma troca.',
              ),
            ),
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.support_agent_outlined),
            title: const Text('Falar com a equipa +Gás'),
            subtitle: const Text(
              'Abre um pedido de apoio ou acompanha a resposta da equipa.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(builder: (_) => const SupportScreen()),
            ),
          ),
        ),
      ],
    ),
  );
}
