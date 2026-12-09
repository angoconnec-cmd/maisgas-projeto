import 'package:latlong2/latlong.dart';

import 'namibe_region.dart';

LatLng? deliveryDestination(Object? address) {
  if (address is! Map) return null;
  final lat = double.tryParse('${address['lat']}');
  final lng = double.tryParse('${address['lng']}');
  if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) return null;
  return NamibeRegion.onlyInside(LatLng(lat, lng));
}
