import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

class GoogleAuthAvailability {
  const GoogleAuthAvailability({
    required this.enabled,
    required this.signupEnabled,
  });

  final bool enabled;
  final bool signupEnabled;

  static GoogleAuthAvailability parse(String body) {
    final data = jsonDecode(body);
    if (data is! Map<String, dynamic>) {
      return const GoogleAuthAvailability(enabled: false, signupEnabled: false);
    }
    final providers = data['external'];
    return GoogleAuthAvailability(
      enabled: providers is Map && providers['google'] == true,
      signupEnabled: data['disable_signup'] == false,
    );
  }
}

class GoogleAuthIntent {
  const GoogleAuthIntent({required this.driverForm, required this.expiresAt});
  final bool driverForm;
  final DateTime expiresAt;

  String encode() => jsonEncode({
    'driverForm': driverForm,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
  });

  static GoogleAuthIntent? decode(String? raw, DateTime now) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        data['expiresAt'] as int,
      );
      if (!now.isBefore(expiresAt) ||
          expiresAt.isAfter(now.add(const Duration(minutes: 15))))
        return null;
      return GoogleAuthIntent(
        driverForm: data['driverForm'] == true,
        expiresAt: expiresAt,
      );
    } catch (_) {
      return null;
    }
  }
}

class GoogleAuthService {
  GoogleAuthService._();
  static final instance = GoogleAuthService._();
  static const _pendingKey = 'google-oauth-current-attempt-v1';

  static const _webHosts = {'app.gasmais.online', 'maisgas-projeto.vercel.app'};

  static String? webCallbackFor(Uri location) {
    if (location.scheme != 'https' ||
        !_webHosts.contains(location.host) ||
        location.userInfo.isNotEmpty ||
        (location.hasPort && location.port != 443)) {
      return null;
    }
    return Uri.https(location.host, '/auth/google').toString();
  }

  static const androidCallback =
      'https://maisgas-projeto.vercel.app/app/auth/google';
  final _prefs = SharedPreferencesAsync();

  static bool get supported => kIsWeb
      ? webCallbackFor(Uri.base) != null
      : defaultTargetPlatform == TargetPlatform.android;

  // The redirect URLs are bound to the official deployment.
  static bool get officialBackend =>
      SupabaseConfig.url == 'https://lnitaxomqdeadhzxduqf.supabase.co';

  SupabaseClient get _client => Supabase.instance.client;

  Future<GoogleAuthAvailability> availability() async {
    const unavailable = GoogleAuthAvailability(
      enabled: false,
      signupEnabled: false,
    );
    if (!supported || !officialBackend) return unavailable;
    try {
      final response = await http
          .get(
            Uri.parse('${SupabaseConfig.url}/auth/v1/settings'),
            headers: {'apikey': SupabaseConfig.publishableKey},
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200
          ? GoogleAuthAvailability.parse(response.body)
          : unavailable;
    } catch (_) {
      return unavailable;
    }
  }

  Future<void> cancelPending() async {
    try {
      await _prefs.remove(_pendingKey);
    } catch (_) {
      // Email authentication must keep working without browser storage.
    }
  }

  Future<bool> begin({
    required bool registration,
    required bool driverForm,
  }) async {
    final callback = kIsWeb ? webCallbackFor(Uri.base) : androidCallback;
    if (callback == null) return false;
    final available = await availability();
    if (!available.enabled ||
        (registration && !available.signupEnabled) ||
        _client.auth.currentSession != null)
      return false;

    final intent = GoogleAuthIntent(
      driverForm: driverForm,
      expiresAt: DateTime.now().add(const Duration(minutes: 12)),
    );
    try {
      await _prefs.setString(_pendingKey, intent.encode());
      final launched = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: callback,
        scopes: 'openid email profile',
        queryParams: const {'prompt': 'select_account'},
      );
      if (!launched) await cancelPending();
      return launched;
    } catch (_) {
      await cancelPending();
      return false;
    }
  }

  Future<GoogleAuthIntent?> consume(Session session) async {
    // Driver eligibility remains controlled by server-side approval records.
    final account = session.user;
    final providers = account.appMetadata['providers'];
    final googleIdentity =
        account.appMetadata['provider'] == 'google' ||
        (providers is List && providers.contains('google')) ||
        (account.identities?.any((item) => item.provider == 'google') ?? false);
    if (!googleIdentity) return null;
    try {
      final intent = GoogleAuthIntent.decode(
        await _prefs.getString(_pendingKey),
        DateTime.now(),
      );
      if (intent == null) return null;
      await cancelPending();
      return intent;
    } catch (_) {
      return null;
    }
  }
}
