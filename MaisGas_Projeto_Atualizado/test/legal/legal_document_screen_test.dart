import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/legal/presentation/legal_document_screen.dart';

void main() {
  testWidgets('as duas pré-visualizações são rascunhos só de leitura', (
    tester,
  ) async {
    for (final (document, title) in [
      (LegalDocument.terms, 'Termos de Utilização'),
      (LegalDocument.privacy, 'Política de Privacidade'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(home: LegalDocumentScreen(document: document)),
      );
      expect(find.text(title), findsOneWidget);
      expect(find.text('Rascunho para revisão'), findsOneWidget);
      expect(
        find.text('Não é a versão oficial e não pede aceitação.'),
        findsOneWidget,
      );
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    }
  });
}
