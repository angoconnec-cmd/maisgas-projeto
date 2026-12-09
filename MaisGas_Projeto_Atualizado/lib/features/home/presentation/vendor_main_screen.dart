import '../../android_install/android_install_offer.dart';
import '../../auth/presentation/account_access_gate.dart';
import '../../messages/presentation/admin_inbox_screen.dart';
import '../../../shared/widgets/account_menu.dart';
import '../../../core/services/driver_location_service.dart';
import '../../../shared/widgets/motion.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../../shared/widgets/app_update_button.dart';
import '../../orders/presentation/order_conversation_screen.dart';
import '../../orders/presentation/order_tracking_screen.dart';
import '../../profile/presentation/account_profile_screen.dart';
import '../../../shared/widgets/app_notice.dart';

class VendorMainScreen extends StatefulWidget {
  const VendorMainScreen({super.key});

  @override
  State<VendorMainScreen> createState() => _VendorMainScreenState();
}

class _VendorMainScreenState extends State<VendorMainScreen> {
  final _service = SupabaseDataService.instance;
  late Future<_Dashboard> _dashboard = _load();
  bool _busy = false;
  bool _refreshing = false;
  late final Timer _heartbeat;

  @override
  void initState() {
    super.initState();
    _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_refresh());
      }
    });
  }

  @override
  void dispose() {
    _heartbeat.cancel();
    DriverLocationService.instance.stop();
    super.dispose();
  }

  Future<_Dashboard> _load() async {
    try {
      return await _loadDashboard();
    } on PostgrestException {
      if (mounted) await AccountAccessGate.verifyBeforeAccessError(context);
      rethrow;
    }
  }

  Future<_Dashboard> _loadDashboard() async {
    final driver = await _service.fetchDriver();
    if (driver == null || driver['approval_status'] != 'approved') {
      if (mounted) await AccountAccessGate.verifyBeforeAccessError(context);
      return (
        driver: driver,
        zones: <DeliveryZone>[],
        orders: <Map<String, dynamic>>[],
        offers: <Map<String, dynamic>>[],
      );
    }
    final zone = driver['operating_zone_id'] as String?;
    final online = driver['online'] == true;
    if (online) await _service.heartbeatDriver();
    final zones = await _service.fetchZones(activeOnly: false);
    final orders = await _service.fetchAssignedOrders();
    if (!orders.any((order) => order['status'] == 'on_the_way'))
      await DriverLocationService.instance.stop();
    final offers = online && zone != null
        ? await _service.fetchOffers(zone)
        : <Map<String, dynamic>>[];
    return (driver: driver, zones: zones, orders: orders, offers: offers);
  }

  Future<void> _refresh() async {
    if (_busy || _refreshing) return;
    _refreshing = true;
    setState(() => _dashboard = _load());
    try {
      await _dashboard;
    } catch (_) {
      // The FutureBuilder displays non-account errors and a retry action.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _change(Future<bool> Function() action, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!await action() && mounted) _message(failure);
    } on PostgrestException catch (error) {
      if (mounted && error.message == 'profile_incomplete') {
        _message(
          'Complete o telefone e a fotografia do perfil para receber novos pedidos.',
        );
        await openProfileEditor(context);
      } else if (mounted) {
        _message(failure);
      }
    } catch (_) {
      if (mounted) _message(failure);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  void _message(String text, {AppNoticeTone tone = AppNoticeTone.error}) =>
      AppNotice.show(context, text, tone: tone);

  Future<bool> _deliver(String orderId) async {
    final delivered = await showDialog<bool>(
      context: context,
      builder: (_) => _DeliveryDialog(orderId: orderId),
    );
    if (mounted && delivered == true)
      _message('Entrega concluída.', tone: AppNoticeTone.success);
    return delivered ?? true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: AccountMenu(
      isDriver: true,
      onProfile: () => openProfileEditor(context),
      onInbox: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const AdminInboxScreen()),
      ),
    ),
    appBar: AppBar(
      leading: const AccountMenuButton(),
      title: const Text('Entregas'),
      actions: const [AdminInboxButton(), AppUpdateButton()],
    ),
    body: FutureBuilder(
      future: _dashboard,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const Text('Erro ao carregar. Tentar novamente'),
            ),
          );
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final data = snapshot.data!;
        final driver = data.driver;
        if (driver == null || driver['approval_status'] != 'approved') {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'É necessária uma conta de entregador aprovada para receber pedidos.',
                  ),
                  TextButton(
                    onPressed: _refresh,
                    child: const Text('Atualizar'),
                  ),
                ],
              ),
            ),
          );
        }
        final zone = driver['operating_zone_id'] as String?;
        final online = driver['online'] == true;
        final zones = data.zones;
        final selected = zones.any((item) => item.id == zone) ? zone : null;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              const AndroidInstallOffer(),
              DropdownButtonFormField<String>(
                key: ValueKey(selected),
                initialValue: selected,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Zona de trabalho',
                ),
                items: zones
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.id,
                        child: Text(item.name),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null)
                          _change(
                            () => _service.setDriverZone(value),
                            'Não foi possível alterar a zona.',
                          );
                      },
              ),
              SwitchListTile(
                title: const Text('Disponível para entregas'),
                value: online,
                onChanged: _busy || (!online && selected == null)
                    ? null
                    : (value) => _change(
                        () => _service.setDriverOnline(value),
                        'Não foi possível alterar a disponibilidade.',
                      ),
              ),
              const SizedBox(height: 16),
              Text(
                'Pedidos atribuídos (${data.orders.length})',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (data.orders.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Ainda não tem pedidos atribuídos.'),
                ),
              ...data.orders.map(_assignedCard),
              for (final order in data.orders.where(
                (o) => o['status'] == 'on_the_way',
              ))
                OutlinedButton.icon(
                  icon: const Icon(Icons.my_location),
                  label: const Text('Partilhar GPS desta entrega'),
                  onPressed: () async {
                    try {
                      await DriverLocationService.instance.start(
                        order['id'] as String,
                      );
                      if (mounted)
                        _message(
                          'GPS ativo. A notificação indica a partilha durante a entrega.',
                          tone: AppNoticeTone.success,
                        );
                    } catch (_) {
                      if (mounted)
                        _message(
                          'Ative o GPS e permita o acesso à localização.',
                          tone: AppNoticeTone.warning,
                        );
                    }
                  },
                ),
              const SizedBox(height: 20),
              Text(
                'Pedidos disponíveis (${data.offers.length})',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (data.offers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    online
                        ? 'Sem ofertas nesta zona.'
                        : 'Fique disponível para receber ofertas.',
                  ),
                ),
              for (final offer in data.offers)
                _DriverOrderCard(
                  key: ValueKey(offer['order_id']),
                  title: '${offer['product_name']} × ${offer['quantity']}',
                  details: '${offer['zone_name']} · ${offer['total']} Kz',
                  action: 'Aceitar',
                  onPressed: _busy
                      ? null
                      : () => _change(
                          () =>
                              _service.acceptOrder(offer['order_id'] as String),
                          'O pedido já não está disponível ou não pôde ser aceite.',
                        ),
                ),
            ],
          ),
        );
      },
    ),
  );

  Widget _assignedCard(Map<String, dynamic> order) {
    final id = order['id'] as String;
    final status = order['status'] as String;
    final next = switch (status) {
      'accepted' => 'buying',
      'buying' => 'on_the_way',
      _ => null,
    };
    final street = (order['address'] as Map?)?['street'] as String?;
    final reference = (order['address'] as Map?)?['reference'] as String?;
    final product = (order['products'] as Map?)?['name'];
    final details = [
      if (product != null) '$product × ${order['quantity']}',
      if (street != null) street,
      if (reference != null && reference.isNotEmpty) reference,
      '${order['total']} Kz',
    ].join(' · ');
    return _DriverOrderCard(
      key: ValueKey("$id-$status"),
      title: orderStatusLabel(status),
      details: details,
      contact: OrderContactCard(orderId: id, status: status, driverView: true),
      action: switch (next) {
        'buying' => 'Preparar',
        'on_the_way' => 'A caminho',
        _ => 'Concluir',
      },
      onPressed: _busy
          ? null
          : () => _change(
              () =>
                  next == null ? _deliver(id) : _service.advanceOrder(id, next),
              'Não foi possível atualizar o pedido.',
            ),
    );
  }
}

class _DriverOrderCard extends StatelessWidget {
  const _DriverOrderCard({
    super.key,
    required this.title,
    required this.details,
    required this.action,
    required this.onPressed,
    this.contact,
  });

  final Widget? contact;
  final String title;
  final String details;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => MotionEntry(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            Text(details),
            if (contact != null) ...[const SizedBox(height: 12), contact!],
            const SizedBox(height: 12),
            FilledButton(onPressed: onPressed, child: Text(action)),
          ],
        ),
      ),
    ),
  );
}

typedef _Dashboard = ({
  Map<String, dynamic>? driver,
  List<DeliveryZone> zones,
  List<Map<String, dynamic>> orders,
  List<Map<String, dynamic>> offers,
});

class _DeliveryDialog extends StatefulWidget {
  const _DeliveryDialog({required this.orderId});
  final String orderId;

  @override
  State<_DeliveryDialog> createState() => _DeliveryDialogState();
}

class _DeliveryDialogState extends State<_DeliveryDialog> {
  final _code = TextEditingController();
  XFile? _photo;
  String? _photoPath;
  String? _error;
  bool _valve = false;
  bool _seal = false;
  bool _busy = false;
  bool _locked = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (mounted && photo != null)
        setState(() {
          _photo = photo;
          _photoPath = null;
        });
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível abrir a câmara.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    final code = _code.text.trim();
    final photo = _photo;
    if (!_valve ||
        !_seal ||
        photo == null ||
        !RegExp(r'^\d{4}$').hasMatch(code)) {
      setState(
        () => _error =
            'Confirme a válvula e o selo, tire uma foto e introduza o código de 4 dígitos.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = SupabaseDataService.instance;
      final ext = photo.name.toLowerCase().split('.').last;
      final path = _photoPath ??= await service.uploadDeliveryPhoto(
        widget.orderId,
        await photo.readAsBytes(),
        RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext) ? ext : 'jpg',
        photo.mimeType,
      );
      final result = await service.completeDelivery(widget.orderId, code, path);
      if (!mounted) return;
      if (result == 'ok') {
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        _locked = result == 'locked';
        _error = switch (result) {
          'locked' => 'Limite de tentativas atingido.',
          'wrong_code' => 'Código incorreto.',
          _ => 'Não foi possível concluir a entrega.',
        };
      });
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Não foi possível concluir a entrega. Atualize o pedido antes de tentar novamente.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Concluir entrega'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CodeField(
            controller: _code,
            length: 4,
            label: 'Código informado pelo cliente',
            enabled: !_busy && !_locked,
            error: _error != null,
          ),
          CheckboxListTile(
            title: const Text('Válvula verificada'),
            value: _valve,
            onChanged: _busy
                ? null
                : (value) => setState(() => _valve = value ?? false),
          ),
          CheckboxListTile(
            title: const Text('Selo intacto'),
            value: _seal,
            onChanged: _busy
                ? null
                : (value) => setState(() => _seal = value ?? false),
          ),
          OutlinedButton.icon(
            onPressed: _busy || _locked ? null : _pickPhoto,
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(_photo == null ? 'Tirar foto' : 'Substituir foto'),
          ),
          if (_error != null) Text(_error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
        FilledButton(
          onPressed: _busy || _locked ? null : _complete,
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Confirmar'),
        ),
      ],
    ),
  );
}
