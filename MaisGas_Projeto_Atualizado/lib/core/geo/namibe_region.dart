import 'dart:ui';

import 'package:flutter/widgets.dart' show Matrix4;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import 'namibe_boundary_data.dart';

/// The provincial map cutout. Delivery-zone rules remain separate.
abstract final class NamibeRegion {
  static const city = LatLng(-15.1961, 12.1522);
  static const minZoom = 7.0;
  static const maxZoom = 19.0;
  static final bounds = LatLngBounds(
    const LatLng(-17.274, 11.668),
    const LatLng(-13.512, 13.687),
  );

  // Build the outline once in Web Mercator coordinates at zoom 0, then scale
  // and translate it as the viewport moves instead of reprojecting each vertex.
  static const _projection = Epsg3857();
  static final _anchor = _projection.latLngToOffset(city, 0);
  static final _path = _buildPath();

  static bool contains(LatLng point) =>
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      bounds.contains(point) &&
      _path.contains(_projection.latLngToOffset(point, 0) - _anchor);

  static LatLng? onlyInside(LatLng? point) =>
      point != null && contains(point) ? point : null;

  static Path viewportPath(MapCamera camera) {
    final scale = camera.getZoomScale(camera.zoom, 0);
    final screenAnchor = camera.latLngToScreenOffset(city);
    final transform = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, screenAnchor.dx)
      ..setEntry(1, 3, screenAnchor.dy);
    return _path.transform(transform.storage);
  }

  static Path _buildPath() {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final ring in namibeBoundaryRings) {
      var lat = 0, lon = 0, i = 0;
      int readDelta() {
        var result = 0, shift = 0, chunk = 0;
        do {
          chunk = ring.codeUnitAt(i++) - 63;
          result |= (chunk & 31) << shift;
          shift += 5;
        } while (chunk >= 32);
        // Dart web bitwise complements are unsigned; recover the sign arithmetically.
        return result.isOdd ? -(result ~/ 2) - 1 : result ~/ 2;
      }

      final points = <Offset>[];
      while (i < ring.length) {
        lat += readDelta();
        lon += readDelta();
        points.add(
          _projection.latLngToOffset(LatLng(lat / 1e5, lon / 1e5), 0) - _anchor,
        );
      }
      path.addPolygon(points, true);
    }
    return path;
  }
}
