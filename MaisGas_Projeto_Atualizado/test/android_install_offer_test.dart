import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/android_install/android_install_channel.dart';
import 'package:mais_gas/features/android_install/android_install_offer.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _sha = List.filled(64, 'a').join();

AndroidInstallRelease _release(int code, {String? path}) =>
    AndroidInstallRelease.parse(
      utf8.encode(
        jsonEncode({
          'versionCode': code,
          'versionName': '1.5.${code - 7}',
          'apk': path ?? 'mais-gas-android-v$code.apk',
          'sha256': _sha,
        }),
      ),
    );

class _Channel implements AndroidInstallChannel {
  @override
  String? currentUser = 'signed-in-fixture';
  var latest = _release(10);
  int reads = 0;
  final signed = <int>[];
  final opened = <Uri>[];

  @override
  Future<AndroidInstallRelease> readRelease() async {
    reads++;
    return latest;
  }

  @override
  Future<Uri> signedDownload(AndroidInstallRelease release) async {
    signed.add(release.code);
    return Uri.parse('https://test.invalid/${release.apk}');
  }

  @override
  Future<bool> openDownload(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

Widget _testApp(_Channel channel, {bool android = true}) => MaterialApp(
  home: Scaffold(
    body: AndroidInstallOffer(channel: channel, androidWeb: android),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('manifest and signed resource must match the official channel', () {
    expect(
      () => _release(10, path: 'mais-gas-android-v9.apk'),
      throwsFormatException,
    );
    expect(
      () => _release(10, path: '../mais-gas-android-v10.apk'),
      throwsFormatException,
    );
    final release = _release(10);
    final valid = Uri.parse(
      'https://storage.example.invalid/storage/v1/object/sign/'
      'maisgas-android-releases/mais-gas-android-v10.apk?token=test&download=',
    );
    final origin = Uri.parse('https://storage.example.invalid');
    expect(trustedAndroidInstallUrl(valid, origin, release), isTrue);
    expect(
      trustedAndroidInstallUrl(
        valid.replace(host: 'untrusted.invalid'),
        origin,
        release,
      ),
      isFalse,
    );
    expect(trustedAndroidInstallUrl(valid, origin, _release(11)), isFalse);
    expect(
      trustedAndroidInstallUrl(valid.replace(query: ''), origin, release),
      isFalse,
    );
  });

  testWidgets(
    'does not access the channel on non-Android devices or signed out',
    (tester) async {
      final channel = _Channel();
      await tester.pumpWidget(_testApp(channel, android: false));
      await tester.pumpAndSettle();
      expect(find.text('Instalar +Gás'), findsNothing);
      expect(channel.reads, 0);
      channel.currentUser = null;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_testApp(channel));
      await tester.pumpAndSettle();
      expect(find.text('Instalar +Gás'), findsNothing);
      expect(channel.reads, 0);
    },
  );

  testWidgets('does not sign or open a download before confirmation', (
    tester,
  ) async {
    final channel = _Channel();
    await tester.pumpWidget(_testApp(channel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instalar +Gás'));
    await tester.pumpAndSettle();
    expect(channel.signed, isEmpty);
    await tester.tap(find.text('Agora não'));
    await tester.pumpAndSettle();
    expect(channel.opened, isEmpty);

    await tester.tap(find.text('Instalar +Gás'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descarregar APK'));
    await tester.pumpAndSettle();
    expect(channel.signed, [10]);
    expect(channel.opened, hasLength(1));
  });

  testWidgets('a newer manifest is shown and must be reconfirmed', (
    tester,
  ) async {
    final channel = _Channel();
    await tester.pumpWidget(_testApp(channel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instalar +Gás'));
    await tester.pumpAndSettle();
    channel.latest = _release(11);
    await tester.tap(find.text('Descarregar APK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Versão oficial 1.5.4'), findsOneWidget);
    expect(channel.signed, isEmpty);
    expect(channel.opened, isEmpty);
  });

  testWidgets('an account switch while confirming does not open download', (
    tester,
  ) async {
    final channel = _Channel();
    await tester.pumpWidget(_testApp(channel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instalar +Gás'));
    await tester.pumpAndSettle();
    channel.currentUser = 'different-account';
    await tester.tap(find.text('Descarregar APK'));
    await tester.pumpAndSettle();
    expect(channel.signed, isEmpty);
    expect(channel.opened, isEmpty);
  });
}
