import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/auth/presentation/login_screen.dart';
import 'package:mais_gas/features/auth/presentation/password_recovery_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'email sign-in errors stay useful without exposing provider details',
    () {
      final message = loginErrorMessage(
        const AuthException(
          'Invalid login credentials',
          statusCode: '400',
          code: 'invalid_credentials',
        ),
      );
      expect(message, contains('recupere a senha'));
      expect(message, isNot(contains('AuthException')));
      expect(message, isNot(contains('400')));
      expect(
        loginErrorMessage(
          const AuthException('Unknown', code: 'user_not_found'),
        ),
        message,
      );
    },
  );

  testWidgets('recovery responses do not distinguish accounts', (tester) async {
    Future<String?> request({required bool reject}) async {
      String? seen;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(reject),
          home: PasswordRecoveryRequestScreen(
            initialEmail: '  teste@example.invalid ',
            sendRecovery: (address) async {
              seen = address;
              if (reject) throw const AuthException('Mail provider refused');
            },
          ),
        ),
      );
      await tester.tap(find.text('Pedir ligação de recuperação'));
      await tester.pumpAndSettle();
      expect(seen, 'teste@example.invalid');
      final message = tester
          .widget<Text>(find.byKey(const Key('recovery-confirmation')))
          .data;
      expect(find.textContaining('Mail provider'), findsNothing);
      expect(find.text('Verifique o seu e-mail'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      return message;
    }

    expect(await request(reject: false), await request(reject: true));
  });

  testWidgets('guides recovery on a phone and resends only after cooldown', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final requests = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordRecoveryRequestScreen(
          initialEmail: 'teste@example.invalid',
          sendRecovery: (email) async {
            requests.add(email);
          },
        ),
      ),
    );
    await tester.tap(find.text('Pedir ligação de recuperação'));
    await tester.pumpAndSettle();
    expect(requests, ['teste@example.invalid']);
    expect(find.text('Verifique o seu e-mail'), findsOneWidget);
    expect(find.textContaining('caixa de entrada'), findsOneWidget);
    expect(find.textContaining('Spam'), findsOneWidget);
    expect(
      find.textContaining('ligação mais recente no mesmo navegador'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final resend = find.widgetWithText(OutlinedButton, 'Pedir nova ligação');
    expect(tester.widget<OutlinedButton>(resend).onPressed, isNull);
    await tester.pump(const Duration(minutes: 1));
    await tester.drag(find.byType(ListView), const Offset(0, -380));
    await tester.pumpAndSettle();
    await tester.tap(resend);
    await tester.pumpAndSettle();
    expect(requests, ['teste@example.invalid', 'teste@example.invalid']);
    expect(tester.widget<OutlinedButton>(resend).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lets user fix the e-mail and honours reduced motion', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final requests = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            disableAnimations: true,
            size: Size(1024, 900),
          ),
          child: PasswordRecoveryRequestScreen(
            initialEmail: 'typo@example.invalid',
            sendRecovery: (email) async {
              requests.add(email);
            },
          ),
        ),
      ),
    );
    expect(
      tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration,
      Duration.zero,
    );
    final requestButton = find.text('Pedir ligação de recuperação');
    await tester.tap(requestButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alterar e-mail'));
    await tester.pumpAndSettle();

    final emailField = find.byType(TextField);
    expect(
      tester.widget<TextField>(emailField).controller!.text,
      'typo@example.invalid',
    );
    await tester.tap(requestButton);
    await tester.pumpAndSettle();
    expect(requests, ['typo@example.invalid']);
    await tester.tap(find.text('Alterar e-mail'));
    await tester.pumpAndSettle();
    await tester.enterText(emailField, 'correcto@example.invalid');
    await tester.tap(requestButton);
    await tester.pumpAndSettle();
    expect(requests, ['typo@example.invalid', 'correcto@example.invalid']);
    expect(find.text('correcto@example.invalid'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reset validates confirmation and rejects a lost session', (
    tester,
  ) async {
    var active = true;
    final posted = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordResetScreen(
          recoveryUserId: 'fake-user-id',
          isRecoverySession: (id) => active && id == 'fake-user-id',
          updatePassword: (p) async {
            posted.add(p);
          },
          onFinished: () async {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'example-password');
    await tester.enterText(find.byType(TextField).last, 'mismatch');
    await tester.tap(find.text('Guardar nova senha'));
    await tester.pumpAndSettle();
    expect(posted, isEmpty);

    await tester.enterText(find.byType(TextField).last, 'example-password');
    active = false;
    await tester.tap(find.text('Guardar nova senha'));
    await tester.pumpAndSettle();
    expect(find.textContaining('já não está activa'), findsOneWidget);
    expect(posted, isEmpty);

    active = true;
    await tester.tap(find.text('Guardar nova senha'));
    await tester.pumpAndSettle();
    expect(posted, ['example-password']);
    expect(find.textContaining('Senha alterada'), findsOneWidget);
  });
}
