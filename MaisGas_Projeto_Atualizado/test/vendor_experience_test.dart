import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mais_gas/core/services/supabase_data_service.dart';
import 'package:mais_gas/features/home/presentation/vendor_main_screen.dart';
import 'package:mais_gas/features/orders/data/order_conversation_repository.dart';

const _id = 'abcd1234-a000-4000-8000-123456789abc';

class _Service extends Fake implements SupabaseDataService {
  bool online = false;
  bool available = true;
  bool zoneAuthorized = true;
  String? operatingZone = 'namibe';
  String approval = 'approved';
  String? stage;
  int acceptCalls = 0;
  int uploadCalls = 0;
  String? submittedCode;

  @override
  Future<Map<String, dynamic>> fetchDriver() async => {
    'approval_status': approval,
    'online': online,
    'operating_zone_id': operatingZone,
  };

  @override
  Future<List<DeliveryZone>> fetchZones({bool activeOnly = true}) async => [
    if (!activeOnly || zoneAuthorized)
      const DeliveryZone(id: 'namibe', name: 'Moçâmedes', deliveryFee: 1900),
  ];

  @override
  Future<bool> setDriverOnline(bool value) async {
    online = value;
    return true;
  }

  @override
  Future<bool> setDriverZone(String id) async {
    operatingZone = id;
    return true;
  }

  @override
  Future<bool> heartbeatDriver() async => true;

  @override
  Future<List<Map<String, dynamic>>> fetchOffers(String zoneId) async => [
    if (available && stage == null)
      {
        'order_id': _id, 'product_name': 'Sonangol 6 kg', 'quantity': 1,
        'zone_name': 'Moçâmedes', 'delivery_fee': 1900, 'total': 4300,
        'payment_method': 'cash',
        // Private fields must never render in the offer, even if a fixture provides them.
        'address': {'street': 'Rua de teste 49'}, 'phone': '+244900000111',
      },
  ];

  @override
  Future<bool> acceptOrder(String id) async {
    acceptCalls++;
    if (!available || id != _id) return false;
    stage = 'accepted';
    return true;
  }

  Map<String, dynamic> _order(String status) => {
    'id': _id,
    'quantity': 1,
    'total': 4300,
    'status': status,
    'products': {'name': 'Sonangol 6 kg'},
    'address': {
      'street': 'Rua de teste 49',
      'reference': 'Portão castanho',
      'lat': -15.1961,
      'lng': 12.1522,
    },
    'payment_method': 'cash',
    'created_at': '2026-12-09T11:00:00Z',
    'accepted_at': '2026-12-09T11:03:00Z',
    if (status == 'delivered') 'delivered_at': '2026-12-09T11:22:00Z',
  };

  @override
  Future<List<Map<String, dynamic>>> fetchAssignedOrders() async =>
      stage != null && stage != 'delivered' ? [_order(stage!)] : [];

  @override
  Future<bool> advanceOrder(String id, String status) async {
    expect(id, _id);
    stage = status;
    return true;
  }

  @override
  Future<String> uploadDeliveryPhoto(
    String orderId,
    Uint8List bytes,
    String extension,
    String? mimeType,
  ) async {
    expect(orderId, _id);
    expect(bytes, isNotEmpty);
    uploadCalls++;
    return 'proof.png';
  }

  @override
  Future<String> completeDelivery(
    String orderId,
    String code,
    String photoPath,
  ) async {
    expect(orderId, _id);
    expect(photoPath, 'proof.png');
    submittedCode = code;
    if (code != '4578') return 'wrong_code';
    stage = 'delivered';
    return 'ok';
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDriverHistory() async =>
      stage == 'delivered' ? [_order(stage!)] : [];
}

class _Contacts extends Fake implements OrderConversationRepository {
  final requested = <String>[];
  @override
  Future<OrderContact> access(String id) async {
    requested.add(id);
    return const OrderContact(
      canSend: true,
      canCall: true,
      phone: '+244900000111',
    );
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Service service,
  _Contacts contacts, {
  bool reducedMotion = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      builder: (_, child) => MediaQuery(
        data: MediaQueryData.fromView(
          tester.view,
        ).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: VendorMainScreen(
        service: service,
        conversations: contacts,
        showMapTiles: false,
        takeProofPhoto: () async => XFile.fromData(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jVtUAAAAASUVORK5CYII=',
          ),
          name: 'proof.png',
          mimeType: 'image/png',
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label).last;
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'only admin-authorised zones are shown even if a zone was saved earlier',
    (tester) async {
      final service = _Service()..zoneAuthorized = false;
      await _mount(tester, service, _Contacts());
      expect(
        find.text(
          'Ainda não há zonas autorizadas no Namibe. Actualize ou contacte a equipa.',
        ),
        findsOneWidget,
      );
      expect(find.text('Moçâmedes'), findsNothing);
      final button = tester.widget<FilledButton>(
        find
            .ancestor(
              of: find.text('Ficar disponível'),
              matching: find.byType(FilledButton),
            )
            .first,
      );
      expect(button.onPressed, isNull);
    },
  );

  testWidgets(
    'the first driver can select an authorised zone with no one online',
    (tester) async {
      final service = _Service()..operatingZone = null;
      await _mount(tester, service, _Contacts());
      final dropdown = find.byType(DropdownButtonFormField<String>);
      await Scrollable.ensureVisible(tester.element(dropdown), alignment: .4);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await _tap(tester, 'Moçâmedes');
      expect(service.operatingZone, 'namibe');
      expect(service.online, isFalse);
      await _tap(tester, 'Ficar disponível');
      expect(service.online, isTrue);
      expect(find.text('À espera de pedidos'), findsOneWidget);
    },
  );

  testWidgets(
    'driver flow preserves contact scope, proof, retries, and confirmed history',
    (tester) async {
      final service = _Service();
      final contacts = _Contacts();
      await _mount(tester, service, contacts);
      expect(find.text('Indisponível'), findsOneWidget);
      await _tap(tester, 'Ficar disponível');
      expect(find.text('À espera de pedidos'), findsOneWidget);
      await _tap(tester, 'Pedidos');
      await _tap(tester, 'Ver oferta');
      expect(find.text('Taxa de entrega: 1.900 Kz'), findsOneWidget);
      expect(find.text('Direcções no Google Maps'), findsNothing);
      expect(find.text('Rua de teste 49'), findsNothing);
      expect(find.text('+244900000111'), findsNothing);
      expect(contacts.requested, isEmpty);
      expect(service.acceptCalls, 0);
      await _tap(tester, 'Aceitar pedido');
      expect(service.acceptCalls, 1);
      expect(find.text('Rua de teste 49'), findsOneWidget);
      expect(contacts.requested, everyElement(_id));
      await _tap(tester, 'Começar a preparar');
      await _tap(tester, 'Sair para entrega');
      expect(find.text('Partilhar GPS'), findsOneWidget);
      await _tap(tester, 'Abrir navegação');
      expect(find.text('Navegação no +Gás'), findsOneWidget);
      expect(find.text('Direcções no Google Maps'), findsOneWidget);
      expect(find.text('Referência: Portão castanho'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'Confirmar entrega');
      await _tap(tester, 'Registar entrega');
      expect(find.text('Entrega ainda não confirmada'), findsOneWidget);
      expect(service.uploadCalls, 0);
      await _tap(tester, 'Válvula verificada');
      await _tap(tester, 'Selo intacto');
      await _tap(tester, 'Tirar foto');
      final code = find.byType(EditableText).last;
      await tester.ensureVisible(code);
      await tester.enterText(code, '0000');
      await _tap(tester, 'Registar entrega');
      expect(find.textContaining('Código incorrecto'), findsOneWidget);
      await tester.ensureVisible(code);
      await tester.enterText(code, '4578');
      await _tap(tester, 'Registar entrega');
      expect(service.uploadCalls, 1);
      expect(service.submittedCode, '4578');
      expect(find.text('Entrega concluída'), findsOneWidget);
      await _tap(tester, 'Voltar à operação');
      await _tap(tester, 'Histórico');
      await _tap(tester, 'Ver detalhes');
      expect(find.text('Entregue'), findsOneWidget);
    },
  );

  testWidgets('a stale offer cannot open the private order detail', (
    tester,
  ) async {
    final service = _Service()..online = true;
    final contacts = _Contacts();
    await _mount(tester, service, contacts, reducedMotion: true);
    await _tap(tester, 'Pedidos');
    await _tap(tester, 'Ver oferta');
    service.available = false;
    await _tap(tester, 'Aceitar pedido');
    expect(find.textContaining('já não está disponível'), findsOneWidget);
    expect(find.text('Rua de teste 49'), findsNothing);
    expect(contacts.requested, isEmpty);
    expect(find.text('Sem ofertas de momento'), findsOneWidget);
  });

  testWidgets('an assigned order can be resumed from home', (tester) async {
    final service = _Service()..stage = 'buying';
    final contacts = _Contacts();
    await _mount(tester, service, contacts);
    expect(find.text('Em entrega'), findsOneWidget);
    await _tap(tester, 'Abrir entrega');
    expect(find.text('Sair para entrega'), findsOneWidget);
    expect(find.textContaining('Etapa 2 de 3'), findsOneWidget);
  });
}
