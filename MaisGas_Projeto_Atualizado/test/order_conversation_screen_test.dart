import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/orders/data/order_conversation_repository.dart';
import 'package:mais_gas/features/orders/presentation/order_conversation_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Repository implements OrderConversationRepository {
  @override
  String? viewerId = 'cliente';
  bool available = true;
  bool writable = true;
  final history = <OrderMessage>[];
  final sent = <String>[];

  @override
  Future<OrderContact> access(String orderId) async {
    if (!available) {
      throw const PostgrestException(message: 'forbidden', code: '42501');
    }
    return OrderContact(
      canSend: writable,
      canCall: writable,
      name: 'Contacto de teste',
      phone: '+244923000000',
    );
  }

  @override
  Future<List<OrderMessage>> messages(String orderId, {int? beforeId}) async =>
      history.reversed
          .where((m) => beforeId == null || m.id < beforeId)
          .take(orderMessagePageSize)
          .toList();

  @override
  Future<void> send(String orderId, String text) async {
    sent.add(text);
    history.add(
      OrderMessage(
        id: history.length + 1,
        senderId: viewerId!,
        body: text,
        createdAt: DateTime.utc(2026, 12, 9, 10),
      ),
    );
  }

  @override
  Future<String> avatarUrl(String path) => throw UnimplementedError();
}

Widget _chat(_Repository repo) => MaterialApp(
  home: OrderConversationScreen(
    orderId: 'teste',
    repository: repo,
    refreshEvery: const Duration(hours: 1),
  ),
);

void main() {
  testWidgets(
    'send, retain history on closure and remove it upon access denial',
    (tester) async {
      final repo = _Repository();
      await tester.pumpWidget(_chat(repo));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('investigar uma irregularidade'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), '   Estou no portão. ');
      await tester.tap(find.byTooltip('Enviar mensagem'));
      await tester.pumpAndSettle();
      expect(repo.sent, ['Estou no portão.']);
      expect(find.text('Estou no portão.'), findsOneWidget);
      repo.writable = false;
      await tester.tap(find.byTooltip('Actualizar conversa'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip('Ligar'), findsNothing);
      expect(find.text('Estou no portão.'), findsOneWidget);
      repo.available = false;
      await tester.tap(find.byTooltip('Actualizar conversa'));
      await tester.pumpAndSettle();
      expect(find.text('Estou no portão.'), findsNothing);
    },
  );

  testWidgets(
    'rechecks call authorization and waits for the user to open the dialler',
    (tester) async {
      final repo = _Repository();
      final launched = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderContactCard(
              orderId: 'teste',
              status: 'accepted',
              driverView: true,
              repository: repo,
              dialler: (uri) async {
                launched.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mensagens'), findsOneWidget);
      await tester.tap(find.text('Ligar'));
      await tester.pumpAndSettle();
      expect(launched, isEmpty);
      await tester.tap(find.text('Abrir telefone'));
      await tester.pumpAndSettle();
      expect(launched, [Uri.parse('tel:+244923000000')]);
      repo.writable = false;
      await tester.tap(find.text('Ligar'));
      await tester.pumpAndSettle();
      expect(launched, hasLength(1));
      expect(find.text('Abrir telefone'), findsNothing);
      expect(find.textContaining('não está disponível'), findsOneWidget);
    },
  );

  test('invalid numbers never make dialler links', () {
    expect(
      const OrderContact(
        canCall: true,
        canSend: true,
        phone: '+244923000000?x=1',
      ).phoneForDialler,
      isNull,
    );
  });
}
