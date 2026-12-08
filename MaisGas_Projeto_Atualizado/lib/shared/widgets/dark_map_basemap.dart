import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/services/offline_street_lookup.dart';

/// Reuses the current map tiles and keeps markers, GPS rings and UI in their
/// original colours. Local street strokes also render if tiles cannot load.
class DarkMapBasemap extends StatelessWidget {
  const DarkMapBasemap({super.key, this.showTiles = true});

  static const background = Color(0xFF172439);
  static const street = Color(0xFF7895B7);

  // Reverse luminance with blue-grey offsets, especially for label contrast.
  // Applied only to the base tiles, not to the route or location markers.
  static const tileFilter = ColorFilter.matrix(<double>[
    -.18,
    -.56,
    -.06,
    0,
    212,
    -.18,
    -.56,
    -.06,
    0,
    223,
    -.18,
    -.56,
    -.06,
    0,
    240,
    0,
    0,
    0,
    1,
    0,
  ]);

  final bool showTiles;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (showTiles)
        ColorFiltered(
          colorFilter: tileFilter,
          child: TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ao.maisgas.mais_gas',
            maxNativeZoom: 19,
          ),
        ),
      const IgnorePointer(child: _LocalStreetLayer()),
    ],
  );
}

class _LocalStreetLayer extends StatelessWidget {
  const _LocalStreetLayer();

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final area = OfflineStreetLookup.roadAreaAt(
      camera.center.latitude,
      camera.center.longitude,
    );
    if (area == null || camera.zoom < (area == 'namibe' ? 12.0 : 14.0)) {
      return const SizedBox.shrink();
    }
    return FutureBuilder<List<LocalRoadSegment>>(
      key: ValueKey(area),
      future: OfflineStreetLookup.instance.roadSegments(area),
      builder: (context, snapshot) {
        final roads = snapshot.data;
        if (roads == null || roads.isEmpty) return const SizedBox.shrink();
        final box = camera.visibleBounds;
        return PolylineLayer(
          polylines: [
            for (final road in roads)
              if (math.min(road.latA, road.latB) <= box.north &&
                  math.max(road.latA, road.latB) >= box.south &&
                  math.min(road.lonA, road.lonB) <= box.east &&
                  math.max(road.lonA, road.lonB) >= box.west)
                Polyline(
                  points: [
                    LatLng(road.latA, road.lonA),
                    LatLng(road.latB, road.lonB),
                  ],
                  strokeWidth: camera.zoom >= 16 ? 1.65 : 1.15,
                  color: DarkMapBasemap.street.withValues(alpha: .86),
                ),
          ],
        );
      },
    );
  }
}

class DarkMapAttribution extends StatelessWidget {
  const DarkMapAttribution({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xE6172439),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        '© OpenStreetMap · openstreetmap.org/copyright',
        style: TextStyle(fontSize: 10, color: Color(0xFFE4EDF8)),
      ),
    ),
  );
}
