import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/widgets/motion.dart';

const trackingBackground = Color(0xFFFFF8F2);
const _ink = Color(0xFF251A15);
const _muted = Color(0xFF6B5950);
const _accent = Color(0xFFFF6A13);
const _line = Color(0xFFEFE0D6);
const _positive = Color(0xFF226840);
const _alert = Color(0xFF9D321D);

enum _Phase {
  searching(
    'À procura de entregador',
    Icons.radar,
    'O pedido já entrou. Assim que um entregador o aceitar, a próxima etapa aparece aqui.',
  ),
  accepted(
    'Pedido aceite',
    Icons.handshake_outlined,
    'Um entregador aceitou o pedido. Pode acompanhar os próximos passos nesta tela.',
  ),
  buying(
    'A preparar a botija',
    Icons.propane_tank_outlined,
    'O entregador está a preparar a botija para a entrega.',
  ),
  onTheWay(
    'Entregador a caminho',
    Icons.delivery_dining,
    'Acompanhe o entregador no mapa. Tenha o código à mão para confirmar a entrega.',
  ),
  delivered(
    'Entregue',
    Icons.check_rounded,
    'Entrega concluída. Pode avaliar a sua experiência.',
  ),
  cancelled(
    'Cancelado',
    Icons.cancel_outlined,
    'Este pedido foi cancelado e já não está em andamento.',
  ),
  unavailable(
    'Sem stock',
    Icons.inventory_2_outlined,
    'Não havia stock para concluir este pedido.',
  ),
  unknown(
    'Estado indisponível',
    Icons.info_outline,
    'Ainda não há um estado que possamos mostrar para este pedido.',
  );

  const _Phase(this.title, this.icon, this.description);
  final String title;
  final IconData icon;
  final String description;

  static _Phase fromStatus(String status) => switch (status) {
    'created' || 'searching' => searching,
    'accepted' => accepted,
    'buying' => buying,
    'on_the_way' => onTheWay,
    'delivered' || 'completed' => delivered,
    'cancelled' => cancelled,
    'out_of_stock' => unavailable,
    _ => unknown,
  };

  bool get stopped => this == cancelled || this == unavailable;
  bool get finished => this == delivered;
  bool get active => !stopped && !finished && this != unknown;
}

String orderStatusLabel(String status) => _Phase.fromStatus(status).title;

const _steps = [
  _Phase.searching,
  _Phase.accepted,
  _Phase.buying,
  _Phase.onTheWay,
  _Phase.delivered,
];

class OrderTrackingView extends StatelessWidget {
  const OrderTrackingView({
    super.key,
    required this.status,
    required this.wasAccepted,
    required this.total,
    this.map,
    this.driver,
    this.deliveryCode,
    this.rating,
    this.support,
  });

  final String status;
  final bool wasAccepted;
  final Object? total;
  final Widget? map;
  final Widget? driver;
  final Widget? deliveryCode;
  final Widget? rating;
  final Widget? support;

  String get _totalLabel {
    final amount = total;
    final number = amount is num ? amount : num.tryParse('$amount');
    return number == null || !number.isFinite
        ? 'Indisponível'
        : kwanzas(number);
  }

  @override
  Widget build(BuildContext context) {
    final phase = _Phase.fromStatus(status);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 850;
        final inset = wide ? 28.0 : 16.0;
        final showMap = phase == _Phase.onTheWay && map != null;
        final main = [
          _TrackingHero(phase: phase),
          if (showMap)
            TrackingDetailPanel(
              title: 'Entrega no mapa',
              icon: Icons.pin_drop_outlined,
              child: map!,
            ),
        ];
        final timeline = _Timeline(phase: phase, wasAccepted: wasAccepted);
        final summary = TrackingDetailPanel(
          title: 'Total do pedido',
          icon: Icons.receipt_long_outlined,
          child: Text(
            _totalLabel,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: _ink,
              fontWeight: FontWeight.w900,
            ),
          ),
        );

        return ListView(
          padding: EdgeInsets.fromLTRB(inset, inset, inset, inset + 16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: _StackBlocks([...main, summary]),
                          ),
                          const SizedBox(width: 22),
                          Expanded(
                            flex: 4,
                            child: _StackBlocks([
                              ?deliveryCode,
                              timeline,
                              ?driver,
                              ?support,
                              ?rating,
                            ]),
                          ),
                        ],
                      )
                    : _StackBlocks([
                        ...main,
                        ?deliveryCode,
                        timeline,
                        ?driver,
                        summary,
                        ?support,
                        ?rating,
                      ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StackBlocks extends StatelessWidget {
  const _StackBlocks(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(height: 14),
        children[i],
      ],
    ],
  );
}

class _TrackingHero extends StatelessWidget {
  const _TrackingHero({required this.phase});
  final _Phase phase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final progress = _steps.indexOf(phase);
    final tag = switch (phase) {
      _Phase.delivered => 'ENTREGA CONCLUÍDA',
      _Phase.cancelled || _Phase.unavailable => 'PEDIDO ENCERRADO',
      _Phase.unknown => 'ESTADO DO PEDIDO',
      _ => 'ETAPA ${progress + 1} DE ${_steps.length}',
    };
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF211714), Color(0xFF3D2218), Color(0xFF56301E)],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x242A140B),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inline = constraints.maxWidth >= 410;
          final visual = _StatusVisual(phase: phase, size: inline ? 170 : 118);
          final copy = Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .18),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    child: Text(
                      tag,
                      style: theme.labelSmall?.copyWith(
                        color: const Color(0xFFFFC3A1),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                MotionValue(
                  phase.title,
                  style: theme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontSize: inline ? 34 : 28,
                    height: 1.13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                MotionValue(
                  phase.description,
                  style: theme.bodyMedium?.copyWith(
                    color: const Color(0xFFF2DBD0),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          );
          if (inline) {
            return Row(
              children: [
                Expanded(child: copy),
                const SizedBox(width: 12),
                visual,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: visual),
              const SizedBox(height: 10),
              copy,
            ],
          );
        },
      ),
    );
  }
}

class _StatusVisual extends StatefulWidget {
  const _StatusVisual({required this.phase, required this.size});
  final _Phase phase;
  final double size;

  @override
  State<_StatusVisual> createState() => _StatusVisualState();
}

class _StatusVisualState extends State<_StatusVisual>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  void _sync() {
    final animate =
        widget.phase == _Phase.searching &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _StatusVisual oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.phase.finished ? const Color(0xFFB2E8BE) : _accent;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: CustomPaint(
            key: const ValueKey('tracking-status-visual'),
            painter: _OrbitPainter(
              _controller,
              color,
              widget.phase == _Phase.searching,
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: motion(context, 280),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(scale: animation, child: child),
                ),
                child: DecoratedBox(
                  key: ValueKey(widget.phase),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: .38),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(widget.size * .105),
                    child: Icon(
                      widget.phase.icon,
                      size: widget.size * .25,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.progress, this.color, this.searching)
    : super(repaint: progress);
  final Animation<double> progress;
  final Color color;
  final bool searching;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final outline = Paint()
      ..color = color.withValues(alpha: .24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius * .94, outline);
    canvas.drawCircle(center, radius * .72, outline);
    if (!searching) return;

    final t = progress.value;
    final wave = Paint()
      ..color = color.withValues(alpha: .64 * (1 - t))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1;
    canvas.drawCircle(center, radius * (.48 + t * .46), wave);

    final angle = (-.75 + t * 2) * math.pi;
    final ring = Rect.fromCircle(center: center, radius: radius * .94);
    canvas.drawArc(
      ring,
      angle - .58,
      .58,
      false,
      outline
        ..color = color.withValues(alpha: .72)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.searching != searching ||
      oldDelegate.progress != progress;
}

class TrackingDetailPanel extends StatelessWidget {
  const TrackingDetailPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
  });
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: _line),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEEE2),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(icon, color: const Color(0xFFA54315), size: 19),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DefaultTextStyle.merge(
            style: const TextStyle(color: _ink),
            child: child,
          ),
        ],
      ),
    ),
  );
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.phase, required this.wasAccepted});
  final _Phase phase;
  final bool wasAccepted;

  @override
  Widget build(BuildContext context) {
    final step = _steps.indexOf(phase);
    final visible = phase.stopped
        ? [_Phase.searching, if (wasAccepted) _Phase.accepted, phase]
        : _steps;
    return TrackingDetailPanel(
      title: 'Etapas da entrega',
      icon: Icons.route_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (step >= 0) ...[
            TweenAnimationBuilder<double>(
              tween: Tween(end: (step + 1) / _steps.length),
              duration: motion(context, 480),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: value,
                  backgroundColor: const Color(0xFFF2E5DD),
                  color: phase.finished ? _positive : _accent,
                  semanticsLabel: 'Etapa ${step + 1} de ${_steps.length}',
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          for (final (i, item) in visible.indexed)
            _TimelineRow(
              item: item,
              current: item == phase,
              passed:
                  phase.finished || (phase.stopped ? item != phase : i < step),
              last: i == visible.length - 1,
            ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.item,
    required this.current,
    required this.passed,
    required this.last,
  });

  final _Phase item;
  final bool current, passed, last;

  @override
  Widget build(BuildContext context) {
    final tone = current && item.stopped
        ? _alert
        : passed
        ? _positive
        : current
        ? const Color(0xFFA54315)
        : _muted;
    final label = current && item.active
        ? 'Em curso'
        : current && item.finished
        ? 'Concluída'
        : null;
    final background = current && item.stopped
        ? const Color(0xFFFFEDE7)
        : passed
        ? const Color(0xFFE7F4E9)
        : current
        ? const Color(0xFFFFEDE0)
        : const Color(0xFFF6F0EC);
    final theme = Theme.of(context).textTheme;
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 17,
            top: 31,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: passed ? const Color(0xFFB7DBC0) : _line),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              AnimatedContainer(
                duration: motion(context, 260),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: background,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  passed ? Icons.check_rounded : item.icon,
                  size: 19,
                  color: tone,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: theme.bodyMedium?.copyWith(
                          color: current || passed ? _ink : _muted,
                          fontWeight: current
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      if (label != null)
                        Text(
                          label,
                          style: theme.labelSmall?.copyWith(
                            color: tone,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
