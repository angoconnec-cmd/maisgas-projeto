import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/motion.dart';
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
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        surfaceTintColor: colors.background,
        foregroundColor: colors.primaryText,
        elevation: 0,
        title: Text(
          'Meus Pedidos',
          style: TextStyle(
            color: colors.primaryText,
            fontWeight: FontWeight.w900,
            fontSize: 28,
          ),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _ordersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return Center(
              child: CircularProgressIndicator(color: colors.primary),
            );
          if (snapshot.hasError)
            return _message(
              context,
              'Não foi possível carregar os pedidos.',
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
              context,
              'Ainda não tem pedidos.',
              () => setState(() => _ordersFuture = _loadOrders()),
            );
          return RefreshIndicator(
            onRefresh: () async =>
                setState(() => _ordersFuture = _loadOrders()),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              children: [
                if (active.isNotEmpty) ...[
                  Text(
                    'Em curso',
                    style: TextStyle(
                      color: colors.primaryText,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...active.map(
                    (order) => _buildOrderCard(context, order, true),
                  ),
                ],
                if (previous.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Anteriores',
                    style: TextStyle(
                      color: colors.primaryText,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...previous.map(
                    (order) => _buildOrderCard(context, order, false),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _message(BuildContext context, String text, VoidCallback retry) {
    final colors = context.appColors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inventory_2_outlined,
            color: colors.secondaryText,
            size: 44,
          ),
          const SizedBox(height: 12),
          Text(text, style: TextStyle(color: colors.primaryText)),
          TextButton(onPressed: retry, child: const Text('Actualizar')),
        ],
      ),
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    Map<String, dynamic> order,
    bool active,
  ) {
    final colors = context.appColors;
    final secondaryInk = Color.alphaBlend(
      colors.primaryText.withValues(alpha: .74),
      colors.surface,
    );
    final orangeInk = Color.alphaBlend(
      colors.primaryText.withValues(alpha: .40),
      colors.primary,
    );
    final product = order['products'] as Map<String, dynamic>?;
    final status = '${order['status']}';
    final title = product?['name'] ?? 'Pedido de gás';
    final size = product?['size'] == null ? '' : ' · ${product?['size']}kg';
    return MotionEntry(
      key: ValueKey(order['id']),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: colors.outline),
          ),
          clipBehavior: Clip.antiAlias,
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
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: active
                              ? colors.primary.withValues(alpha: .12)
                              : colors.outline,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          active
                              ? Icons.local_shipping_outlined
                              : Icons.inventory_2_outlined,
                          color: active ? orangeInk : secondaryInk,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '$title$size',
                          style: TextStyle(
                            color: colors.primaryText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      MotionValue(
                        kwanzas(order['total'] as num),
                        style: TextStyle(
                          color: active ? orangeInk : secondaryInk,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  MotionValue(
                    orderStatusLabel(status),
                    style: TextStyle(
                      color: colors.primaryText,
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
                          color: colors.primary,
                          backgroundColor: colors.outline,
                          borderRadius: BorderRadius.circular(4),
                          semanticsLabel: orderStatusLabel(status),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    '${order['quantity']} botija(s) · Pedido #${order['id'].toString().substring(0, 8)}',
                    style: TextStyle(color: secondaryInk, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
