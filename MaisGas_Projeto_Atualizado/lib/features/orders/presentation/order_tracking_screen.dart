import '../../../core/geo/delivery_destination.dart';

import 'package:flutter/material.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../../shared/widgets/live_delivery_map.dart';
import '../../support/presentation/support_screen.dart';
import 'order_conversation_screen.dart';
import 'order_tracking_view.dart';
import '../../../shared/widgets/app_notice.dart';

export 'order_tracking_view.dart' show orderStatusLabel;

class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  final _service = SupabaseDataService.instance;
  late var _order = _service.watchOrder(widget.orderId);
  Future<String?>? _code;
  bool _ratingInProgress = false;

  Future<void> _rate() async {
    if (_ratingInProgress) return;
    setState(() => _ratingInProgress = true);
    try {
      final rating = await showDialog<int>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Avaliar a entrega'),
          children: [
            for (var rating = 5; rating >= 1; rating--)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, rating),
                child: Text(rating == 1 ? '1 estrela' : '$rating estrelas'),
              ),
          ],
        ),
      );
      if (rating == null || !mounted) return;
      final saved = await _service.rateOrder(widget.orderId, rating);
      if (mounted)
        AppNotice.show(
          context,
          saved
              ? 'Avaliação guardada.'
              : 'Não foi possível guardar a avaliação.',
          tone: saved ? AppNoticeTone.success : AppNoticeTone.warning,
        );
    } catch (_) {
      if (mounted)
        AppNotice.show(
          context,
          'Não foi possível guardar a avaliação.',
          tone: AppNoticeTone.error,
        );
    } finally {
      if (mounted) setState(() => _ratingInProgress = false);
    }
  }

  @override
  void didUpdateWidget(covariant OrderTrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId) {
      _order = _service.watchOrder(widget.orderId);
      _code = null;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: trackingBackground,
    appBar: AppBar(
      foregroundColor: const Color(0xFF251A15),
      backgroundColor: trackingBackground,
      surfaceTintColor: trackingBackground,
      title: const Text('Acompanhar pedido'),
    ),
    body: StreamBuilder(
      key: ValueKey(widget.orderId),
      stream: _order,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _TrackingNotice(
            icon: Icons.cloud_off_outlined,
            title: 'Não foi possível carregar o pedido',
            action: TextButton.icon(
              onPressed: () =>
                  setState(() => _order = _service.watchOrder(widget.orderId)),
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const _TrackingNotice(
            icon: Icons.receipt_long_outlined,
            title: 'A carregar pedido…',
            action: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          );
        }
        final order = snapshot.data!.firstOrNull;
        if (order == null) {
          return const _TrackingNotice(
            icon: Icons.receipt_long_outlined,
            title: 'Pedido indisponível.',
          );
        }
        final status = order['status'] as String;
        final onTheWay = status == 'on_the_way';
        return OrderTrackingView(
          status: status,
          wasAccepted: order['accepted_at'] != null,
          total: order['total'],
          map: onTheWay
              ? LiveDeliveryMap(
                  orderId: widget.orderId,
                  driverId: order['driver_id'] as String?,
                  destination: deliveryDestination(order['address']),
                )
              : null,
          driver: order['driver_id'] == null
              ? null
              : TrackingDetailPanel(
                  title: 'O seu entregador',
                  icon: Icons.delivery_dining,
                  child: OrderContactCard(
                    key: ValueKey((widget.orderId, order['driver_id'])),
                    orderId: widget.orderId,
                    status: status,
                    driverView: false,
                  ),
                ),
          deliveryCode: onTheWay ? _deliveryCodePanel() : null,
          support: TrackingDetailPanel(
            title: 'Apoio neste pedido',
            icon: Icons.support_agent_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openSupport(),
                  icon: const Icon(Icons.help_outline),
                  label: const Text('Pedir ajuda'),
                ),
                if (order['driver_id'] != null &&
                    {'accepted', 'buying', 'on_the_way'}.contains(status))
                  TextButton(
                    onPressed: () => _openSupport(category: 'change_driver'),
                    child: const Text('Pedir outro entregador'),
                  ),
              ],
            ),
          ),
          rating: status == 'delivered'
              ? FilledButton.icon(
                  onPressed: _ratingInProgress ? null : _rate,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF6A13),
                    foregroundColor: const Color(0xFF251A15),
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.star_outline),
                  label: Text(
                    order['rating'] == null
                        ? 'Avaliar entrega'
                        : 'Alterar avaliação (${order['rating']}/5)',
                  ),
                )
              : null,
        );
      },
    ),
  );

  Future<void> _openSupport({String? category}) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              SupportScreen(orderId: widget.orderId, initialCategory: category),
        ),
      );

  Widget _deliveryCodePanel() => FutureBuilder(
    future: _code ??= _service.fetchDeliveryCode(widget.orderId),
    builder: (context, snapshot) {
      final code = snapshot.data;
      final waiting = snapshot.connectionState != ConnectionState.done;
      return TrackingDetailPanel(
        title: 'Código de entrega',
        icon: Icons.lock_outline,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (code != null)
              SelectableText(
                code,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: const Color(0xFF251A15),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                ),
              )
            else if (waiting)
              const Text('A obter código…')
            else
              TextButton(
                onPressed: () => setState(
                  () => _code = _service.fetchDeliveryCode(widget.orderId),
                ),
                child: const Text('Voltar a obter código'),
              ),
            const SizedBox(height: 7),
            const Text('Diga o código ao entregador ao receber a botija.'),
          ],
        ),
      );
    },
  );
}

class _TrackingNotice extends StatelessWidget {
  const _TrackingNotice({required this.icon, required this.title, this.action});

  final IconData icon;
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: TrackingDetailPanel(
          title: title,
          icon: icon,
          child: action == null
              ? const SizedBox.shrink()
              : Center(child: action),
        ),
      ),
    ),
  );
}
