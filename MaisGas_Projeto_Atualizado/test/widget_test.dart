import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_gas/main.dart';
import 'package:mais_gas/features/onboarding/presentation/onboarding_screen.dart';

void main() {
  testWidgets('Splash starts on a clean white screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaisGasApp());
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, Colors.white);
    expect(find.text('A preparar a sua entrega...'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('All onboarding pages preserve navigation and titles', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    expect(find.text('O teu gás, sem complicações.'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('O gás está mais perto do que imaginas.'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Acompanhe em Tempo Real'), findsOneWidget);
    expect(find.text('Começar Agora'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
