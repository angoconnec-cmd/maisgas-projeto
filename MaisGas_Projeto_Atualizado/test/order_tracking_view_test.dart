import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/orders/presentation/order_tracking_view.dart';

Widget fixture(
  String status, {
  bool reduced = false,
  bool wasAccepted = false,
  TextScaler scaler = TextScaler.noScaling,
}) => MaterialApp(
  home: Scaffold(
    body: MediaQuery(
      data: MediaQueryData(
        size: const Size(320, 690),
        disableAnimations: reduced,
        textScaler: scaler,
      ),
      child: OrderTrackingView(
        status: status,
        total: '1800.00',
        wasAccepted: wasAccepted,
        map: const Text('Mapa de teste'),
      ),
    ),
  ),
);

void main() {
  testWidgets('searching radar runs and stops once the order is accepted', (
    tester,
  ) async {
    await tester.pumpWidget(fixture('created'));
    expect(find.text('ETAPA 1 DE 5'), findsOneWidget);
    expect(find.byIcon(Icons.radar), findsWidgets);
    expect(find.text('Mapa de teste'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(fixture('accepted', wasAccepted: true));
    await tester.pumpAndSettle();
    expect(find.text('ETAPA 2 DE 5'), findsOneWidget);
    expect(find.text('Pedido aceite'), findsWidgets);
    expect(find.text('1.800 Kz'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'reduced motion settles and the mobile layout handles large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        fixture(
          'searching',
          reduced: true,
          scaler: const TextScaler.linear(1.6),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('ETAPA 1 DE 5'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('1.800 Kz'), 250);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('only the on-the-way state shows live map and step four', (
    tester,
  ) async {
    await tester.pumpWidget(fixture('on_the_way'));
    await tester.pumpAndSettle();
    expect(find.text('ETAPA 4 DE 5'), findsOneWidget);
    expect(find.text('Mapa de teste'), findsOneWidget);
    expect(find.text('Entrega no mapa'), findsOneWidget);
  });

  testWidgets('cancelled and out of stock never imply the delivery advanced', (
    tester,
  ) async {
    await tester.pumpWidget(fixture('cancelled'));
    await tester.pumpAndSettle();
    expect(find.text('PEDIDO ENCERRADO'), findsOneWidget);
    expect(find.text('Pedido aceite'), findsNothing);
    expect(find.text('A preparar a botija'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.pumpWidget(fixture('out_of_stock', wasAccepted: true));
    await tester.pumpAndSettle();
    expect(find.text('Sem stock'), findsWidgets);
    expect(find.text('Pedido aceite'), findsOneWidget);
    expect(find.text('Entregue'), findsNothing);
  });
}
