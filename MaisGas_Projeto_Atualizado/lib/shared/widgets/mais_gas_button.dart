import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

enum MaisGasButtonVariant { primary, secondary, outline, ghost }

enum MaisGasButtonSize { small, medium, large }

/// Botão padrão reutilizável do Design System +Gás com microanimação de toque.
class MaisGasButton extends StatefulWidget {
  const MaisGasButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = MaisGasButtonVariant.primary,
    this.size = MaisGasButtonSize.large,
    this.fullWidth = false,
    this.leadingIcon,
    this.trailingIcon,
    this.isLoading = false,
    this.customColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final MaisGasButtonVariant variant;
  final MaisGasButtonSize size;
  final bool fullWidth;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final bool isLoading;
  final Color? customColor;

  @override
  State<MaisGasButton> createState() => _MaisGasButtonState();
}

class _MaisGasButtonState extends State<MaisGasButton> {
  bool _pressed = false;

  double get _height => switch (widget.size) {
        MaisGasButtonSize.small => 40,
        MaisGasButtonSize.medium => 48,
        MaisGasButtonSize.large => 56,
      };

  EdgeInsets get _padding => switch (widget.size) {
        MaisGasButtonSize.small =>
          const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        MaisGasButtonSize.medium =>
          const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        MaisGasButtonSize.large =>
          const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final enabled = widget.onPressed != null && !widget.isLoading;

    final Color bg;
    final Color fg;
    BorderSide? border;

    switch (widget.variant) {
      case MaisGasButtonVariant.primary:
        bg = widget.customColor ?? colors.primary;
        fg = colors.onPrimary;
      case MaisGasButtonVariant.secondary:
        bg = widget.customColor ?? colors.secondary;
        fg = colors.onSecondary;
      case MaisGasButtonVariant.outline:
        bg = Colors.transparent;
        fg = widget.customColor ?? colors.primaryText;
        border = BorderSide(color: colors.outline, width: 1.2);
      case MaisGasButtonVariant.ghost:
        bg = Colors.transparent;
        fg = widget.customColor ?? colors.primary;
    }

    final content = Row(
      mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
        ] else ...[
          if (widget.leadingIcon != null) ...[
            Icon(widget.leadingIcon, size: 20, color: fg),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(
              widget.label,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (widget.trailingIcon != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Icon(widget.trailingIcon, size: 20, color: fg),
          ],
        ],
      ],
    );

    return AnimatedScale(
      scale: _pressed && enabled ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.55,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadii.lgAll,
            side: border ?? BorderSide.none,
          ),
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            borderRadius: AppRadii.lgAll,
            child: Container(
              height: _height,
              width: widget.fullWidth ? double.infinity : null,
              padding: _padding,
              alignment: Alignment.center,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

