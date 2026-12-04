import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

/// Card padrão do +Gás com borda sutil e sombra configurável.
class MaisGasCard extends StatefulWidget {
  const MaisGasCard({
    super.key,
    required this.child,
    this.padding,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius,
    this.shadows,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final BorderRadius? borderRadius;
  final List<BoxShadow>? shadows;
  final VoidCallback? onTap;

  @override
  State<MaisGasCard> createState() => _MaisGasCardState();
}

class _MaisGasCardState extends State<MaisGasCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = widget.borderRadius ?? AppRadii.lgAll;

    final card = Container(
      padding: widget.padding ?? const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? colors.surface,
        borderRadius: radius,
        border: Border.all(color: widget.borderColor ?? colors.outline),
        boxShadow: widget.shadows ?? AppShadows.sm,
      ),
      child: widget.child,
    );

    if (widget.onTap == null) return card;

    return AnimatedScale(
      scale: _pressed ? 0.985 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (value) => setState(() => _pressed = value),
          borderRadius: radius,
          child: card,
        ),
      ),
    );
  }
}

