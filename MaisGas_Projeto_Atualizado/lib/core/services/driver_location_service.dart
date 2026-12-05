import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:geolocator/geolocator.dart';

import 'supabase_data_service.dart';

class DriverLocationService {
  DriverLocationService._();
  static final instance = DriverLocationService._();
  StreamSubscription<Position>? _subscription;
  bool _sending = false;
  Future<void> startPresence() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Ative a localização do dispositivo.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw StateError('Permissão de localização recusada.');
    }
    await _subscription?.cancel();
    _subscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
    ).listen((position) async {
      if (_sending) return;
      _sending = true;
      try {
        await SupabaseDataService.instance.publishDriverPresence(
          latitude: position.latitude, longitude: position.longitude,
        );
      } finally { _sending = false; }
    });
  }
  Future<void> start(String orderId) async {
    if (!await Geolocator.isLocationServiceEnabled())
      throw StateError('Ative a localização do dispositivo.');
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied)
      permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever)
      throw StateError('Permissão de localização recusada.');
    await _subscription?.cancel();
    _subscription =
        Geolocator.getPositionStream(
          locationSettings: defaultTargetPlatform == TargetPlatform.android
              ? AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: 10,
                  intervalDuration: const Duration(seconds: 5),
                  foregroundNotificationConfig:
                      const ForegroundNotificationConfig(
                        notificationTitle: '+Gás — Entrega em curso',
                        notificationText:
                            'A partilhar a localização desta entrega',
                        enableWakeLock: true,
                      ),
                )
              : const LocationSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: 10,
                ),
        ).listen((position) async {
          if (_sending) return;
          _sending = true;
          try {
            await SupabaseDataService.instance.saveDriverLocation(
              orderId: orderId,
              latitude: position.latitude,
              longitude: position.longitude,
            );
          } catch (_) {
            /* Retry with the next GPS fix. */
          } finally {
            _sending = false;
          }
        }, onError: (Object error) {});
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
