import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PushService {
  static const _offers = AndroidNotificationChannel(
    'gas_offers',
    'Novos pedidos',
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );
  static const _updates = AndroidNotificationChannel(
    'gas_updates',
    'Entregas e cadastro',
    importance: Importance.high,
  );
  static final _local = FlutterLocalNotificationsPlugin();
  static bool _registering = false;

  static Future<void> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Firebase.initializeApp();
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_gas_notification'),
        ),
      );
      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(_offers);
      await android?.createNotificationChannel(_updates);
      FirebaseMessaging.onMessage.listen(_show);
      FirebaseMessaging.instance.onTokenRefresh.listen((_) => _register());
      Supabase.instance.client.auth.onAuthStateChange.listen((event) {
        if (event.session != null) unawaited(_register());
        if (event.event == AuthChangeEvent.signedOut)
          unawaited(_local.cancelAll());
      });
      await _register();
    } catch (_) {
      debugPrint('Notificações Firebase indisponíveis neste dispositivo.');
    }
  }

  static Future<void> _register() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null || _registering) return;
    _registering = true;
    try {
      final permission = await FirebaseMessaging.instance.requestPermission();
      if (permission.authorizationStatus != AuthorizationStatus.authorized)
        return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && client.auth.currentUser?.id == uid) {
        await client.rpc('register_gas_push', params: {'p_token': token});
      }
    } catch (_) {
      debugPrint('Não foi possível registar notificações nesta sessão.');
    } finally {
      _registering = false;
      if (uid != client.auth.currentUser?.id) unawaited(_register());
    }
  }

  static Future<void> _show(RemoteMessage message) async {
    final info = message.notification;
    if (info == null || Supabase.instance.client.auth.currentUser == null)
      return;
    final channel = message.data['kind'] == 'offer' ? _offers : _updates;
    await _local.show(
      id: message.messageId.hashCode & 0x7fffffff,
      title: info.title,
      body: info.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}
