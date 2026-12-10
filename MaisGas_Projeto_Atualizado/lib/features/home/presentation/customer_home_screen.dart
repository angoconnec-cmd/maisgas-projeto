import '../../../core/geo/delivery_destination.dart';
import '../../android_install/android_install_offer.dart';
import '../../messages/presentation/admin_inbox_screen.dart';
import '../../../shared/widgets/account_menu.dart';
import '../../../shared/widgets/live_delivery_map.dart';
import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';

import '../../../core/services/contact_profile_service.dart';
import '../../../core/services/supabase_data_service.dart';
import '../../../shared/widgets/app_update_button.dart';
import '../../orders/presentation/order_tracking_screen.dart';
import '../../orders/presentation/payment_selection_screen.dart';
import '../../profile/presentation/account_profile_screen.dart';
import 'addresses_screen.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final _service = SupabaseDataService.instance;
  late Future<List<GasProduct>> _products = _service.fetchProducts();
  late Stream<List<Map<String, dynamic>>> _orders = _service
      .watchCustomerOrders();
  DeliverySelection? _delivery;
  Future<bool>? _zonePresence;

  void _setDelivery(DeliverySelection? selection) {
    setState(() {
      _delivery = selection;
      _refreshPresence();
    });
  }

  void _refreshPresence() {
    final id = _delivery?.zone.id;
    _zonePresence = id == null ? null : _service.hasOnlineDriversInZone(id);
  }

  bool _openingCheckout = false;
  late Future<bool> _profileReady = ContactProfileService.instance.isComplete();

  Future<void> _editProfile() async {
    final saved = await openProfileEditor(context);
    if (saved && mounted) {
      setState(
        () => _profileReady = ContactProfileService.instance.isComplete(),
      );
    }
  }

  Future<void> _manageAddresses() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const AddressesScreen()),
    );
    if (mounted) _setDelivery(null);
  }

  Future<DeliverySelection?> _chooseAddress() async {
    final selection = await Navigator.push<DeliverySelection>(
      context,
      MaterialPageRoute(
        builder: (_) => AddressesScreen(
          pickOnly: true,
          initialAddressId: _delivery?.address.id,
        ),
      ),
    );
    if (mounted && selection != null) _setDelivery(selection);
    return selection;
  }

  Future<void> _startOrder(GasProduct product) async {
    if (_openingCheckout) return;
    _openingCheckout = true;
    try {
      final delivery = _delivery ?? await _chooseAddress();
      if (!mounted || delivery == null) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentSelectionScreen(
            product: product,
            quantity: 1,
            address: delivery.address,
            zone: delivery.zone,
          ),
        ),
      );
      if (mounted) setState(() => _orders = _service.watchCustomerOrders());
    } finally {
      _openingCheckout = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: AccountMenu(
      isDriver: false,
      onProfile: _editProfile,
      onAddresses: _manageAddresses,
      onInbox: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const AdminInboxScreen()),
      ),
    ),
    appBar: AppBar(
      leading: const AccountMenuButton(),
      title: const Text('+Gás'),
      actions: const [AdminInboxButton(), AppUpdateButton()],
    ),
    body: RefreshIndicator(
      onRefresh: () async {
        setState(() {
          _products = _service.fetchProducts();
          _profileReady = ContactProfileService.instance.isComplete();
          _orders = _service.watchCustomerOrders();
          _refreshPresence();
        });
        try {
          await _products;
        } catch (_) {
          /* Displayed by FutureBuilder. */
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Entrega de gás no Namibe',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 14),
          const AndroidInstallOffer(),
          FutureBuilder<bool>(
            future: _profileReady,
            builder: (context, snapshot) => snapshot.data == false
                ? Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_circle_outlined),
                      title: const Text('Completar perfil'),
                      subtitle: const Text(
                        'O telefone e a fotografia são necessários para fazer um pedido.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _editProfile,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(
                _delivery?.address.label ?? 'Escolher morada de entrega',
              ),
              subtitle: _delivery == null
                  ? null
                  : Text(_delivery!.address.street),
              trailing: const Icon(Icons.chevron_right),
              onTap: _chooseAddress,
            ),
          ),
          if (_zonePresence != null)
            FutureBuilder<bool>(
              key: ValueKey(_delivery?.zone.id),
              future: _zonePresence,
              builder: (context, snapshot) {
                final label = snapshot.connectionState != ConnectionState.done
                    ? 'A verificar disponibilidade…'
                    : snapshot.hasError
                    ? 'Não foi possível verificar a disponibilidade agora.'
                    : snapshot.data == true
                    ? 'Há entregadores online na tua zona.'
                    : 'De momento não há entregadores online na tua zona.';
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.delivery_dining_outlined, size: 19),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          StreamBuilder(
            stream: _orders,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _orders = _service.watchCustomerOrders()),
                  child: const Text('Voltar a carregar pedidos'),
                );
              }
              final order = snapshot.data
                  ?.where(
                    (order) => const {
                      'created',
                      'searching',
                      'accepted',
                      'buying',
                      'on_the_way',
                    }.contains(order['status']),
                  )
                  .firstOrNull;
              if (order == null) return const LiveDeliveryMap(compact: true);
              final colors = Theme.of(context).colorScheme;
              return Column(
                children: [
                  LiveDeliveryMap(
                    orderId: order['status'] == 'on_the_way'
                        ? order['id'] as String
                        : null,
                    driverId: order['driver_id'] as String?,
                    destination: deliveryDestination(order['address']),
                    compact: true,
                  ),
                  Card(
                    color: colors.primaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.delivery_dining),
                      title: const Text('Pedido em curso'),
                      subtitle: Text(
                        orderStatusLabel(order['status'] as String),
                      ),
                      trailing: const Text('Acompanhar'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => OrderTrackingScreen(
                            orderId: order['id'] as String,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            'Botijas e preços',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          FutureBuilder(
            future: _products,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _products = _service.fetchProducts()),
                  child: const Text('Voltar a carregar botijas'),
                );
              }
              final products = snapshot.data;
              if (products == null) return const SkeletonRows();
              if (products.isEmpty)
                return const Text('De momento não há botijas disponíveis.');
              return Column(
                children: [
                  for (final (index, product) in products.indexed)
                    MotionEntry(
                      key: ValueKey(product.id),
                      duration: 240 + index.clamp(0, 5) * 35,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          minTileHeight: 80,
                          leading: Image.asset(
                            'assets/images/botija.png',
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            semanticLabel: 'Imagem ilustrativa de uma botija',
                            errorBuilder: (context, error, stack) =>
                                const Icon(Icons.propane_tank_outlined),
                          ),
                          title: Text('${product.name} · ${product.size} kg'),
                          subtitle: MotionValue(kwanzas(product.price)),
                          trailing: const Icon(
                            Icons.add_shopping_cart_outlined,
                          ),
                          onTap: () => _startOrder(product),
                        ),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Imagem ilustrativa · Entregue o vasilhame vazio ao entregador.',
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
