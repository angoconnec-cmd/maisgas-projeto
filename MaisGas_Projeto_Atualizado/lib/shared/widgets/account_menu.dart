import 'package:flutter/material.dart';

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
                'Consulta o estado em Pedidos. Se já tiver entregador, combina com ele uma previsão de chegada. Ainda não é possível solicitar a troca na app.',
              ),
            ),
          ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.mail_outline_rounded),
            title: Text('Apoio da equipa +Gás'),
            subtitle: Text(
              'As mensagens enviadas pela equipa aparecem no menu. As respostas à equipa e os pedidos de apoio ainda não estão disponíveis nesta área.',
            ),
          ),
        ),
      ],
    ),
  );
}
