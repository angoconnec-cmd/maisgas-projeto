import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'namibe_region.dart';

/// Public Google Maps URLs, not Google Maps Platform API requests.
abstract final class GoogleMapsLinks {
  static final explore = Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': 'Moçâmedes, Namibe, Angola',
  });

  // Open the same public consultation page on web and on Android.
  // The URL never carries an order ID, coordinates or session parameters.
  static Uri consultationPage({required bool web, required Uri base}) => web
      ? base.resolve('/consultar-mapa.html')
      : Uri.https('maisgas-projeto.vercel.app', '/consultar-mapa.html');

  static Uri? directions(LatLng? destination) {
    final point = NamibeRegion.onlyInside(destination);
    if (point == null) return null;
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${point.latitude},${point.longitude}',
    });
  }

  static Future<bool> open(Uri uri) async {
    // Start the web launch in the click, so browsers allow the new tab.
    if (kIsWeb) return launchUrl(uri, webOnlyWindowName: '_blank');

    // Use the phone's browser sheet, not an embedded WebView or Google SDK.
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        if (await supportsLaunchMode(LaunchMode.inAppBrowserView) &&
            await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
          return true;
        }
      } catch (_) {
        // Fall back to the device's normal link handler.
      }
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
