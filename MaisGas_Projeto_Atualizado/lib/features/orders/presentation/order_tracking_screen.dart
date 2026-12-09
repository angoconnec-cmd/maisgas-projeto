import 'package:flutter/material.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../../shared/widgets/live_delivery_map.dart';
import 'order_tracking_view.dart';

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved
                  ? 'Avaliação guardada.'
                  : 'Não foi possível guardar a avaliação.',
            ),
          ),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível guardar a avaliação.'),
          ),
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
          map: onTheWay ? LiveDeliveryMap(orderId: widget.orderId) : null,
          driver: order['driver_id'] == null
              ? null
              : _DeliveryDetails(
                  key: ValueKey((widget.orderId, order['driver_id'])),
                  service: _service,
                  orderId: widget.orderId,
                ),
          deliveryCode: onTheWay ? _deliveryCodePanel() : null,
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

class _DeliveryDetails extends StatefulWidget {
  const _DeliveryDetails({
    super.key,
    required this.service,
    required this.orderId,
  });
  final SupabaseDataService service;
  final String orderId;

  @override
  State<_DeliveryDetails> createState() => _DeliveryDetailsState();
}

class _DeliveryDetailsState extends State<_DeliveryDetails> {
  late final _details = widget.service.fetchCounterparty(widget.orderId);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _details,
    builder: (context, snapshot) {
      final driver = snapshot.data;
      if (driver == null) return const SizedBox.shrink();
      final meta = [
        driver['plate'],
        driver['phone'],
      ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
      return TrackingDetailPanel(
        title: 'O seu entregador',
        icon: Icons.delivery_dining,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (driver['name'] as String?)?.trim().isNotEmpty == true
                  ? driver['name'] as String
                  : 'Entregador atribuído',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: const Color(0xFF251A15)),
            ),
            if (meta.isNotEmpty) Text(meta),
          ],
        ),
      );
    },
  );
}
