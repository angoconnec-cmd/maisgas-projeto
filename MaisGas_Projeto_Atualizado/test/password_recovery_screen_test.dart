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
      return message;
    }

    expect(await request(reject: false), await request(reject: true));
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
