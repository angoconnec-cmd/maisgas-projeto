import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/messages/presentation/admin_inbox_screen.dart';

void main() {
  testWidgets('inbox marks a message only after opening it', (tester) async {
    final read = <String>[];
    final created = DateTime.utc(2026, 12, 8, 12);
    await tester.pumpWidget(
      MaterialApp(
        home: AdminInboxScreen(
          watchUser: () => const Stream<String?>.empty(),
          fetch: (_) async => [
            AdminInboxMessage('test-id', 'Mensagem de teste', created, null),
          ],
          markRead: (id) async {
            read.add(id);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mensagem de teste'), findsOneWidget);
    expect(read, isEmpty);
    await tester.tap(find.text('Mensagem de teste'));
    await tester.pumpAndSettle();
    expect(find.text('Mensagem do +Gás'), findsWidgets);
    expect(read, ['test-id']);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lida'), findsOneWidget);
  });

  testWidgets('inbox retries a failed load', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminInboxScreen(
          watchUser: () => const Stream<String?>.empty(),
          fetch: (_) async {
            if (++attempts == 1) throw StateError('offline');
            return [];
          },
          markRead: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Não foi possível carregar as mensagens.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Ainda não recebeste mensagens.'), findsOneWidget);
  });
  testWidgets('logout clears the inbox and closes open message', (
    tester,
  ) async {
    final auth = StreamController<String?>();
    addTearDown(auth.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AdminInboxScreen(
          watchUser: () => auth.stream,
          fetch: (_) async => [
            AdminInboxMessage(
              'id',
              'Mensagem privada',
              DateTime.utc(2026, 12, 8),
              null,
            ),
          ],
          markRead: (_) async {},
        ),
      ),
    );
    auth.add('account-a');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mensagem privada'));
    await tester.pumpAndSettle();
    expect(find.text('Mensagem do +Gás'), findsWidgets);
    auth.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Mensagem privada'), findsNothing);
    expect(find.textContaining('Sessão terminada'), findsOneWidget);
  });
}
