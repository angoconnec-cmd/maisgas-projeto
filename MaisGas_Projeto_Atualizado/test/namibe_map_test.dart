import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:mais_gas/core/geo/namibe_region.dart';
import 'package:mais_gas/features/home/presentation/address_location_picker.dart';
import 'package:mais_gas/shared/widgets/namibe_map.dart';

const _tombwa = LatLng(-15.791, 12.04);
const _outsideInBounds = LatLng(-14.917, 13.36); // Lubango, Huíla
const _luanda = LatLng(-8.8383, 13.2344);
const _namibia = LatLng(-17.4, 12.7);

void main() {
  test(
    'province outline includes Moçâmedes and Tômbwa but excludes neighbours',
    () {
      expect(NamibeRegion.contains(NamibeRegion.city), isTrue);
      expect(NamibeRegion.contains(_tombwa), isTrue);
      expect(NamibeRegion.bounds.contains(_outsideInBounds), isTrue);
      for (final point in [_outsideInBounds, _luanda, _namibia]) {
        expect(NamibeRegion.contains(point), isFalse);
      }
    },
  );

  testWidgets('province overview loads roads and town labels without tiles', (
    tester,
  ) async {
    final controller = MapController();
    await tester.pumpWidget(
      MaterialApp(home: NamibeMap(controller: controller, zoom: 7)),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 35)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TileLayer), findsNothing);
    expect(find.text('Moçâmedes'), findsOneWidget);
    expect(find.text('Tômbwa'), findsOneWidget);
    final roads = tester.widget<PolylineLayer>(
      find.byWidgetPredicate((widget) => widget is PolylineLayer),
    );
    expect(roads.polylines.length, greaterThan(10));
  });

  testWidgets('renders only the province at minimum zoom and clips overlays', (
    tester,
  ) async {
    final controller = MapController();
    const boundaryKey = ValueKey('test-boundary');
    const layerColor = Color(0xFFB0CA89);
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: boundaryKey,
          child: NamibeMap(
            controller: controller,
            center: _luanda,
            showTiles: false,
            layers: const [ColoredBox(color: layerColor)],
          ),
        ),
      ),
    );
    expect(controller.camera.center, NamibeRegion.city);
    controller.move(NamibeRegion.city, 0);
    await tester.pumpAndSettle();
    expect(controller.camera.zoom, NamibeRegion.minZoom);

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(boundaryKey),
    );
    final points = [
      NamibeRegion.city,
      _tombwa,
      _outsideInBounds,
      _namibia,
    ].map(controller.camera.latLngToScreenOffset).toList();
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      Color pixel(Offset offset) {
        final index = (offset.dy.round() * image.width + offset.dx.round()) * 4;
        return Color.fromARGB(
          data.getUint8(index + 3),
          data.getUint8(index),
          data.getUint8(index + 1),
          data.getUint8(index + 2),
        );
      }

      expect(pixel(points[0]), layerColor);
      expect(pixel(points[1]), layerColor);
      expect(pixel(points[2]), NamibeMap.outside);
      expect(pixel(points[3]), NamibeMap.outside);
      image.dispose();
    });

    final map = find.byType(FlutterMap);
    await tester.drag(map, const Offset(0, 1e4));
    await tester.pumpAndSettle();
    expect(NamibeRegion.bounds.contains(controller.camera.center), isTrue);
    controller.move(_luanda, 25);
    await tester.pumpAndSettle();
    expect(controller.camera.zoom, NamibeRegion.maxZoom);
    expect(NamibeRegion.bounds.contains(controller.camera.center), isTrue);
  });

  testWidgets(
    'address picker starts in Namibe and cannot mark an outside point',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddressLocationPicker(
              gps: (latitude: -8.8383, longitude: 13.2344, accuracy: 9),
              pin: _luanda,
              showTiles: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('O GPS indicou uma posição fora do Namibe.'),
        findsOneWidget,
      );
      expect(find.text('Luanda'), findsNothing);
      final picker = tester.widget<NamibeMap>(find.byType(NamibeMap));
      final button = find.widgetWithText(FilledButton, 'Confirmar ponto');
      expect(picker.controller.camera.center, NamibeRegion.city);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      picker.controller.move(_outsideInBounds, 13);
      await tester.pumpAndSettle();
      final mark = find.text('Marcar no centro do mapa');
      await tester.ensureVisible(mark);
      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(
        find.text('Escolha um ponto dentro da província do Namibe.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Centrar no Namibe'));
      await tester.tap(find.text('Centrar no Namibe'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(mark);
      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    },
  );
}
