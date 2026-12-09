import 'package:supabase_flutter/supabase_flutter.dart';

const supportBodyLimit = 1000;

const supportCategories = <String, String>{
  'delay': 'Atraso na entrega',
  'no_show': 'Entregador não apareceu',
  'change_driver': 'Pedir outro entregador',
  'complaint': 'Fazer uma reclamação',
  'other': 'Outro assunto',
};

String supportStatusLabel(String status) => switch (status) {
  'open' => 'Aberto',
  'in_progress' => 'Em análise',
  'resolved' => 'Resolvido',
  _ => 'Estado indisponível',
};

String supportReference(String id) => id.length <= 8 ? id : id.substring(0, 8);

class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.body,
    required this.createdAt,
    required this.fromTeam,
  });

  factory SupportMessage.fromJson(Map<String, dynamic> row) => SupportMessage(
    id: row['id'].toString(),
    body: row['body'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
    fromTeam: row['from_team'] == true,
  );

  final String id;
  final String body;
  final DateTime createdAt;
  final bool fromTeam;
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.category,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.orderId,
    this.messages = const [],
  });

  factory SupportTicket.fromJson(Map<String, dynamic> row) {
    final messages =
        (row['messages'] as List<dynamic>? ?? const [])
            .map(
              (message) =>
                  SupportMessage.fromJson(message as Map<String, dynamic>),
            )
            .toList()
          ..sort((a, b) {
            final date = a.createdAt.compareTo(b.createdAt);
            return date == 0 ? a.id.compareTo(b.id) : date;
          });
    return SupportTicket(
      id: row['id'] as String,
      orderId: row['order_id'] as String?,
      category: row['category'] as String,
      status: row['status'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      messages: messages,
    );
  }

  final String id;
  final String category;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? orderId;
  final List<SupportMessage> messages;
  String get title => supportCategories[category] ?? 'Pedido de apoio';
  bool get canReply => status == 'open' || status == 'in_progress';
}

abstract interface class SupportRepository {
  String? get viewerId;
  Stream<String?> get viewerChanges;
  Future<List<SupportTicket>> listTickets();
  Future<SupportTicket> getTicket(String id);
  Future<String> createTicket(String category, String body, String? orderId);
  Future<void> reply(String id, String body);
}

class SupabaseSupportRepository implements SupportRepository {
  SupabaseClient get _client => Supabase.instance.client;
  @override
  String? get viewerId => _client.auth.currentUser?.id;
  @override
  Stream<String?> get viewerChanges => _client.auth.onAuthStateChange
      .map((event) => event.session?.user.id)
      .distinct();

  @override
  Future<List<SupportTicket>> listTickets() async {
    final rows = await _client.rpc<List<dynamic>>(
      'support_list_tickets',
      params: {'p_limit': 50},
    );
    return rows
        .map((row) => SupportTicket.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<SupportTicket> getTicket(String id) async {
    final row = await _client.rpc<Map<String, dynamic>>(
      'support_get_ticket',
      params: {'p_ticket_id': id},
    );
    return SupportTicket.fromJson(row);
  }

  @override
  Future<String> createTicket(String category, String body, String? orderId) =>
      _client.rpc<String>(
        'support_create_ticket',
        params: {'p_category': category, 'p_body': body, 'p_order_id': orderId},
      );

  @override
  Future<void> reply(String id, String body) async {
    await _client.rpc<String>(
      'support_reply',
      params: {'p_ticket_id': id, 'p_body': body},
    );
  }
}
