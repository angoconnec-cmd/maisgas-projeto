import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'order_tracking_screen.dart';

class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  late Future<List<Map<String, dynamic>>> _ordersFuture;

  @override
  void initState() {
    super.initState();
    _ordersFuture = _loadOrders();
  }

  Future<List<Map<String, dynamic>>> _loadOrders() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return [];
    final rows = await Supabase.instance.client
        .from('orders')
        .select('id, total, status, quantity, created_at, products(name, size)')
        .eq('customer_id', user.id)
        .order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  bool _isActive(String status) =>
      !{'delivered', 'cancelled', 'completed', 'out_of_stock'}.contains(status);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121212),
        elevation: 0,
        title: const Text(
          'Meus Pedidos',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 28,
          ),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _ordersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFFFF6D00)),
            );
          if (snapshot.hasError)
            return _message(
              'Não foi possivel carregar os pedidos.',
              () => setState(() => _ordersFuture = _loadOrders()),
            );
          final orders = snapshot.data ?? [];
          final active = orders
              .where((order) => _isActive('${order['status']}'))
              .toList();
          final previous = orders
              .where((order) => !_isActive('${order['status']}'))
              .toList();
          if (orders.isEmpty)
            return _message(
              'Ainda nao tem pedidos.',
              () => setState(() => _ordersFuture = _loadOrders()),
            );
          return RefreshIndicator(
            onRefresh: () async =>
                setState(() => _ordersFuture = _loadOrders()),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              children: [
                if (active.isNotEmpty) ...[
                  const Text(
                    'Em curso',
                    style: TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...active.map((order) => _buildOrderCard(order, true)),
                ],
                if (previous.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const Text(
                    'Anteriores',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...previous.map((order) => _buildOrderCard(order, false)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _message(String text, VoidCallback retry) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.inventory_2_outlined, color: Colors.grey, size: 44),
        const SizedBox(height: 12),
        Text(text, style: const TextStyle(color: Colors.white)),
        TextButton(onPressed: retry, child: const Text('Atualizar')),
      ],
    ),
  );

  Widget _buildOrderCard(Map<String, dynamic> order, bool active) {
    final product = order['products'] as Map<String, dynamic>?;
    final status = '${order['status']}';
    final title = product?['name'] ?? 'Pedido de gas';
    final size = product?['size'] == null ? '' : ' · ${product?['size']}kg';
    return MotionEntry(
      key: ValueKey(order['id']),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    OrderTrackingScreen(orderId: order['id'] as String),
              ),
            );
            if (mounted) setState(() => _ordersFuture = _loadOrders());
          },
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0x1AFF6D00)
                            : Colors.white10,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        active
                            ? Icons.local_shipping_outlined
                            : Icons.inventory_2_outlined,
                        color: active ? const Color(0xFFFF6D00) : Colors.grey,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '$title$size',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    MotionValue(
                      kwanzas(order['total'] as num),
                      style: TextStyle(
                        color: active ? const Color(0xFFFF6D00) : Colors.grey,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                MotionValue(
                  orderStatusLabel(status),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
                if (active)
                  TweenAnimationBuilder<double>(
                    tween: Tween(
                      end: switch (status) {
                        'accepted' => .35,
                        'buying' => .6,
                        'on_the_way' => .85,
                        _ => .1,
                      },
                    ),
                    duration: motion(context, 320),
                    builder: (_, v, __) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(
                        value: v,
                        semanticsLabel: orderStatusLabel(status),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  '${order['quantity']} botija(s) · Pedido #${order['id'].toString().substring(0, 8)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
