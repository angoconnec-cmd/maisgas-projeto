import '../../android_install/android_install_offer.dart';
import '../../auth/presentation/account_access_gate.dart';
import '../../messages/presentation/admin_inbox_screen.dart';
import '../../../shared/widgets/account_menu.dart';
import '../../../core/services/driver_location_service.dart';
import '../../../shared/widgets/motion.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../orders/data/order_conversation_repository.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../../core/geo/delivery_destination.dart';
import '../../../shared/widgets/live_delivery_map.dart';
import '../../../shared/widgets/namibe_map.dart';
import '../../support/presentation/support_screen.dart';
import '../../support/data/support_repository.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../../shared/widgets/app_update_button.dart';
import '../../orders/presentation/order_conversation_screen.dart';
import '../../orders/presentation/order_tracking_screen.dart';
import '../../profile/presentation/account_profile_screen.dart';
import '../../../shared/widgets/app_notice.dart';

class VendorMainScreen extends StatefulWidget {
  const VendorMainScreen({
    super.key,
    this.service,
    this.conversations,
    this.takeProofPhoto,
    this.showMapTiles = true,
  });
  final SupabaseDataService? service;
  final OrderConversationRepository? conversations;
  final Future<XFile?> Function()? takeProofPhoto;
  final bool showMapTiles;

  @override
  State<VendorMainScreen> createState() => _VendorMainScreenState();
}

class _VendorMainScreenState extends State<VendorMainScreen> {
  late final _service = widget.service ?? SupabaseDataService.instance;
  late Future<_Dashboard> _dashboard = _load();
  int _tab = 0;
  String? _activeId;
  String? _sharingId;
  late Future<List<Map<String, dynamic>>> _history;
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
      await DriverLocationService.instance.stop();
      _sharingId = null;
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
    final zones = await _service.fetchZones();
    final orders = await _service.fetchAssignedOrders();
    final sharing = _sharingId;
    if (!orders.any(
      (order) => order['id'] == sharing && order['status'] == 'on_the_way',
    )) {
      await DriverLocationService.instance.stop();
      _sharingId = null;
    }
    final offers = online && zone != null && zones.any((z) => z.id == zone)
        ? await _service.fetchOffers(zone)
        : <Map<String, dynamic>>[];
    return (driver: driver, zones: zones, orders: orders, offers: offers);
  }

  Future<void> _refresh() async {
    if (_busy || _refreshing) return;
    _refreshing = true;
    setState(() {
      _dashboard = _load();
    });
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
      if (_refreshing) await _dashboard;
      if (!mounted) return;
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

  void _select(int index) {
    setState(() {
      if (index == 2 && _tab != 2) _history = _service.fetchDriverHistory();
      _tab = index;
      _activeId = null;
    });
  }

  void _openActive(String id) => setState(() {
    _tab = 1;
    _activeId = id;
  });

  void _open(Widget page) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => page));

  Future<bool> _deliver(Map<String, dynamic> order) async {
    final delivered = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _DeliveryDialog(
          orderId: order['id'] as String,
          total: _value(order['total']),
          payment: _payment(order['payment_method']),
          service: _service,
          takeProofPhoto: widget.takeProofPhoto,
        ),
      ),
    );
    if (mounted && delivered == true) {
      await DriverLocationService.instance.stop();
      if (!mounted) return true;
      setState(() {
        _sharingId = null;
        _activeId = null;
        _tab = 0;
      });
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: MotionEntry(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xff226840),
                  size: 54,
                ),
                const SizedBox(height: 14),
                Text(
                  'Entrega concluída',
                  textAlign: TextAlign.center,
                  style: Theme.of(sheet).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Pedido #${_ref(order['id'])} · ${_value(order['total'])}\nA conclusão foi registada pelo +Gás.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                _Primary(
                  label: 'Voltar à operação',
                  onPressed: () => Navigator.pop(sheet),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return true;
  }

  Future<bool> _shareLocation(String id) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await DriverLocationService.instance.start(id);
      if (!mounted) {
        await DriverLocationService.instance.stop();
        return false;
      }
      setState(() => _sharingId = id);
      _message(
        'Partilha iniciada. O mapa aparece quando recebermos uma posição.',
        tone: AppNoticeTone.success,
      );
      return true;
    } catch (_) {
      if (mounted)
        _message(
          'Active a localização e permita o acesso ao GPS.',
          tone: AppNoticeTone.warning,
        );
      return false;
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Dashboard>(
    future: _dashboard,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final approved = data?.driver?['approval_status'] == 'approved';
      final active = approved
          ? data!.orders.where((o) => o['id'] == _activeId).firstOrNull
          : null;
      return PopScope(
        canPop: _activeId == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && _activeId != null) _select(1);
        },
        child: Scaffold(
          backgroundColor: _background(context),
          drawer: AccountMenu(
            isDriver: true,
            onProfile: () => openProfileEditor(context),
            onInbox: () => _open(const AdminInboxScreen()),
          ),
          appBar: AppBar(
            backgroundColor: _background(context),
            leading: _activeId == null
                ? const AccountMenuButton()
                : BackButton(onPressed: () => _select(1)),
            title: Text(
              _activeId != null ? 'Entrega activa' : '+Gás · Entregador',
            ),
            actions: [
              IconButton(
                tooltip: 'Notificações',
                icon: const Icon(Icons.notifications_none_rounded),
                onPressed: approved ? () => _open(_notifications(data!)) : null,
              ),
              const AppUpdateButton(),
            ],
          ),
          bottomNavigationBar: approved
              ? NavigationBar(
                  selectedIndex: _tab,
                  indicatorColor:
                      Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xff5d3017)
                      : const Color(0xffffe4d1),
                  animationDuration: motion(context, 240),
                  onDestinationSelected: _select,
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard_rounded),
                      label: 'Início',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.inbox_outlined),
                      selectedIcon: Icon(Icons.inbox_rounded),
                      label: 'Pedidos',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.history),
                      label: 'Histórico',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.person_outline),
                      selectedIcon: Icon(Icons.person),
                      label: 'Perfil',
                    ),
                  ],
                )
              : null,
          body: !approved
              ? Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: snapshot.hasError
                          ? _Tile(
                              icon: Icons.cloud_off_outlined,
                              title: 'Não foi possível carregar',
                              description:
                                  'Verifique a ligação à internet e tente novamente.',
                              action: 'Tentar novamente',
                              onTap: _refresh,
                            )
                          : data == null
                          ? const SkeletonRows()
                          : _Tile(
                              icon: Icons.verified_user_outlined,
                              title: 'Verificação do entregador',
                              description:
                                  'É necessária uma conta de entregador aprovada para receber pedidos.',
                              action: 'Verificar estado',
                              onTap: _refresh,
                            ),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () async {
                    if (_tab == 2)
                      setState(() {
                        _history = _service.fetchDriverHistory();
                      });
                    await _refresh();
                  },
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView(
                        key: PageStorageKey('driver-$_tab-$_activeId'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                        children: [
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const LinearProgressIndicator(minHeight: 2),
                          MotionEntry(
                            key: ValueKey((_tab, _activeId)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _activeId != null
                                  ? active != null
                                        ? _active(active)
                                        : [
                                            _Tile(
                                              icon: Icons.info_outline,
                                              title:
                                                  'A entrega já não está atribuída',
                                              description:
                                                  'Pode ter sido concluída, cancelada ou devolvida à lista.',
                                              action: 'Ver pedidos',
                                              onTap: () => _select(1),
                                            ),
                                          ]
                                  : switch (_tab) {
                                      1 => _orders(data!),
                                      2 => _historyContent(),
                                      3 => _profile(),
                                      _ => _home(data!),
                                    },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      );
    },
  );

  List<Widget> _home(_Dashboard data) {
    final driver = data.driver!;
    final zone = driver['operating_zone_id'] as String?;
    final online = driver['online'] == true;
    final selected = data.zones.any((z) => z.id == zone) ? zone : null;
    return [
      const AndroidInstallOffer(),
      const _Heading('Operação de hoje', 'Namibe, Angola'),
      if (data.orders.isNotEmpty) ...[
        const SizedBox(height: 17),
        const _Heading('Entregas activas', 'Retome a partir da etapa actual'),
        ...data.orders.map(_activeShortcut),
      ],

      _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  data.orders.isNotEmpty
                      ? Icons.delivery_dining
                      : online && selected != null
                      ? Icons.radar
                      : Icons.pause_circle_outline,
                  color: online ? const Color(0xff287a4c) : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MotionValue(
                    data.orders.isNotEmpty
                        ? 'Em entrega'
                        : online && selected != null
                        ? 'À espera de pedidos'
                        : 'Indisponível',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              data.zones.isEmpty
                  ? 'Ainda não há zonas autorizadas no Namibe. Actualize ou contacte a equipa.'
                  : selected == null
                  ? 'Selecione a zona de trabalho antes de receber pedidos.'
                  : online
                  ? 'Está disponível para receber pedidos na sua zona.'
                  : 'Fique disponível quando estiver pronto para receber pedidos.',
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: ValueKey(selected),
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Zona de trabalho',
                border: OutlineInputBorder(),
              ),
              items: data.zones
                  .map(
                    (z) => DropdownMenuItem(
                      value: z.id,
                      child: Text(z.name, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null && value != selected)
                        _change(
                          () => _service.setDriverZone(value),
                          'Esta zona pode já não estar autorizada. Actualize e volte a escolher.',
                        );
                    },
            ),
            const SizedBox(height: 12),
            _Primary(
              label: online ? 'Ficar indisponível' : 'Ficar disponível',
              icon: online ? Icons.pause_rounded : Icons.play_arrow_rounded,
              onPressed: _busy || (selected == null && !online)
                  ? null
                  : () => _change(
                      () => _service.setDriverOnline(!online),
                      'Não foi possível alterar a disponibilidade.',
                    ),
            ),
            const SizedBox(height: 10),
            const Text(
              'A partilha do GPS é iniciada por entrega, quando estiver a caminho.',
            ),
          ],
        ),
      ),
      const SizedBox(height: 13),
      _Tile(
        icon: Icons.inbox_outlined,
        title: 'Pedidos disponíveis',
        description: online
            ? '${data.offers.length} na sua zona agora'
            : 'Fique disponível para receber ofertas',
        action: 'Abrir pedidos',
        onTap: () => _select(1),
      ),
      const SizedBox(height: 14),
      _DriverMap(showTiles: widget.showMapTiles),
    ];
  }

  Widget _activeShortcut(Map<String, dynamic> o) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: _Tile(
      icon: Icons.delivery_dining,
      title: _product(o),
      description:
          '${orderStatusLabel(o['status'] as String)} · #${_ref(o['id'])}',
      action: 'Abrir entrega',
      onTap: () => _openActive(o['id'] as String),
    ),
  );

  List<Widget> _orders(_Dashboard data) => [
    const _Heading('Pedidos', 'Entregas e novas ofertas'),
    ...data.orders.map(_activeShortcut),
    const SizedBox(height: 6),
    const _Heading(
      'Ofertas na sua zona',
      'A morada e o contacto aparecem após a aceitação.',
    ),
    if (data.offers.isEmpty)
      _Tile(
        icon: Icons.radar,
        title: 'Sem ofertas de momento',
        description: data.driver?['online'] == true
            ? 'Novas ofertas aparecem aqui. Pode também puxar para actualizar.'
            : 'Fique disponível no Início para receber ofertas.',
        action: data.driver?['online'] == true ? 'Actualizar' : 'Abrir Início',
        onTap: data.driver?['online'] == true ? _refresh : () => _select(0),
      ),
    ...data.offers.map(
      (offer) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _Tile(
          icon: Icons.propane_tank_outlined,
          title: _product(offer),
          description:
              '${offer['zone_name'] ?? 'Zona não indicada'} · Entrega: ${_value(offer['delivery_fee'])}',
          action: 'Ver oferta',
          onTap: _busy ? null : () => _offer(offer),
        ),
      ),
    ),
  ];

  Future<void> _offer(Map<String, dynamic> offer) async {
    final accepted = await showModalBottomSheet<bool>(
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      context: context,
      builder: (sheet) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
        child: MotionEntry(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Heading(
                _product(offer),
                'Nova oferta · ${offer['zone_name'] ?? 'Zona não indicada'}',
              ),
              _Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Taxa de entrega: ${_value(offer['delivery_fee'])}'),
                    Text('Total do pedido: ${_value(offer['total'])}'),
                    Text('Pagamento: ${_payment(offer['payment_method'])}'),
                    const SizedBox(height: 6),
                    const Text(
                      'Os dados do cliente só aparecem depois de aceitar.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 15),
              _Primary(
                label: 'Aceitar pedido',
                icon: Icons.check_rounded,
                onPressed: () => Navigator.pop(sheet, true),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheet),
                child: const Text('Voltar às ofertas'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || accepted != true) return;
    final id = offer['order_id'] as String;
    await _change(
      () async {
        final ok = await _service.acceptOrder(id);
        if (ok && mounted) _openActive(id);
        return ok;
      },
      'A oferta já não está disponível ou não foi possível aceitá-la. Veja as ofertas actualizadas.',
    );
  }

  List<Widget> _active(Map<String, dynamic> order) {
    final id = order['id'] as String;
    final status = order['status'] as String;
    final stage = switch (status) {
      'accepted' => 0,
      'buying' => 1,
      _ => 2,
    };
    final address = order['address'] is Map ? order['address'] as Map : null;
    final street = address?['street']?.toString().trim() ?? '';
    final reference = address?['reference']?.toString().trim() ?? '';
    final destination = deliveryDestination(address);
    return [
      _Heading(orderStatusLabel(status), 'Pedido #${_ref(id)}'),
      _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: MotionValue(
                'Etapa ${stage + 1} de 3',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (stage + 1) / 3,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 14),
            Text(
              _product(order),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(street.isEmpty ? 'Morada não indicada' : street),
            if (reference.isNotEmpty) Text('Referência: $reference'),
            const SizedBox(height: 8),
            Text(
              'Total: ${_value(order['total'])} · ${_payment(order['payment_method'])}',
            ),
            const SizedBox(height: 16),
            if (stage == 2)
              OutlinedButton.icon(
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Cheguei · Avisar cliente'),
                onPressed: _busy
                    ? null
                    : () => _change(() async {
                        final sent = await Supabase.instance.client.rpc<bool>(
                          'gas_driver_arrived',
                          params: {'p_order': id},
                        );
                        if (mounted)
                          _message(
                            sent
                                ? 'Chegada registada.'
                                : 'Chegada já registada.',
                            tone: AppNoticeTone.success,
                          );
                        return true;
                      }, 'Não foi possível registar a chegada.'),
              ),
            _Primary(
              label: [
                'Começar a preparar',
                'Sair para entrega',
                'Confirmar entrega',
              ][stage],
              icon: [
                Icons.propane_tank_outlined,
                Icons.delivery_dining,
                Icons.fact_check_outlined,
              ][stage],
              onPressed: _busy
                  ? null
                  : () => _change(
                      () => stage == 2
                          ? _deliver(order)
                          : _service.advanceOrder(
                              id,
                              ['buying', 'on_the_way'][stage],
                            ),
                      'Não foi possível actualizar o pedido. Verifique a ligação e tente novamente.',
                    ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (destination != null)
        _DriverMap(
          key: ValueKey(id),
          destination: destination,
          showTiles: widget.showMapTiles,
        ),
      if (destination != null)
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.directions_outlined),
            label: const Text('Abrir navegação'),
            onPressed: () => _open(
              Scaffold(
                appBar: AppBar(title: const Text('Navegação no +Gás')),
                body: SafeArea(
                  child: LiveDeliveryMap(
                    destination: destination,
                    street: street,
                    reference: reference,
                    driverView: true,
                    fullscreen: true,
                    showTiles: widget.showMapTiles,
                    onShareLocation: stage == 2 && _sharingId != id
                        ? () => _shareLocation(id)
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      if (stage == 2) ...[
        const SizedBox(height: 8),
        _Tile(
          icon: Icons.my_location,
          title: 'Localização da entrega',
          description: _sharingId == id
              ? 'Partilha iniciada neste dispositivo.'
              : 'Partilhe o GPS com o cliente enquanto estiver a caminho.',
          action: _sharingId == id ? 'Reiniciar partilha' : 'Partilhar GPS',
          onTap: _busy ? null : () => _shareLocation(id),
        ),
        if (_sharingId == id)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LiveDeliveryMap(
              orderId: id,
              destination: destination,
              compact: true,
              showGoogleExplore: false,
            ),
          ),
      ],
      const SizedBox(height: 10),
      OrderContactCard(
        orderId: id,
        status: status,
        driverView: true,
        repository: widget.conversations,
      ),
      const SizedBox(height: 10),
      _Tile(
        icon: Icons.support_agent_outlined,
        title: 'Problema com esta entrega?',
        description:
            'Fale com a equipa se houver atraso, avaria ou se não encontrar o cliente.',
        action: 'Pedir ajuda',
        onTap: () => _open(
          SupportScreen(orderId: id, initialCategory: 'other', isDriver: true),
        ),
      ),
    ];
  }

  List<Widget> _historyContent() => [
    const _Heading('Histórico', 'As últimas 50 entregas encerradas'),
    FutureBuilder<List<Map<String, dynamic>>>(
      future: _history,
      builder: (context, s) {
        if (s.hasError)
          return _Tile(
            icon: Icons.cloud_off_outlined,
            title: 'Histórico indisponível',
            description: 'Verifique a internet e tente novamente.',
            action: 'Tentar novamente',
            onTap: () => setState(() {
              _history = _service.fetchDriverHistory();
            }),
          );
        if (!s.hasData) return const SkeletonRows();
        if (s.data!.isEmpty)
          return const _Tile(
            icon: Icons.history,
            title: 'Sem entregas no histórico',
            description: 'As entregas concluídas ou canceladas aparecem aqui.',
          );
        final completed = s.data!.where(
          (order) => order['status'] == 'delivered',
        );
        final fees = completed
            .map((order) => order['delivery_fee'])
            .whereType<num>();
        final knownFees = fees.length == completed.length;
        final gross = fees.fold<num>(0, (sum, fee) => sum + fee);
        final summary = _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ganhos e estatísticas',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                'Entregues: ${completed.length} de ${s.data!.length} pedidos encerrados',
              ),
              Text(
                'Cancelados: ${s.data!.where((o) => o['status'] == 'cancelled').length}',
              ),
              Text(
                'Sem stock: ${s.data!.where((o) => o['status'] == 'out_of_stock').length}',
              ),
              Text(
                knownFees
                    ? 'Taxas brutas de entrega: ${_value(gross)}'
                    : 'Total de taxas indisponível',
              ),
              const Text(
                'Considera apenas as entregas concluídas nesta lista. O valor líquido e o pagamento dependem do acerto de contas.',
              ),
            ],
          ),
        );
        return Column(
          children: [
            summary,
            const SizedBox(height: 12),
            ...s.data!
                .map(
                  (o) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _Tile(
                      icon: o['status'] == 'delivered'
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      title: _product(o),
                      description:
                          '${orderStatusLabel(o['status'] as String)} · ${_date(o['delivered_at'] ?? o['created_at'])}',
                      action: 'Ver detalhes',
                      onTap: () => _open(
                        Scaffold(
                          appBar: AppBar(
                            title: const Text('Detalhe da entrega'),
                          ),
                          body: ListView(
                            padding: const EdgeInsets.all(18),
                            children: [
                              _Heading(
                                _product(o),
                                'Pedido #${_ref(o['id'])} · ${orderStatusLabel(o['status'] as String)}',
                              ),
                              _Panel(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Total do pedido: ${_value(o['total'])}',
                                    ),
                                    Text(
                                      'Pagamento: ${_payment(o['payment_method'])}',
                                    ),
                                    const Divider(),
                                    for (final (label, field) in [
                                      ('Criado', 'created_at'),
                                      ('Aceite', 'accepted_at'),
                                      ('Entregue', 'delivered_at'),
                                    ])
                                      if (o[field] != null)
                                        ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          leading: const Icon(Icons.schedule),
                                          title: Text(label),
                                          subtitle: Text(_date(o[field])),
                                        ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ],
        );
      },
    ),
  ];

  List<Widget> _profile() => [
    const _Heading('Perfil do entregador', 'Conta e preferências do +Gás'),
    _Tile(
      icon: Icons.verified_user_outlined,
      title: 'Conta aprovada',
      description: 'A equipa aprovou a sua candidatura.',
      action: 'Editar dados pessoais',
      onTap: () => openProfileEditor(context),
    ),
    const SizedBox(height: 10),
    _Tile(
      icon: Icons.directions_car_outlined,
      title: 'Veículo e documentos',
      description:
          'Contacte a equipa para corrigir os dados da candidatura ou substituir documentos.',
      action: 'Contactar equipa',
      onTap: () => _open(const SupportScreen(isDriver: true)),
    ),
    const SizedBox(height: 10),
    _Tile(
      icon: Icons.help_outline,
      title: 'Ajuda e ocorrências',
      description: 'Abra um pedido de apoio ou acompanhe a resposta da equipa.',
      action: 'Abrir ajuda',
      onTap: () => _open(const AccountHelpScreen(isDriver: true)),
    ),
    const SizedBox(height: 10),
    _Tile(
      icon: Icons.settings_outlined,
      title: 'Definições',
      description: 'Localização, actualização e sessão.',
      action: 'Ver definições',
      onTap: () => _open(
        Scaffold(
          appBar: AppBar(
            title: const Text('Definições'),
            actions: const [AppUpdateButton()],
          ),
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: const [
              _Tile(
                icon: Icons.location_on_outlined,
                title: 'Localização',
                description:
                    'Para alterar permissões, abra as definições do telemóvel ou do navegador. A partilha para o cliente é iniciada na entrega activa.',
              ),
              SizedBox(height: 10),
              _Tile(
                icon: Icons.system_update_alt_outlined,
                title: 'Actualizações',
                description:
                    'Na app Android, use o botão de actualização no topo para procurar a versão disponível.',
              ),
              AndroidInstallOffer(alwaysShow: true),
              LogoutButton(),
            ],
          ),
        ),
      ),
    ),
  ];

  Widget _notifications(_Dashboard data) => _DriverNotifications(
    offers: data.offers.length,
    assigned: data.orders.length,
    onOpenOrders: () {
      Navigator.pop(context);
      _select(1);
    },
  );

  String _date(dynamic raw) {
    final date = DateTime.tryParse('$raw')?.toLocal();
    if (date == null) return 'Data não indicada';
    final local = MaterialLocalizations.of(context);
    return '${local.formatCompactDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
  }
}

class _DriverNotifications extends StatefulWidget {
  const _DriverNotifications({
    required this.offers,
    required this.assigned,
    required this.onOpenOrders,
  });

  final int offers;
  final int assigned;
  final VoidCallback onOpenOrders;

  @override
  State<_DriverNotifications> createState() => _DriverNotificationsState();
}

class _DriverNotificationsState extends State<_DriverNotifications> {
  late Future<List<AdminInboxMessage>> _inbox = fetchMyAdminMessages(null);
  late Future<List<SupportTicket>> _tickets = SupabaseSupportRepository()
      .listTickets();

  Future<void> _refresh() async {
    setState(() {
      _inbox = fetchMyAdminMessages(null);
      _tickets = SupabaseSupportRepository().listTickets();
    });
    await Future.wait<Object>([
      _inbox,
      _tickets,
    ], eagerError: true).then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background(context),
    appBar: AppBar(
      title: const Text('Notificações'),
      actions: [
        IconButton(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Actualizar notificações',
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: [
          const _Heading(
            'Central do entregador',
            'Novidades sobre pedidos, apoio e equipa',
          ),
          _Tile(
            icon: Icons.inbox_outlined,
            title: 'Operação',
            description:
                '${widget.offers} oferta(s) na sua zona · ${widget.assigned} entrega(s) atribuída(s)',
            action: 'Ver pedidos',
            onTap: widget.onOpenOrders,
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<AdminInboxMessage>>(
            future: _inbox,
            builder: (_, snapshot) {
              final unread = snapshot.data
                  ?.where((message) => message.readAt == null)
                  .length;
              return _Tile(
                icon: unread != null && unread > 0
                    ? Icons.mark_email_unread_outlined
                    : Icons.mail_outline,
                title: 'Mensagens do +Gás',
                description: snapshot.hasError
                    ? 'Não foi possível verificar mensagens.'
                    : unread == null
                    ? 'A verificar…'
                    : unread == 0
                    ? 'Sem novas mensagens entre as mais recentes.'
                    : '$unread por ler entre as mensagens mais recentes.',
                action: 'Abrir mensagens',
                onTap: () => _open(const AdminInboxScreen()),
              );
            },
          ),
          const SizedBox(height: 10),
          const _Heading(
            'Actividade do apoio',
            'Estado dos seus pedidos mais recentes',
          ),
          FutureBuilder<List<SupportTicket>>(
            future: _tickets,
            builder: (_, snapshot) {
              if (snapshot.hasError)
                return _Tile(
                  icon: Icons.cloud_off_outlined,
                  title: 'Apoio indisponível',
                  description:
                      'Não foi possível verificar os pedidos de apoio.',
                  action: 'Tentar novamente',
                  onTap: _refresh,
                );
              final rows = snapshot.data;
              if (rows == null) return const SkeletonRows();
              if (rows.isEmpty)
                return const _Tile(
                  icon: Icons.support_agent_outlined,
                  title: 'Sem ocorrências',
                  description: 'As novidades de apoio vão aparecer aqui.',
                );
              return Column(
                children: [
                  for (final ticket in rows.take(5))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _Tile(
                        icon: Icons.support_agent_outlined,
                        title: ticket.title,
                        description:
                            '${supportStatusLabel(ticket.status)} · #${supportReference(ticket.id)}',
                        action: 'Abrir ocorrência',
                        onTap: () => _open(
                          SupportScreen(
                            isDriver: true,
                            initialTicketId: ticket.id,
                          ),
                        ),
                      ),
                    ),
                  TextButton(
                    onPressed: () => _open(const SupportScreen(isDriver: true)),
                    child: const Text('Ver todo o apoio'),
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

Color _background(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Theme.of(context).scaffoldBackgroundColor
    : const Color(0xfffffaf6);

String _ref(dynamic raw) {
  final value = raw?.toString() ?? '';
  return value.length > 8
      ? value.substring(0, 8).toUpperCase()
      : value.toUpperCase();
}

String _product(Map<String, dynamic> row) {
  final name =
      row['product_name'] ??
      (row['products'] as Map?)?['name'] ??
      'Botija de gás';
  final quantity = row['quantity'];
  return quantity == null ? '$name' : '$name × $quantity';
}

String _value(dynamic value) => value is num ? kwanzas(value) : 'Não indicado';
String _payment(dynamic value) => switch (value) {
  'cash' => 'Dinheiro',
  'transfer' || 'bank_transfer' => 'Transferência',
  _ => 'Pagamento não indicado',
};

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.description);
  final String title;
  final String description;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(description, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: Theme.of(context).brightness == Brightness.dark
        ? null
        : Colors.white,
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}

class _Primary extends StatelessWidget {
  const _Primary({required this.label, required this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon ?? Icons.arrow_forward_rounded),
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xffff6a13),
      foregroundColor: const Color(0xff14110f),
      minimumSize: const Size(0, 50),
    ),
    label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.description,
    this.action,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String description;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xffffb080)
                  : const Color(0xffa24010),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 3),
                  Text(description),
                ],
              ),
            ),
          ],
        ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(onPressed: onTap, child: Text(action!)),
            ),
          ),
      ],
    ),
  );
}

class _DriverMap extends StatefulWidget {
  const _DriverMap({super.key, this.destination, required this.showTiles});
  final LatLng? destination;
  final bool showTiles;
  @override
  State<_DriverMap> createState() => _DriverMapState();
}

class _DriverMapState extends State<_DriverMap> {
  final _map = MapController();
  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(17),
    child: SizedBox(
      height: 220,
      child: Stack(
        fit: StackFit.expand,
        children: [
          NamibeMap(
            controller: _map,
            showTiles: widget.showTiles,
            zoom: widget.destination == null ? 12.5 : 15,
            center: widget.destination,
            layers: [
              if (widget.destination case final point?)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 36,
                      height: 42,
                      child: const Icon(
                        Icons.location_on,
                        color: Color(0xffff914d),
                        size: 38,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          Positioned(
            top: 10,
            left: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xff14110f),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  widget.destination == null
                      ? 'Mapa do Namibe'
                      : 'Destino no Namibe',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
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
  const _DeliveryDialog({
    required this.orderId,
    required this.total,
    required this.payment,
    required this.service,
    this.takeProofPhoto,
  });
  final SupabaseDataService service;
  final Future<XFile?> Function()? takeProofPhoto;
  final String total;
  final String payment;
  final String orderId;

  @override
  State<_DeliveryDialog> createState() => _DeliveryDialogState();
}

class _DeliveryDialogState extends State<_DeliveryDialog> {
  final _code = TextEditingController();
  XFile? _photo;
  Uint8List? _photoBytes;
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
      final photo = widget.takeProofPhoto != null
          ? await widget.takeProofPhoto!()
          : await ImagePicker().pickImage(
              source: ImageSource.camera,
              imageQuality: 80,
              maxWidth: 1600,
              maxHeight: 1600,
            );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (mounted) {
        setState(() {
          _photo = photo;
          _photoBytes = bytes;
          _error = null;
          _photoPath = null;
        });
      }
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
      final service = widget.service;
      final ext = photo.name.toLowerCase().split('.').last;
      final path = _photoPath ??= await service.uploadDeliveryPhoto(
        widget.orderId,
        _photoBytes!,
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
          'wrong_code' =>
            'Código incorrecto. Confirme com o cliente e tente novamente.',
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
    child: Scaffold(
      backgroundColor: _background(context),
      appBar: AppBar(
        title: const Text('Confirmar entrega'),
        leading: BackButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                _Heading('Última etapa', 'Pedido #${_ref(widget.orderId)}'),
                _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total do pedido: ${widget.total}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('Pagamento: ${widget.payment}'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('1 · Verifique a botija'),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Válvula verificada'),
                        value: _valve,
                        onChanged: _busy || _locked
                            ? null
                            : (v) => setState(() => _valve = v ?? false),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Selo intacto'),
                        value: _seal,
                        onChanged: _busy || _locked
                            ? null
                            : (v) => setState(() => _seal = v ?? false),
                      ),
                      const Divider(),
                      const Text('2 · Fotografe o comprovativo'),
                      if (_photoBytes case final bytes?)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Image.memory(
                            bytes,
                            height: 130,
                            fit: BoxFit.contain,
                            semanticLabel: 'Pré-visualização do comprovativo',
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _busy || _locked ? null : _pickPhoto,
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: Text(
                          _photo == null ? 'Tirar foto' : 'Substituir foto',
                        ),
                      ),
                      const Divider(),
                      const SizedBox(height: 8),
                      const Text('3 · Peça o código de 4 dígitos ao cliente'),
                      const SizedBox(height: 8),
                      CodeField(
                        controller: _code,
                        length: 4,
                        label: 'Código do cliente',
                        enabled: !_busy && !_locked,
                        error: _error != null,
                      ),
                    ],
                  ),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: _Tile(
                      icon: Icons.error_outline,
                      title: 'Entrega ainda não confirmada',
                      description: error,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (_busy) const LinearProgressIndicator(),
                _Primary(
                  label: _busy ? 'A processar…' : 'Registar entrega',
                  icon: Icons.check_rounded,
                  onPressed: _busy || _locked ? null : _complete,
                ),
                if (_locked)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Volte à entrega e contacte a equipa pelo botão Pedir ajuda.',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
