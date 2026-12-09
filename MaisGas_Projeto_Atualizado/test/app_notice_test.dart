import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/shared/widgets/app_notice.dart';

Widget fixture({bool reduceMotion = false}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: reduceMotion,
      accessibleNavigation: reduceMotion,
    ),
    child: child!,
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: Wrap(
          children: [
            TextButton(
              onPressed: () => AppNotice.show(
                context,
                'E-mail ou senha incorrectos.',
                tone: AppNoticeTone.error,
              ),
              child: const Text('Gerar erro'),
            ),
            TextButton(
              onPressed: () => AppNotice.show(
                context,
                'Perfil guardado.',
                tone: AppNoticeTone.success,
              ),
              child: const Text('Gerar sucesso'),
            ),
            TextButton(
              onPressed: () => AppNotice.show(
                context,
                'Confere os dados.',
                tone: AppNoticeTone.warning,
              ),
              child: const Text('Gerar alerta'),
            ),
          ],
        ),
      ),
    ),
  ),
);

void main() {
  const card = ValueKey('app-notice');
  testWidgets('compact login error animates at the top, and can close', (
    tester,
  ) async {
    await tester.pumpWidget(fixture());
    await tester.tap(find.text('Gerar erro'));
    await tester.pumpAndSettle();
    final notice = find.byKey(card);
    expect(notice, findsOneWidget);
    expect(tester.getTopLeft(notice).dy, lessThan(48));
    expect(tester.getSize(notice).width, lessThanOrEqualTo(410));
    expect(find.text('Erro'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(tester.widget<Material>(notice).color, Colors.white);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.byTooltip('Fechar aviso'));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('latest notice replaces previous and times out', (tester) async {
    await tester.pumpWidget(fixture());
    await tester.tap(find.text('Gerar alerta'));
    await tester.pump();
    expect(find.text('Atenção'), findsOneWidget);
    await tester.tap(find.text('Gerar sucesso'));
    await tester.pumpAndSettle();
    expect(find.text('Atenção'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byKey(card), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small screens and reduced motion keep alerts readable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(fixture(reduceMotion: true));
    await tester.tap(find.text('Gerar alerta'));
    await tester.pump();
    expect(find.text('Confere os dados.'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(tester.getSize(find.byKey(card)).width, lessThanOrEqualTo(296));
    await tester.pump(const Duration(seconds: 12));
    expect(find.byKey(card), findsOneWidget);
    await tester.tap(find.byTooltip('Fechar aviso'));
    await tester.pump();
    expect(find.byKey(card), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
