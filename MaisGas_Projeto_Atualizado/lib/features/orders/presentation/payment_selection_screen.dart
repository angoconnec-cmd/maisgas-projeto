import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';

import '../../../core/services/contact_profile_service.dart';
import '../../../core/services/supabase_data_service.dart';
import '../../home/presentation/addresses_screen.dart';
import '../../profile/presentation/account_profile_screen.dart';
import 'order_confirmation_screen.dart';

class PaymentSelectionScreen extends StatefulWidget {
  const PaymentSelectionScreen({
    super.key,
    required this.product,
    required this.quantity,
    required this.address,
    required this.zone,
  });

  final GasProduct product;
  final int quantity;
  final DeliveryAddress address;
  final DeliveryZone zone;

  @override
  State<PaymentSelectionScreen> createState() => _PaymentSelectionScreenState();
}

class _PaymentSelectionScreenState extends State<PaymentSelectionScreen> {
  final _service = SupabaseDataService.instance;
  late GasProduct _product = widget.product;
  late int _quantity = widget.quantity;
  late DeliverySelection _delivery = (
    address: widget.address,
    zone: widget.zone,
  );
  bool _isSubmitting = false;

  Future<void> _chooseProduct() async {
    final products = _service.fetchProducts();
    final chosen = await showDialog<GasProduct>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Escolher botija'),
        children: [
          FutureBuilder(
            future: products,
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return const ListTile(
                  title: Text('Não foi possível carregar as botijas.'),
                );
              final items = snapshot.data;
              if (items == null) return const SkeletonRows();
              if (items.isEmpty)
                return const ListTile(title: Text('Sem botijas disponíveis.'));
              return Column(
                children: [
                  for (final product in items)
                    ListTile(
                      title: Text('${product.name} · ${product.size} kg'),
                      subtitle: MotionValue(kwanzas(product.price)),
                      onTap: () => Navigator.pop(dialogContext, product),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
    if (mounted && chosen != null) setState(() => _product = chosen);
  }

  Future<void> _chooseAddress() async {
    final selected = await Navigator.push<DeliverySelection>(
      context,
      MaterialPageRoute(
        builder: (_) => AddressesScreen(
          pickOnly: true,
          initialAddressId: _delivery.address.id,
        ),
      ),
    );
    if (mounted && selected != null) setState(() => _delivery = selected);
  }

  Future<void> _createOrder() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final orderId = await SupabaseDataService.instance.createOrder(
        product: _product,
        quantity: _quantity,
        addressId: _delivery.address.id,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OrderConfirmationScreen(orderId: orderId),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      if (isIncompleteContactProfile(error)) {
        final profileSaved = await openProfileEditor(context);
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        if (profileSaved) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Perfil completo. Pode confirmar o pedido.'),
            ),
          );
        }
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível confirmar. Consulte os seus pedidos antes de tentar novamente.',
          ),
        ),
      );
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = _product.price * _quantity;
    final fee = _delivery.zone.deliveryFee;
    return Scaffold(
      appBar: AppBar(title: const Text('Resumo do pedido')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.propane_tank_outlined),
                  title: Text('${_product.name} · ${_product.size} kg'),
                  subtitle: Text('${_product.price} Kz por botija'),
                  trailing: TextButton(
                    onPressed: _isSubmitting ? null : _chooseProduct,
                    child: const Text('Alterar'),
                  ),
                ),
                ListTile(
                  title: const Text('Quantidade'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PressFeedback(
                        child: IconButton(
                          tooltip: 'Diminuir quantidade',
                          onPressed: _isSubmitting || _quantity <= 1
                              ? null
                              : () => setState(() => _quantity--),
                          icon: const Icon(Icons.remove),
                        ),
                      ),
                      MotionValue('$_quantity'),
                      PressFeedback(
                        child: IconButton(
                          tooltip: 'Aumentar quantidade',
                          onPressed: _isSubmitting || _quantity >= 2
                              ? null
                              : () => setState(() => _quantity++),
                          icon: const Icon(Icons.add),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(_delivery.address.label),
                  subtitle: Text(
                    '${_delivery.address.street}\n${_delivery.zone.name}',
                  ),
                  trailing: TextButton(
                    onPressed: _isSubmitting ? null : _chooseAddress,
                    child: const Text('Alterar'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Subtotal'),
                  trailing: MotionValue(kwanzas(subtotal)),
                ),
                ListTile(
                  title: const Text('Taxa de entrega'),
                  trailing: MotionValue(kwanzas(fee)),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Total estimado'),
                  trailing: MotionValue(
                    kwanzas(subtotal + fee),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
          ),
          const ListTile(
            leading: Icon(Icons.payments_outlined),
            title: Text('Numerário na entrega'),
          ),
          const SizedBox(height: 16),
          SlideConfirm(
            label: 'Confirmar pedido',
            busy: _isSubmitting,
            confirm: _createOrder,
          ),
        ],
      ),
    );
  }
}
