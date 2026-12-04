import '../../../shared/widgets/live_delivery_map.dart';
import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';

import '../../../core/services/supabase_data_service.dart';

String orderStatusLabel(String status) => switch (status) {
  'created' || 'searching' => 'À procura de entregador',
  'accepted' => 'Pedido aceite',
  'buying' => 'A preparar a botija',
  'on_the_way' => 'Entregador a caminho',
  'delivered' || 'completed' => 'Entregue',
  'cancelled' => 'Cancelado',
  'out_of_stock' => 'Sem stock',
  _ => 'Estado indisponível',
};

class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  final _service = SupabaseDataService.instance;
  late var _order = _service.watchOrder(widget.orderId);
  late Future<String?> _code = _service.fetchDeliveryCode(widget.orderId);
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Acompanhar pedido')),
    body: StreamBuilder(
      stream: _order,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return Center(
            child: TextButton(
              onPressed: () =>
                  setState(() => _order = _service.watchOrder(widget.orderId)),
              child: const Text('Erro ao carregar. Tentar novamente'),
            ),
          );
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final order = snapshot.data!.firstOrNull;
        if (order == null)
          return const Center(child: Text('Pedido indisponível.'));
        final status = order['status'] as String;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            MotionValue(
              orderStatusLabel(status),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            if (status == 'on_the_way')
              LiveDeliveryMap(orderId: widget.orderId),
            _OrderTimeline(
              status: status,
              wasAccepted: order['accepted_at'] != null,
            ),
            const SizedBox(height: 12),
            ListTile(
              title: const Text('Total do pedido'),
              trailing: Text("${order['total']} Kz"),
            ),
            if (order['driver_id'] != null)
              _DeliveryDetails(
                key: ValueKey(order['driver_id']),
                service: _service,
                orderId: widget.orderId,
              ),
            if (status == 'on_the_way')
              FutureBuilder(
                future: _code,
                builder: (context, snapshot) {
                  final code = snapshot.data;
                  final waiting =
                      snapshot.connectionState != ConnectionState.done;
                  return Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Código de entrega'),
                          if (code != null)
                            SelectableText(
                              code,
                              style: Theme.of(context).textTheme.headlineMedium,
                            )
                          else if (waiting)
                            const Text('A obter código…')
                          else
                            TextButton(
                              onPressed: () => setState(
                                () => _code = _service.fetchDeliveryCode(
                                  widget.orderId,
                                ),
                              ),
                              child: const Text('Voltar a obter código'),
                            ),
                          const Text(
                            'Diga o código ao entregador ao receber a botija.',
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            if (status == 'delivered')
              FilledButton(
                onPressed: _ratingInProgress ? null : _rate,
                child: Text(
                  order['rating'] == null
                      ? 'Avaliar entrega'
                      : "Alterar avaliação (${order['rating']}/5)",
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _OrderTimeline extends StatelessWidget {
  const _OrderTimeline({required this.status, required this.wasAccepted});

  final String status;
  final bool wasAccepted;

  static const _steps = [
    'searching',
    'accepted',
    'buying',
    'on_the_way',
    'delivered',
  ];

  @override
  Widget build(BuildContext context) {
    final normalized = switch (status) {
      'created' => 'searching',
      'completed' => 'delivered',
      _ => status,
    };
    final step = _steps.indexOf(normalized);
    final ended = const {'cancelled', 'out_of_stock'}.contains(status);
    final visibleSteps = ended ? _steps.take(wasAccepted ? 2 : 1) : _steps;
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Column(
        children: [
          if (!ended && step >= 0)
            TweenAnimationBuilder<double>(
              tween: Tween(end: step / (_steps.length - 1)),
              duration: motion(context, 350),
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                semanticsLabel: 'Progresso da entrega',
              ),
            ),
          for (final (index, phase) in visibleSteps.indexed)
            ListTile(
              dense: true,
              leading: MotionEntry(
                key: ValueKey("$phase-$step"),
                child: Icon(
                  normalized == "delivered" || index < step || ended
                      ? Icons.check_circle
                      : index == step
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: normalized == "delivered"
                      ? const Color(0xff1e9e5a)
                      : index <= step || ended
                      ? colors.primary
                      : colors.outline,
                ),
              ),
              title: Text(orderStatusLabel(phase)),
              trailing: index == step ? const Text('Agora') : null,
            ),
          if (ended)
            ListTile(
              leading: Icon(Icons.cancel_outlined, color: colors.error),
              title: Text(orderStatusLabel(status)),
            ),
        ],
      ),
    );
  }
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
      return ListTile(
        leading: const Icon(Icons.delivery_dining),
        title: Text(
          (driver['name'] as String?)?.trim().isNotEmpty == true
              ? driver['name'] as String
              : 'Entregador atribuído',
        ),
        subtitle: Text(
          [
            driver['plate'],
            driver['phone'],
          ].whereType<String>().where((value) => value.isNotEmpty).join(' · '),
        ),
      );
    },
  );
}
