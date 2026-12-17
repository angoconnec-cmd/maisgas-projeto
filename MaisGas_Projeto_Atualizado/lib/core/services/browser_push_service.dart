import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'browser_push_stub.dart'
    if (dart.library.js_interop) 'browser_push_web.dart'
    as browser;

class BrowserPushService {
  static bool get supported => browser.supported;
  static String get permission => browser.permission;
  static String? _owner;
  static Future<void>? _stopping;

  static void watchSession() {
    if (!supported) return;
    final client = Supabase.instance.client;
    _owner = client.auth.currentUser?.id;
    client.auth.onAuthStateChange.listen((change) {
      final current = change.session?.user.id;
      final previous = _owner;
      _owner = current;
      if (previous != null && current != previous) {
        browser.setActive(false);
        _stopping = browser
            .stop()
            .timeout(const Duration(seconds: 6))
            .catchError((Object _) {});
      }
    }, onError: (Object _, StackTrace _) {});
  }

  static Future<String> enable(String owner, {required bool ask}) async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser?.id != owner) return 'cancelled';
    // The bridge requests native permission synchronously on an explicit tap.
    if (_stopping != null && browser.permission == 'granted') {
      await _stopping;
    }
    if (client.auth.currentUser?.id != owner) return 'cancelled';
    final result = await browser
        .token(ask)
        .timeout(const Duration(seconds: 20));
    if (result.length < 32) return result;
    if (client.auth.currentUser?.id != owner) return 'cancelled';
    await client
        .rpc('register_gas_push', params: {'p_token': result})
        .timeout(const Duration(seconds: 12));
    if (client.auth.currentUser?.id != owner) return 'cancelled';
    browser.setActive(true);
    return 'active';
  }

  static Future<void> disable() async {
    browser.setActive(false);
    await browser.stop().timeout(const Duration(seconds: 10));
  }
}
