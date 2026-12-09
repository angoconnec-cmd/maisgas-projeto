import 'package:supabase_flutter/supabase_flutter.dart';

const orderProfilePhotoBucket = 'profile-avatars';
const orderMessagePageSize = 50;
const orderMessageMaxLength = 1000;

class OrderContact {
  const OrderContact({
    required this.canSend,
    required this.canCall,
    this.name,
    this.phone,
    this.avatarPath,
    this.plate,
  });

  factory OrderContact.fromJson(Map<String, dynamic> row) => OrderContact(
    canSend: row['can_send'] == true,
    canCall: row['can_call'] == true,
    name: row['name'] as String?,
    phone: row['can_call'] == true ? row['phone'] as String? : null,
    avatarPath: row['avatar_path'] as String?,
    plate: row['plate'] as String?,
  );

  final bool canSend;
  final bool canCall;
  final String? name;
  final String? phone;
  final String? avatarPath;
  final String? plate;

  String? get phoneForDialler {
    if (!canCall || phone == null) return null;
    final value = phone!.replaceAll(RegExp(r'[\s()\-]'), '');
    return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(value) ? value : null;
  }
}

class OrderMessage {
  const OrderMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
  });

  factory OrderMessage.fromJson(Map<String, dynamic> row) => OrderMessage(
    id: int.parse('${row['id']}'),
    senderId: row['sender_id'] as String,
    body: row['body'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
  );

  final int id;
  final String senderId;
  final String body;
  final DateTime createdAt;
}

abstract class OrderConversationRepository {
  String? get viewerId;

  Future<OrderContact> access(String orderId);
  Future<List<OrderMessage>> messages(String orderId, {int? beforeId});
  Future<void> send(String orderId, String text);
  Future<String> avatarUrl(String path);
}

class SupabaseOrderConversationRepository
    implements OrderConversationRepository {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  String? get viewerId => _client.auth.currentUser?.id;

  @override
  Future<OrderContact> access(String orderId) async {
    final row = await _client.rpc<Map<String, dynamic>>(
      'order_conversation_access',
      params: {'p_order_id': orderId},
    );
    return OrderContact.fromJson(row);
  }

  @override
  Future<List<OrderMessage>> messages(String orderId, {int? beforeId}) async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_order_messages',
      params: {
        'p_order_id': orderId,
        'p_before_id': beforeId,
        'p_limit': orderMessagePageSize,
      },
    );
    return rows
        .map((row) => OrderMessage.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> send(String orderId, String text) async {
    await _client.rpc(
      'send_order_message',
      params: {'p_order_id': orderId, 'p_body': text},
    );
  }

  @override
  Future<String> avatarUrl(String path) =>
      _client.storage.from(orderProfilePhotoBucket).createSignedUrl(path, 90);
}
