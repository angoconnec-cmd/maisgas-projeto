import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/shared/widgets/motion.dart';

void main() {
  test('Agrupa valores em kwanzas', () {
    expect(kwanzas(7500), '7.500 Kz');
  });
  testWidgets(
    'Confirmação permite toque e deslize, ignora cancelamento e processamento',
    (t) async {
      int calls = 0;
      Future<void> show(bool busy) => t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: SlideConfirm(
                label: 'Confirmar pedido',
                busy: busy,
                confirm: () => calls++,
              ),
            ),
          ),
        ),
      );
      await show(false);
      final button = find.byType(FilledButton);
      await t.tap(button);
      expect(calls, 1);
      final left = t.getTopLeft(button) + const Offset(5, 18);
      await t.dragFrom(left, const Offset(60, 0));
      expect(calls, 1);
      await t.dragFrom(left, const Offset(250, 0));
      expect(calls, 2);
      await show(true);
      await t.tap(button);
      await t.dragFrom(left, const Offset(250, 0));
      expect(calls, 2);
    },
  );
  testWidgets('Código aceita colagem e correção e limita o número de dígitos', (
    t,
  ) async {
    final c = TextEditingController();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeField(controller: c, length: 4, label: 'Código'),
        ),
      ),
    );
    await t.enterText(find.byType(TextField), '12z345');
    await t.pumpAndSettle();
    expect(c.text, '1234');
    await t.enterText(find.byType(TextField), '123');
    await t.pumpAndSettle();
    expect(c.text, '123');
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
