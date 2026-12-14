import 'package:supabase_flutter/supabase_flutter.dart';

import 'dart:typed_data';

class GasProduct {
  const GasProduct({
    required this.id,
    required this.name,
    required this.size,
    required this.price,
  });

  final String id;
  final String name;
  final int size;
  final int price;

  factory GasProduct.fromMap(Map<String, dynamic> map) => GasProduct(
    id: map['id'] as String,
    name: map['name'] as String,
    size: (map['size'] as num).toInt(),
    price: (map['price'] as num).toInt(),
  );
}

class DeliveryAddress {
  const DeliveryAddress({
    required this.id,
    required this.label,
    required this.street,
    required this.reference,
    required this.zoneId,
    this.latitude,
    this.longitude,
  });
  final String id;
  final String label;
  final String street;
  final String reference;
  final String zoneId;
  final double? latitude;
  final double? longitude;

  factory DeliveryAddress.fromMap(Map<String, dynamic> map) => DeliveryAddress(
    id: map['id'].toString(),
    label: map['label'] as String? ?? 'Morada',
    street: map['street'] as String? ?? '',
    reference: map['reference'] as String? ?? '',
    zoneId: map['zone_id'] as String,
    latitude: (map['lat'] as num?)?.toDouble(),
    longitude: (map['lng'] as num?)?.toDouble(),
  );
}

class DeliveryZone {
  const DeliveryZone({
    required this.id,
    required this.name,
    required this.deliveryFee,
  });
  final String id;
  final String name;
  final int deliveryFee;
  factory DeliveryZone.fromMap(Map<String, dynamic> map) => DeliveryZone(
    id: map['id'].toString(),
    name: map['name'] as String? ?? '',
    deliveryFee: (map['delivery_fee'] as num?)?.toInt() ?? 0,
  );
}

typedef DeliverySelection = ({DeliveryAddress address, DeliveryZone zone});

class SupabaseDataService {
  SupabaseDataService._();

  static final instance = SupabaseDataService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<GasProduct>> fetchProducts() async {
    final rows = await _client
        .from('products')
        .select('id, name, size, price')
        .eq('active', true)
        .order('size');
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(GasProduct.fromMap)
        .toList();
  }

  Future<List<DeliveryAddress>> fetchAddresses() async {
    final user = _client.auth.currentUser;
    if (user == null)
      throw const AuthException('Inicie sessão para ver as suas moradas.');
    final rows = await _client
        .from('addresses')
        .select()
        .eq('customer_id', user.id)
        .eq('saved', true)
        .order('created_at');
    return (rows as List)
        .map((row) => DeliveryAddress.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<DeliveryAddress> addAddress({
    required String label,
    required String street,
    required String reference,
    required String zoneId,
    double? latitude,
    double? longitude,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null)
      throw const AuthException('Inicie sessão para guardar uma morada.');
    final row = await _client
        .from('addresses')
        .insert({
          'customer_id': user.id,
          'zone_id': zoneId,
          'saved': true,
          'label': label,
          'street': street,
          'reference': reference,
          'lat': latitude,
          'lng': longitude,
        })
        .select()
        .single();
    return DeliveryAddress.fromMap(Map<String, dynamic>.from(row));
  }

  Future<List<DeliveryZone>> fetchZones({bool activeOnly = true}) async {
    final query = _client
        .from('zones')
        .select('id,name,delivery_fee')
        .eq('province', 'Namibe')
        .neq('availability', 'unavailable');
    const pilotZone = String.fromEnvironment('MAIS_GAS_ZONE');
    final scoped = pilotZone.isEmpty ? query : query.eq('id', pilotZone);
    final rows = await (activeOnly ? scoped.eq('active', true) : scoped).order(
      'name',
    );
    return rows.map(DeliveryZone.fromMap).toList();
  }

  Future<bool> hasOnlineDriversInZone(String zoneId) => _client.rpc<bool>(
    'has_online_drivers_in_zone',
    params: {'p_zone_id': zoneId},
  );

  Future<bool> heartbeatDriver() => _client.rpc<bool>('heartbeat_driver');

  Future<bool> publishDriverPresence({
    required double latitude,
    required double longitude,
  }) => _client.rpc<bool>(
    'publish_driver_presence',
    params: {'p_latitude': latitude, 'p_longitude': longitude},
  );

  Future<List<Map<String, dynamic>>> fetchOnlineDrivers({
    required double latitude,
    required double longitude,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_online_drivers',
      params: {'p_latitude': latitude, 'p_longitude': longitude},
    );
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<String> createOrder({
    required GasProduct product,
    required int quantity,
    required String addressId,
  }) async {
    return await _client.rpc<String>(
      'create_order',
      params: {
        'p_product_id': product.id,
        'p_quantity': quantity,
        'p_address_id': addressId,
        'p_payment': 'cash',
      },
    );
  }

  Stream<List<Map<String, dynamic>>> watchOrder(String orderId) =>
      _client.from('orders').stream(primaryKey: ['id']).eq('id', orderId);

  Stream<List<Map<String, dynamic>>> watchCustomerOrders() {
    final user = _client.auth.currentUser;
    if (user == null) return Stream.value([]);
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('customer_id', user.id)
        .order('created_at', ascending: false);
  }

  Future<String?> fetchDeliveryCode(String orderId) => _client.rpc<String?>(
    'get_order_delivery_code',
    params: {'p_order_id': orderId},
  );

  Future<Map<String, dynamic>?> fetchCounterparty(String orderId) => _client
      .rpc('order_counterparty', params: {'p_order_id': orderId})
      .maybeSingle();

  Future<bool> rateOrder(String orderId, int rating) => _client.rpc<bool>(
    'submit_order_rating',
    params: {'p_order_id': orderId, 'p_rating': rating},
  );

  Future<void> saveDriverLocation({
    required String orderId,
    required double latitude,
    required double longitude,
  }) async {
    await _client.rpc<bool>(
      'publish_driver_location',
      params: {
        'p_order_id': orderId,
        'p_latitude': latitude,
        'p_longitude': longitude,
      },
    );
  }

  Future<Map<String, dynamic>?> fetchDriver() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return _client
        .from('drivers')
        .select('approval_status,online,operating_zone_id')
        .eq('id', user.id)
        .maybeSingle();
  }

  Future<bool> setDriverZone(String zoneId) => _client.rpc<bool>(
    'set_driver_operating_zone',
    params: {'p_zone_id': zoneId},
  );

  Future<bool> setDriverOnline(bool online) =>
      _client.rpc<bool>('set_driver_online', params: {'p_online': online});

  Future<List<Map<String, dynamic>>> fetchAssignedOrders() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    return _client
        .from('orders')
        .select(
          'id,quantity,total,status,address,payment_method,products(name,size)',
        )
        .eq('driver_id', user.id)
        .inFilter('status', ['accepted', 'buying', 'on_the_way'])
        .order('created_at');
  }

  Future<List<Map<String, dynamic>>> fetchDriverHistory() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    return _client
        .from('orders')
        .select(
          'id,quantity,total,delivery_fee,status,payment_method,created_at,accepted_at,delivered_at,products(name)',
        )
        .eq('driver_id', user.id)
        .inFilter('status', ['delivered', 'cancelled', 'out_of_stock'])
        .order('created_at', ascending: false)
        .limit(50);
  }

  Future<List<Map<String, dynamic>>> fetchOffers(String zoneId) async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_driver_offers',
      params: {'p_zone_id': zoneId},
    );
    return rows.cast<Map<String, dynamic>>();
  }

  Future<bool> acceptOrder(String orderId) =>
      _client.rpc<bool>('accept_order', params: {'p_order_id': orderId});

  Future<bool> advanceOrder(String orderId, String status) => _client.rpc<bool>(
    'advance_delivery',
    params: {'p_order_id': orderId, 'p_next_status': status},
  );

  Future<String> uploadDeliveryPhoto(
    String orderId,
    Uint8List bytes,
    String extension,
    String? mimeType,
  ) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Inicie sessão novamente.');
    final path =
        '${user.id}/$orderId/${DateTime.now().microsecondsSinceEpoch}.$extension';
    await _client.storage
        .from('delivery-proofs')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType),
        );
    return path;
  }

  Future<String> completeDelivery(
    String orderId,
    String code,
    String photoPath,
  ) => _client.rpc<String>(
    'complete_delivery',
    params: {
      'p_order_id': orderId,
      'p_code': code,
      'p_valve': true,
      'p_seal': true,
      'p_photo_path': photoPath,
    },
  );
}
