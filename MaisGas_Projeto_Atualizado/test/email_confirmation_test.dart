import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/features/auth/presentation/email_confirmation_screen.dart';
import '../lib/features/auth/presentation/login_screen.dart';

void main() {
  test('callback detects an expired link without showing input', () {
    expect(
      hasRejectedAuthLink(
        Uri.parse('https://app.test/#error_code=otp_expired'),
      ),
      isTrue,
    );
    expect(
      hasRejectedAuthLink(
        Uri.parse('https://app.test/?error_code=flow_state_expired'),
      ),
      isTrue,
    );
    expect(
      hasRejectedAuthLink(
        Uri.parse('https://app.test/?error_description=otp_expired'),
      ),
      isFalse,
    );
  });

  test('confirmation errors are safe and distinguish throttling', () {
    expect(
      signupCodeError(const AuthException('private', code: 'otp_expired')),
      isNot(contains('private')),
    );
    expect(
      signupCodeError(const AuthException('private', statusCode: '429')),
      contains('Demasiadas'),
    );
  });

  testWidgets(
    'signup confirmation validates the input before network requests',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: EmailConfirmationScreen(initialEmail: 'fixture@example.test'),
        ),
      );
      await tester.tap(find.text('Confirmar código'));
      await tester.pump();
      expect(find.textContaining('Confere o e-mail'), findsOneWidget);
      expect(find.text('Pedir novo código ou link'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'fixture@example.test'),
        findsOneWidget,
      );
    },
  );
}
