import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/core/services/google_auth_service.dart';
import 'package:mais_gas/features/auth/presentation/google_sign_in_button.dart';

void main() {
  test('Google web callback returns to the same official HTTPS host', () {
    for (final host in ['app.gasmais.online', 'maisgas-projeto.vercel.app']) {
      expect(
        GoogleAuthService.webCallbackFor(Uri.parse('https://$host/?x=1')),
        'https://$host/auth/google',
      );
    }
    expect(
      GoogleAuthService.androidCallback,
      'https://maisgas-projeto.vercel.app/app/auth/google',
    );
  });

  test('Google web callback rejects unapproved origins', () {
    for (final url in [
      'http://app.gasmais.online',
      'https://app.gasmais.online:444',
      'https://app.gasmais.online.example.com',
      'https://example.com@app.gasmais.online',
      'https://www.gasmais.online',
    ]) {
      expect(GoogleAuthService.webCallbackFor(Uri.parse(url)), isNull);
    }
  });

  testWidgets('the official G icon is bundled and shown next to the label', (
    tester,
  ) async {
    const path = 'assets/images/google-g.png';
    expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoogleSignInButton(
            registration: false,
            driverForm: false,
            checkAvailability: () async => const GoogleAuthAvailability(
              enabled: true,
              signupEnabled: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final asset = tester.widget<Image>(find.byType(Image));
    expect((asset.image as AssetImage).assetName, path);
    expect(asset.excludeFromSemantics, isTrue);
    expect(find.text('Continuar com Google'), findsOneWidget);
  });

  test('provider and public signup must be explicitly configured', () {
    final off = GoogleAuthAvailability.parse(
      '{"external":{"google":false},"disable_signup":false}',
    );
    expect(off.enabled, isFalse);
    final signInOnly = GoogleAuthAvailability.parse(
      '{"external":{"google":true},"disable_signup":true}',
    );
    expect(signInOnly.enabled, isTrue);
    expect(signInOnly.signupEnabled, isFalse);
    expect(GoogleAuthAvailability.parse('{}').enabled, isFalse);
  });

  test('driver registration intent is only routing and expires', () {
    final now = DateTime(2026, 12, 9, 9, 0);
    final encoded = GoogleAuthIntent(
      driverForm: true,
      expiresAt: now.add(const Duration(minutes: 12)),
    ).encode();
    expect(GoogleAuthIntent.decode(encoded, now)?.driverForm, isTrue);
    expect(
      GoogleAuthIntent.decode(encoded, now.add(const Duration(minutes: 13))),
      isNull,
    );
    expect(GoogleAuthIntent.decode('wrong data', now), isNull);
  });

  testWidgets('no placeholder button when Google is off', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoogleSignInButton(
            registration: false,
            driverForm: false,
            checkAvailability: () async => const GoogleAuthAvailability(
              enabled: false,
              signupEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continuar com Google'), findsNothing);
  });

  testWidgets('registration preserves the application route intent', (
    tester,
  ) async {
    final starts = <(bool, bool)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoogleSignInButton(
            registration: true,
            driverForm: true,
            checkAvailability: () async => const GoogleAuthAvailability(
              enabled: true,
              signupEnabled: true,
            ),
            start: (registration, driverForm) async {
              starts.add((registration, driverForm));
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar com Google'));
    await tester.pumpAndSettle();
    expect(starts, [(true, true)]);
  });

  testWidgets('registration stays hidden if signups are disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoogleSignInButton(
            registration: true,
            driverForm: false,
            checkAvailability: () async => const GoogleAuthAvailability(
              enabled: true,
              signupEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continuar com Google'), findsNothing);
  });
}
