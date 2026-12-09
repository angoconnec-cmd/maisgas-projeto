import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/features/support/data/support_repository.dart';
import 'package:mais_gas/features/support/presentation/support_screen.dart';

final moment = DateTime.utc(2026, 12, 9, 18);
const order = '42ab7c99-caea-4511-94bc-529e79ca117e';
const ticket = '8bb6489e-db64-40b0-a0fc-8cad61edcb40';

class FakeSupport implements SupportRepository {
  final sessions = StreamController<String?>.broadcast(sync: true);
  String? user = 'customer-1';
  String status = 'in_progress';
  String category = 'delay';
  String? linkedOrder = order;
  bool returnTicket = true;
  ({String category, String body, String? orderId})? created;
  final replies = <String>[];
  Completer<List<SupportTicket>>? delayed;

  SupportTicket get data => SupportTicket(
    id: ticket,
    category: category,
    status: status,
    orderId: linkedOrder,
    createdAt: moment,
    updatedAt: moment,
    messages: [
      SupportMessage(
        id: 'first',
        body: 'A equipa recebeu a sua mensagem.',
        createdAt: moment,
        fromTeam: true,
      ),
      for (final item in replies)
        SupportMessage(
          id: item,
          body: item,
          createdAt: moment,
          fromTeam: false,
        ),
    ],
  );

  void switchTo(String? value) {
    user = value;
    sessions.add(value);
  }

  @override
  String? get viewerId => user;
  @override
  Stream<String?> get viewerChanges => sessions.stream;
  @override
  Future<List<SupportTicket>> listTickets() {
    if (delayed != null && user == 'customer-1') return delayed!.future;
    return Future.value(returnTicket ? [data] : []);
  }

  @override
  Future<SupportTicket> getTicket(String id) async => data;

  @override
  Future<String> createTicket(
    String selected,
    String body,
    String? orderId,
  ) async {
    created = (category: selected, body: body, orderId: orderId);
    category = selected;
    linkedOrder = orderId;
    return ticket;
  }

  @override
  Future<void> reply(String id, String body) async {
    replies.add(body);
  }
}

void main() {
  testWidgets(
    'driver change request uses the linked order and is not an automatic change',
    (tester) async {
      final repo = FakeSupport();
      addTearDown(repo.sessions.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SupportScreen(
            repository: repo,
            orderId: order,
            initialCategory: 'change_driver',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pedir outro entregador'), findsOneWidget);
      expect(find.textContaining('não muda automaticamente'), findsOneWidget);
      expect(find.textContaining('42ab7c99'), findsOneWidget);
      final send = find.text('Enviar ao apoio');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text('Escreva uma mensagem.'), findsOneWidget);
      expect(repo.created, isNull);
      await tester.enterText(
        find.byType(TextFormField),
        '  O entregador não chegou.  ',
      );
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(repo.created, (
        category: 'change_driver',
        body: 'O entregador não chegou.',
        orderId: order,
      ));
      expect(find.text('Pedido de apoio enviado à equipa.'), findsOneWidget);
      expect(find.text('Equipa +Gás'), findsOneWidget);
    },
  );

  testWidgets(
    'reads messages literally, replies and disables reply when resolved',
    (tester) async {
      final repo = FakeSupport();
      addTearDown(repo.sessions.close);
      await tester.pumpWidget(
        MaterialApp(home: SupportScreen(repository: repo)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atraso na entrega'));
      await tester.pumpAndSettle();
      expect(find.text('Em análise'), findsOneWidget);
      expect(find.text('Equipa +Gás'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '<img>alert</img>');
      final reply = find.text('Enviar resposta');
      await tester.ensureVisible(reply);
      await tester.tap(reply);
      await tester.pumpAndSettle();
      expect(repo.replies, ['<img>alert</img>']);
      expect(find.text('<img>alert</img>'), findsOneWidget);
      repo.status = 'resolved';
      await tester.tap(find.byTooltip('Actualizar apoio'));
      await tester.pumpAndSettle();
      expect(find.text('Resolvido'), findsOneWidget);
      expect(find.textContaining('está fechado'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets('late results for another account are never shown', (
    tester,
  ) async {
    final repo = FakeSupport()..delayed = Completer<List<SupportTicket>>();
    addTearDown(repo.sessions.close);
    await tester.pumpWidget(MaterialApp(home: SupportScreen(repository: repo)));
    await tester.pump();
    repo.returnTicket = false;
    repo.switchTo('other-user');
    await tester.pumpAndSettle();
    expect(find.text('Ainda não tem pedidos de apoio.'), findsOneWidget);
    repo.delayed!.complete([repo.data]);
    await tester.pumpAndSettle();
    expect(find.text('Atraso na entrega'), findsNothing);
    repo.switchTo(null);
    await tester.pumpAndSettle();
    expect(find.text('Inicie sessão para consultar o apoio.'), findsOneWidget);
    expect(find.text('Atraso na entrega'), findsNothing);
  });

  testWidgets('general support is available without linking an order', (
    tester,
  ) async {
    final repo = FakeSupport()..returnTicket = false;
    addTearDown(repo.sessions.close);
    await tester.pumpWidget(MaterialApp(home: SupportScreen(repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir pedido de apoio'));
    await tester.pumpAndSettle();
    expect(find.text('Fazer uma reclamação'), findsOneWidget);
    expect(find.text('Pedir outro entregador'), findsNothing);
    await tester.enterText(
      find.byType(TextFormField),
      'Gostaria de falar com a equipa.',
    );
    final send = find.text('Enviar ao apoio');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(repo.created?.orderId, isNull);
    expect(repo.created?.category, 'complaint');
  });
}
