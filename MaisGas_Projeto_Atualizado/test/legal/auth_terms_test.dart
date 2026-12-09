import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/features/auth/presentation/registration_terms.dart';

void main() {
  testWidgets('authenticated user reads exact terms and must accept to enter', (
    tester,
  ) async {
    const release = TermsRelease(
      version: 'review-1',
      terms: 'Official test terms',
      privacy: 'Official privacy notice',
    );
    final saved = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TermsAccessGate(
          destination: const Text('App aberta'),
          check: () async => saved.isEmpty ? release : null,
          save: (version) async {
            saved.add(version);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('App aberta'), findsNothing);
    final accept = find.widgetWithText(FilledButton, 'Aceitar e continuar');
    expect(tester.widget<FilledButton>(accept).onPressed, isNull);

    await tester.tap(find.text('Termos de Utilização'));
    await tester.pumpAndSettle();
    expect(find.text('Official test terms'), findsOneWidget);
    expect(find.text('Versão review-1'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Li e aceito os Termos de Utilização'));
    await tester.pump();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(saved, ['review-1']);
    expect(find.text('App aberta'), findsOneWidget);
  });
}
