import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

typedef AddressFix = ({double latitude, double longitude, double accuracy});
typedef LocalRoadSegment = ({
  double latA,
  double lonA,
  double latB,
  double lonB,
});

/// Suggests a named street, never a house number, from a local OSM snapshot.
class OfflineStreetLookup {
  OfflineStreetLookup({Future<String> Function(String)? loadAsset})
    : _loadAsset = loadAsset ?? _loadCompressedAsset;

  static Future<String> _loadCompressedAsset(String path) async {
    final data = await rootBundle.load(path);
    return utf8.decode(
      GZipDecoder().decodeBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  }

  static final instance = OfflineStreetLookup();
  final Future<String> Function(String) _loadAsset;
  final _cache = <String, Future<_RoadIndex>>{};

  static const _areas = [
    (id: 'namibe', south: -15.32, west: 12.02, north: -15.10, east: 12.25),
    (id: 'luanda', south: -9.10, west: 12.95, north: -8.69, east: 13.57),
  ];

  final _roadLayers = <String, Future<List<LocalRoadSegment>>>{};

  static String? roadAreaAt(double latitude, double longitude) {
    for (final area in _areas) {
      if (latitude >= area.south &&
          latitude <= area.north &&
          longitude >= area.west &&
          longitude <= area.east) {
        return area.id;
      }
    }
    return null;
  }

  Future<_RoadIndex> _index(String id) async {
    final pending = _cache.putIfAbsent(id, () async {
      final data = await _loadAsset('assets/address/$id.json.gz');
      return _RoadIndex.fromJson(data);
    });
    try {
      return await pending;
    } catch (_) {
      if (identical(_cache[id], pending)) _cache.remove(id);
      rethrow;
    }
  }

  Future<List<LocalRoadSegment>> roadSegments(String id) {
    if (!_areas.any((area) => area.id == id)) return Future.value(const []);
    return _roadLayers.putIfAbsent(id, () async {
      try {
        final index = await _index(id);
        return List.unmodifiable(
          index.segments.map((segment) {
            final [_, latA, lonA, latB, lonB] = segment;
            return (
              latA: latA / 100000,
              lonA: lonA / 100000,
              latB: latB / 100000,
              lonB: lonB / 100000,
            );
          }),
        );
      } catch (_) {
        _roadLayers.remove(id);
        rethrow;
      }
    });
  }

  Future<String?> suggest(AddressFix fix) async {
    final (:latitude, :longitude, :accuracy) = fix;
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        !accuracy.isFinite ||
        accuracy <= 0 ||
        accuracy > 45) {
      return null;
    }
    final area = roadAreaAt(latitude, longitude);
    return area == null ? null : (await _index(area)).nearest(fix);
  }
}

class _RoadIndex {
  _RoadIndex(this.names, this.segments);

  factory _RoadIndex.fromJson(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    if (data['version'] != 1) throw const FormatException('Road index version');
    return _RoadIndex(
      (data['names'] as List).cast<String>(),
      (data['segments'] as List)
          .map((row) => (row as List).cast<int>())
          .toList(),
    );
  }

  final List<String> names;
  final List<List<int>> segments;

  String? nearest(AddressFix fix) {
    const scale = 100000;
    final lat = fix.latitude * scale;
    final lon = fix.longitude * scale;
    const metresPerLatUnit = 111320 / scale;
    final metresPerLonUnit =
        metresPerLatUnit * math.cos(fix.latitude * math.pi / 180);
    final maxDistance = (fix.accuracy + 12).clamp(18.0, 55.0);
    final latPadding = maxDistance / metresPerLatUnit;
    final lonPadding = maxDistance / metresPerLonUnit;
    final nearest = <int, double>{};
    for (final segment in segments) {
      final [name, latA, lonA, latB, lonB] = segment;
      if (math.min(latA, latB) > lat + latPadding ||
          math.max(latA, latB) < lat - latPadding ||
          math.min(lonA, lonB) > lon + lonPadding ||
          math.max(lonA, lonB) < lon - lonPadding) {
        continue;
      }
      final ax = (lonA - lon) * metresPerLonUnit;
      final ay = (latA - lat) * metresPerLatUnit;
      final dx = (lonB - lonA) * metresPerLonUnit;
      final dy = (latB - latA) * metresPerLatUnit;
      final length2 = dx * dx + dy * dy;
      final t = length2 == 0
          ? 0.0
          : (-(ax * dx + ay * dy) / length2).clamp(0.0, 1.0);
      final x = ax + t * dx;
      final y = ay + t * dy;
      final distance2 = x * x + y * y;
      if (distance2 <= maxDistance * maxDistance &&
          distance2 < (nearest[name] ?? double.infinity)) {
        nearest[name] = distance2;
      }
    }
    if (nearest.isEmpty) return null;
    final byDistance = nearest.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    if (byDistance.length > 1) {
      final margin = (fix.accuracy / 3).clamp(5.0, 12.0);
      if (math.sqrt(byDistance[1].value) - math.sqrt(byDistance.first.value) <
          margin) {
        return null; // At an ambiguous crossing, let the customer confirm manually.
      }
    }
    return names[byDistance.first.key];
  }
}
