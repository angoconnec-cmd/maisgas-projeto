import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/auth/presentation/driver_approval_pending_panel.dart';

void main() {
  testWidgets('shows review steps and checks only when asked', (tester) async {
    var checks = 0;
    await tester.binding.setSurfaceSize(const Size(350, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DriverApprovalPendingPanel(onCheck: () => checks++),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Candidatura enviada'), findsOneWidget);
    expect(find.text('Em análise'), findsOneWidget);
    expect(find.text('Candidatura recebida'), findsOneWidget);
    expect(find.textContaining('depois de ser aprovado'), findsOneWidget);
    expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
    expect(checks, 0);
    await tester.tap(find.text('Verificar aprovação'));
    expect(checks, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'announces feedback, disables repeated checks and respects reduced motion',
    (tester) async {
      var checks = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              size: Size(800, 600),
            ),
            child: Scaffold(
              body: DriverApprovalPendingPanel(
                checking: true,
                feedback: 'Ainda em análise. Tente novamente mais tarde.',
                onCheck: () => checks++,
              ),
            ),
          ),
        ),
      );
      expect(find.text('A consultar o estado…'), findsOneWidget);
      expect(
        find.text('Ainda em análise. Tente novamente mais tarde.'),
        findsOneWidget,
      );
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      expect(checks, 0);
    },
  );
}
