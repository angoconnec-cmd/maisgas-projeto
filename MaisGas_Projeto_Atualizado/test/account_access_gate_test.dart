import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/auth/presentation/account_access_gate.dart';

void main() {
  testWidgets(
    'open app is removed on suspension; appeal works without app routes',
    (tester) async {
      final changes = StreamController<String?>.broadcast();
      addTearDown(changes.close);
      String? user = 'account-1';
      var access = <String, dynamic>{'state': 'active'};
      var fail = false;
      final sent = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => AccountAccessGate(
            currentUserId: () => user,
            userChanges: changes.stream,
            loadAccess: () async {
              if (fail) throw StateError('offline');
              return access;
            },
            signOut: () async {
              user = null;
              changes.add(null);
            },
            sendAppeal: (body) async {
              sent.add(body);
              access = {
                ...access,
                'appeal': {'status': 'open', 'messages': []},
              };
            },
            child: child!,
          ),
          home: const Scaffold(body: Text('Página privada')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Página privada'), findsOneWidget);

      // The browser is already visible but inactive before suspension.
      // Only the periodic check can see the later block.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      access = {
        'state': 'suspended',
        'category': 'terms',
        'reason': 'Motivo público de teste',
      };
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.text('Página privada', skipOffstage: false), findsNothing);
      expect(find.text('A tua conta foi suspensa'), findsOneWidget);
      expect(find.text('Motivo público de teste'), findsOneWidget);
      await tester.tap(find.text('Ver como contestar'));
      await tester.pumpAndSettle();
      expect(find.text('Como pedir uma revisão'), findsOneWidget);
      await tester.ensureVisible(find.text('Contestar suspensão'));
      await tester.tap(find.text('Contestar suspensão'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '  Peço a revisão da decisão.  ',
      );
      final send = find.text('Enviar contestação');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, ['Peço a revisão da decisão.']);
      expect(find.text('Contestação recebida'), findsOneWidget);

      fail = true;
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.text('A tua conta foi suspensa'), findsOneWidget);
      expect(find.text('Página privada', skipOffstage: false), findsNothing);

      fail = false;
      access = {'state': 'active'};
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.text('A tua conta foi suspensa'), findsNothing);
      expect(find.text('Página privada'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
