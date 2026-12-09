import 'package:flutter/material.dart';

/// Displays a submitted driver application. Status checks are owned by the
/// caller: the panel does not poll, set a deadline or infer an approval.
class DriverApprovalPendingPanel extends StatelessWidget {
  const DriverApprovalPendingPanel({
    super.key,
    this.checking = false,
    this.feedback,
    this.onCheck,
  });

  final bool checking;
  final String? feedback;
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    final reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final heading = checking ? 'A consultar o estado…' : 'Em análise';
    final statusColour = colours.onSecondaryContainer;
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: colours.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Icon(Icons.hourglass_top_rounded, color: statusColour, size: 30),
      ),
    );
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          colours.primary.withValues(alpha: 0.06),
          colours.surface,
        ),
        border: Border.all(color: colours.outlineVariant),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: badge),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(
                'Candidatura enviada',
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(
                heading,
                key: const Key('driver-approval-status'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'A equipa do +Gás vai verificar os seus dados e documentos. '
              'Só poderá aceitar entregas depois de ser aprovado.',
            ),
            const SizedBox(height: 18),
            const _ApprovalStep(
              icon: Icons.check_circle_outline,
              label: 'Candidatura recebida',
            ),
            const SizedBox(height: 10),
            const _ApprovalStep(
              icon: Icons.fact_check_outlined,
              label: 'Verificação pela equipa',
            ),
            if (feedback case final message?
                when message.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Semantics(liveRegion: true, child: Text(message)),
            ],
            if (onCheck != null) ...[
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    foregroundColor: colours.onSurface,
                  ),
                  onPressed: checking ? null : onCheck,
                  icon: checking && !reduceMotion
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: const Text('Verificar aprovação'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (reduceMotion) return content;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      child: content,
      builder: (_, value, child) => Opacity(
        opacity: 0.8 + value * 0.2,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 9),
          child: child,
        ),
      ),
    );
  }
}

class _ApprovalStep extends StatelessWidget {
  const _ApprovalStep({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Icon(icon, size: 20)),
      const SizedBox(width: 10),
      Expanded(child: Text(label)),
    ],
  );
}
