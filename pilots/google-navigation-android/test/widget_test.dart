import 'package:flutter_test/flutter_test.dart';
import 'package:navpilot/main.dart';
import 'package:navpilot/pilot_policy.dart';

void main() {
  test('one route per pilot session, without retry', () {
    final gate = PilotRequestGate();
    expect(gate.reserve(), isTrue);
    expect(gate.used, isTrue);
    expect(gate.reserve(), isFalse);
  });

  test('restrict pilot to Moçâmedes and format only real estimates', () {
    expect(isPilotOrigin(-15.1961, 12.1522), isTrue);
    expect(isPilotOrigin(-8.84, 13.23), isFalse);
    expect(isPilotOrigin(double.nan, 12.15), isFalse);
    expect(remainingTimeLabel(double.nan), isNull);
    expect(remainingTimeLabel(-1), isNull);
    expect(remainingTimeLabel(78), '2 min');
    expect(remainingDistanceLabel(2400), '2,4 km');
  });

  testWidgets('no Google entry point without a native key', (tester) async {
    await tester.pumpWidget(PilotApp(configured: Future.value(false)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Piloto bloqueado'), findsOneWidget);
    expect(find.text('Abrir teste do Google'), findsNothing);
  });

  testWidgets('configured pilot explains data use before opening SDK', (
    tester,
  ) async {
    await tester.pumpWidget(PilotApp(configured: Future.value(true)));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('posição GPS será partilhada com o Google'),
      findsOneWidget,
    );
    expect(find.text('Abrir teste do Google'), findsOneWidget);
  });
}
