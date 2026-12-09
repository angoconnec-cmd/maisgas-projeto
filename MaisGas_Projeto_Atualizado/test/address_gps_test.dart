import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mais_gas/core/services/offline_street_lookup.dart';
import 'package:mais_gas/core/services/supabase_data_service.dart';
import 'package:mais_gas/features/home/presentation/new_address_dialog.dart';
import 'package:mais_gas/features/home/presentation/address_location_picker.dart';

const fix = (latitude: -15.196, longitude: 12.152, accuracy: 9.0);

Widget testDialog({
  Future<AddressFix> Function()? capture,
  Future<String?> Function(AddressFix)? suggest,
  SaveDeliveryAddress? save,
  PickAddressPoint? pick,
}) => MaterialApp(
  home: Scaffold(
    body: NewAddressDialog(
      zones: const [
        DeliveryZone(id: 'namibe', name: 'Namibe', deliveryFee: 1800),
      ],
      captureLocation: capture ?? () async => fix,
      suggestStreet: suggest ?? (_) async => 'Rua de Teste',
      saveAddress: save,
      pickOnMap: pick,
    ),
  ),
);

void main() {
  testWidgets('uses the real compressed Namibe road index', (tester) async {
    await tester.runAsync(() async {
      final street = await OfflineStreetLookup().suggest((
        latitude: -15.21346,
        longitude: 12.140355,
        accuracy: 9.0,
      ));
      expect(street, 'Avenida  Hospital Materno Liepey');
    });
  });

  test(
    'suggests a nearby road from public index and rejects inaccurate or distant fixes',
    () async {
      var assetCount = 0;
      final lookup = OfflineStreetLookup(
        loadAsset: (path) async {
          expect(path, 'assets/address/namibe.json.gz');
          assetCount++;
          return '{"version":1,"names":["Rua de Teste"],"segments":[[0,-1519600,1215000,-1519600,1215400]]}';
        },
      );
      expect(await lookup.suggest(fix), 'Rua de Teste');
      expect(
        await lookup.suggest((
          latitude: -15.196,
          longitude: 12.152,
          accuracy: 120.0,
        )),
        isNull,
      );
      expect(
        await lookup.suggest((
          latitude: -15.20,
          longitude: 12.152,
          accuracy: 9.0,
        )),
        isNull,
      );
      expect(
        await lookup.suggest((latitude: -12.0, longitude: 14.0, accuracy: 9.0)),
        isNull,
      );
      expect(assetCount, 1);
    },
  );

  test('does not choose a street when crossing names are ambiguous', () async {
    final lookup = OfflineStreetLookup(
      loadAsset: (_) async =>
          '{"version":1,"names":["Rua A","Rua B"],"segments":[[0,-1519600,1215000,-1519600,1215400],[1,-1519500,1215200,-1519700,1215200]]}',
    );
    expect(await lookup.suggest(fix), isNull);
  });

  testWidgets(
    'larger dialog saves the suggested street with separately captured coordinates',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1366, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DeliveryAddress? result;
      await tester.pumpWidget(
        testDialog(
          save:
              ({
                required label,
                required street,
                required reference,
                required zoneId,
                latitude,
                longitude,
              }) async {
                result = DeliveryAddress(
                  id: 'test',
                  label: label,
                  street: street,
                  reference: reference,
                  zoneId: zoneId,
                  latitude: latitude,
                  longitude: longitude,
                );
                return result!;
              },
        ),
      );
      expect(tester.getSize(find.byType(AlertDialog)).width, greaterThan(540));
      await tester.tap(find.text('Usar a minha localização'));
      await tester.pumpAndSettle();
      expect(find.text('Rua de Teste'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Referência'),
        'Perto da escola',
      );
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Namibe').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(result?.street, 'Rua de Teste');
      expect(result?.latitude, fix.latitude);
      expect(result?.longitude, fix.longitude);
    },
  );

  testWidgets('does not replace a street typed while GPS is loading', (
    tester,
  ) async {
    final pending = Completer<AddressFix>();
    await tester.pumpWidget(testDialog(capture: () => pending.future));
    await tester.tap(find.text('Usar a minha localização'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'Rua e número'),
      'Rua digitada, 25',
    );
    pending.complete(fix);
    await tester.pumpAndSettle();
    expect(find.text('Rua digitada, 25'), findsOneWidget);
    expect(find.text('Usar rua sugerida'), findsOneWidget);
  });

  testWidgets(
    'GPS without reliable coverage leaves the street editable at phone width',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testDialog(suggest: (_) async => null));
      await tester.tap(find.text('Usar a minha localização'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Não foi possível identificar a rua'),
        findsOneWidget,
      );
      expect(find.text('Retirar ponto GPS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('approximate GPS cannot be saved as the delivery point', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1366, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    DeliveryAddress? address;
    var streetCalls = 0;
    await tester.pumpWidget(
      testDialog(
        capture: () async =>
            (latitude: fix.latitude, longitude: fix.longitude, accuracy: 650.0),
        suggest: (_) async {
          streetCalls++;
          return 'Rua errada';
        },
        save:
            ({
              required label,
              required street,
              required reference,
              required zoneId,
              latitude,
              longitude,
            }) async {
              return address = DeliveryAddress(
                id: 'test',
                label: label,
                street: street,
                reference: reference,
                zoneId: zoneId,
                latitude: latitude,
                longitude: longitude,
              );
            },
      ),
    );
    await tester.tap(find.text('Usar a minha localização'));
    await tester.pumpAndSettle();
    expect(find.textContaining('650 m'), findsOneWidget);
    expect(find.text('Ajustar no mapa'), findsOneWidget);
    expect(streetCalls, 0);
    await tester.enterText(
      find.widgetWithText(TextField, 'Rua e número'),
      'Rua escrita, 15',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Referência'),
      'Perto da escola',
    );
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Namibe').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(address, isNotNull);
    expect(address!.latitude, isNull);
    expect(address!.longitude, isNull);
  });

  testWidgets('a confirmed pin overrides approximate GPS and suggests a road', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1366, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const pin = LatLng(-15.21346, 12.140355);
    DeliveryAddress? address;
    await tester.pumpWidget(
      testDialog(
        capture: () async =>
            (latitude: fix.latitude, longitude: fix.longitude, accuracy: 650.0),
        pick: (_, gps, _) async {
          expect(gps?.accuracy, 650.0);
          return pin;
        },
        suggest: (mapped) async {
          expect(mapped.latitude, pin.latitude);
          return 'Rua Escolhida';
        },
        save:
            ({
              required label,
              required street,
              required reference,
              required zoneId,
              latitude,
              longitude,
            }) async {
              return address = DeliveryAddress(
                id: 'test',
                label: label,
                street: street,
                reference: reference,
                zoneId: zoneId,
                latitude: latitude,
                longitude: longitude,
              );
            },
      ),
    );
    await tester.tap(find.text('Usar a minha localização'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajustar no mapa'));
    await tester.pumpAndSettle();
    expect(find.text('Rua Escolhida'), findsOneWidget);
    expect(find.textContaining('Ponto confirmado no mapa'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Referência'),
      'Perto da escola',
    );
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Namibe').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(address?.latitude, pin.latitude);
    expect(address?.longitude, pin.longitude);
  });

  testWidgets('ignores an accurate GPS fix outside Namibe', (tester) async {
    var streetCalls = 0;
    await tester.pumpWidget(
      testDialog(
        capture: () async =>
            (latitude: -8.8383, longitude: 13.2344, accuracy: 9.0),
        suggest: (_) async {
          streetCalls++;
          return 'Rua fora da província';
        },
      ),
    );
    await tester.tap(find.text('Usar a minha localização'));
    await tester.pumpAndSettle();
    expect(find.textContaining('posição fora do Namibe'), findsOneWidget);
    expect(find.text('Retirar ponto GPS'), findsNothing);
    expect(streetCalls, 0);
  });

  testWidgets('picker requires deliberate selection on a mobile-width screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AddressLocationPicker(showTiles: false)),
      ),
    );
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Confirmar ponto');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    final mark = find.text('Marcar no centro do mapa');
    await tester.ensureVisible(mark);
    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
