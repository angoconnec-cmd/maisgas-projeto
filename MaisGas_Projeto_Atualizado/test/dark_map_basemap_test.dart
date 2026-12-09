import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mais_gas/core/services/offline_street_lookup.dart';
import 'package:mais_gas/shared/widgets/dark_map_basemap.dart';

void main() {
  test('the enhanced street colour contrasts on the navy base', () {
    final street = Color.alphaBlend(
      DarkMapBasemap.street.withValues(alpha: .9),
      DarkMapBasemap.background,
    );
    final contrast =
        (street.computeLuminance() + .05) /
        (DarkMapBasemap.background.computeLuminance() + .05);
    expect(contrast, greaterThan(5.5));
  });

  testWidgets('real Namibe streets render without external map tiles', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final roads = await OfflineStreetLookup.instance.roadSegments('namibe');
      expect(roads, isNotEmpty);
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FlutterMap(
            options: MapOptions(
              initialCenter: LatLng(-15.1961, 12.1522),
              initialZoom: 14,
              backgroundColor: DarkMapBasemap.background,
            ),
            children: [
              DarkMapBasemap(showTiles: false),
              MarkerLayer(
                markers: [
                  Marker(
                    point: LatLng(-15.1961, 12.1522),
                    child: Icon(Icons.location_on, color: Color(0xffff6a13)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TileLayer), findsNothing);
    expect(
      tester
          .widget<PolylineLayer>(
            find.byWidgetPredicate((widget) => widget is PolylineLayer),
          )
          .polylines,
      isNotEmpty,
    );
    expect(
      find.ancestor(
        of: find.byIcon(Icons.location_on),
        matching: find.byType(ColorFiltered),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
