import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:geolocator/geolocator.dart';

import 'supabase_data_service.dart';

class DriverLocationService {
  DriverLocationService._();
  static final instance = DriverLocationService._();
  StreamSubscription<Position>? _subscription;
  bool _sending = false;
  Timer? _presenceTimer;
  bool _presenceSending = false;
  Future<void> startPresence() async {
    if (_presenceTimer != null) return;
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Ative a localização do dispositivo.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw StateError('Permissão de localização recusada.');
    }
    if (_presenceTimer != null) return;
    _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) => _publishPresence());
    await _publishPresence();
  }

  Future<void> _publishPresence() async {
    if (_presenceSending || _presenceTimer == null) return;
    _presenceSending = true;
    try {
      final position = await Geolocator.getCurrentPosition();
      if (_presenceTimer == null) return;
      await SupabaseDataService.instance.publishDriverPresence(
        latitude: position.latitude, longitude: position.longitude,
      );
    } catch (_) {
      // Retry on the next heartbeat.
    } finally {
      _presenceSending = false;
    }
  }

  void stopPresence() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
  }

  Future<void> stopTracking() async {
    await _subscription?.cancel();
    _subscription = null;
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
    stopPresence();
    await stopTracking();
  }
}
