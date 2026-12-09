import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/shared/widgets/account_menu.dart';

void main() {
  Widget app({required bool isDriver, VoidCallback? onProfile}) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(leading: const AccountMenuButton()),
      drawer: AccountMenu(
        isDriver: isDriver,
        onProfile: onProfile ?? () {},
        onInbox: () {},
        onAddresses: isDriver ? null : () {},
      ),
    ),
  );

  testWidgets('customer opens profile from the drawer and closes it', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(app(isDriver: false, onProfile: () => opened++));
    await tester.tap(find.byTooltip('Abrir menu'));
    await tester.pumpAndSettle();
    expect(find.text('Conta de cliente'), findsOneWidget);
    expect(find.text('Minhas moradas'), findsOneWidget);
    expect(find.text('Mensagens da equipa'), findsOneWidget);
    await tester.tap(find.text('Meu perfil'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.text('Meu perfil'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('driver menu opens help without customer-only actions', (
    tester,
  ) async {
    await tester.pumpWidget(app(isDriver: true));
    await tester.tap(find.byTooltip('Abrir menu'));
    await tester.pumpAndSettle();
    expect(find.text('Conta de entregador'), findsOneWidget);
    expect(find.text('Minhas moradas'), findsNothing);
    await tester.tap(find.text('Ajuda'));
    await tester.pumpAndSettle();
    expect(find.text('Como podemos ajudar?'), findsOneWidget);
    expect(find.text('Contactar o cliente'), findsOneWidget);
    expect(find.text('Falar com a equipa +Gás'), findsOneWidget);
    expect(find.text('A entrega está atrasada?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legal entries are labelled drafts and open separately', (
    tester,
  ) async {
    await tester.pumpWidget(app(isDriver: false));
    await tester.tap(find.byTooltip('Abrir menu'));
    await tester.pumpAndSettle();

    final terms = find.text('Termos de Utilização');
    await tester.ensureVisible(terms);
    await tester.tap(terms);
    await tester.pumpAndSettle();

    expect(find.text('Rascunho para revisão'), findsWidgets);
    expect(find.text('Meu perfil'), findsNothing);
    expect(find.text('Termos de Utilização'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
