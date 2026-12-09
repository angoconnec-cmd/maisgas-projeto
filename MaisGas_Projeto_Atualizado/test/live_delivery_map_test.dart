import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mais_gas/core/geo/delivery_destination.dart';
import 'package:mais_gas/shared/widgets/live_delivery_map.dart';

const destination = LatLng(-15.1961, 12.1522);
const origin = LatLng(-15.1952, 12.1515);

void main() {
  test('only finite points inside Namibe can be a destination', () {
    expect(
      deliveryDestination({'lat': '-15.1961', 'lng': 12.1522}),
      destination,
    );
    expect(deliveryDestination({'lat': 'NaN', 'lng': 12.15}), isNull);
    expect(deliveryDestination({'lat': -8.8, 'lng': 13.2}), isNull);
    expect(deliveryDestination('Morada antiga'), isNull);
  });

  testWidgets('entregador opens the map and sees GPS without opening Google', (
    tester,
  ) async {
    final fixes = StreamController<DeliveryFix>();
    var opens = 0;
    var shares = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveDeliveryMap(
            driverView: true,
            fullscreen: true,
            showTiles: false,
            driverFixes: () => fixes.stream,
            destination: destination,
            street: 'Rua de Teste',
            reference: 'Portão azul',
            onOpenExternal: () => opens++,
            onShareLocation: () async {
              shares++;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('A aguardar sinal de GPS…'), findsOneWidget);
    fixes.add((point: origin, at: DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.text('GPS activo neste dispositivo'), findsOneWidget);
    expect(find.text('Rua de Teste'), findsOneWidget);
    expect(find.text('Referência: Portão azul'), findsOneWidget);
    expect(shares, 0);
    expect(opens, 0);
    await tester.tap(find.text('Partilhar GPS com o cliente'));
    await tester.pumpAndSettle();
    expect(find.text('Partilha iniciada'), findsOneWidget);
    expect(shares, 1);
    expect(opens, 0);
    await tester.tap(find.text('Rotas no Google Maps (externo)'));
    expect(opens, 1);
    await tester.pumpWidget(const SizedBox());
    unawaited(fixes.close());
  });

  testWidgets(
    'customer expands in app; missing or stale fix is never called live',
    (tester) async {
      DeliveryFix? latest;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveDeliveryMap(
              orderId: 'test-order',
              compact: true,
              showTiles: false,
              destination: destination,
              readFix: () async => latest,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A aguardar a localização do entregador'),
        findsOneWidget,
      );
      await tester.tap(find.text('Ver mapa completo'));
      await tester.pumpAndSettle();
      expect(find.text('Entrega em directo'), findsOneWidget);
      latest = (point: origin, at: DateTime.now());
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.text('Localização do entregador actualizada'),
        findsOneWidget,
      );
      latest = (
        point: origin,
        at: DateTime.now().subtract(const Duration(seconds: 62)),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Última posição há mais de 1 minuto'), findsOneWidget);
      latest = null;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.text('A aguardar a localização do entregador'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
