import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Vector overview for the whole province, without national map tiles.
class NamibeOverviewLayer extends StatelessWidget {
  const NamibeOverviewLayer({super.key});

  static final _data = rootBundle
      .loadString('assets/address/namibe-overview.json')
      .then(_Overview.parse);

  @override
  Widget build(BuildContext context) {
    final zoom = MapCamera.of(context).zoom;
    return IgnorePointer(
      child: FutureBuilder<_Overview>(
        future: _data,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null) return const SizedBox.shrink();
          return Stack(
            fit: StackFit.expand,
            children: [
              PolylineLayer(polylines: data.roads),
              MarkerLayer(
                markers: [
                  for (final place in data.places)
                    if (zoom >= 8.5 ||
                        place.name == 'Moçâmedes' ||
                        place.name == 'Tômbwa')
                      Marker(
                        point: place.point,
                        width: 100,
                        height: 26,
                        alignment: Alignment.centerRight,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.circle,
                              size: 6,
                              color: Color(0xFF9FB9D6),
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                place.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFF0F5FA),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  shadows: [
                                    Shadow(
                                      color: Color(0xFF101827),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Overview {
  const _Overview(this.roads, this.places);

  static _Overview parse(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    LatLng point(List<dynamic> pair) =>
        LatLng((pair[0] as int) / 1e5, (pair[1] as int) / 1e5);
    return _Overview(
      [
        for (final [kind as int, points as List] in data['roads'] as List)
          Polyline(
            points: points.cast<List<dynamic>>().map(point).toList(),
            color: kind == 1
                ? const Color(0xFF9FB9D6)
                : const Color(0xFF66809E),
            strokeWidth: kind == 1 ? 1.45 : .85,
          ),
      ],
      [
        for (final [name as String, lat as int, lon as int]
            in data['places'] as List)
          (name: name, point: point([lat, lon])),
      ],
    );
  }

  final List<Polyline> roads;
  final List<({String name, LatLng point})> places;
}
