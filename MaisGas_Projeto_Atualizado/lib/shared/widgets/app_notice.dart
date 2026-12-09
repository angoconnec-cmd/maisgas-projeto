import 'dart:async';

import 'package:flutter/material.dart';

enum AppNoticeTone { success, warning, error, info }

/// Compact feedback for actions, not a replacement for persistent form errors.
abstract final class AppNotice {
  static final _active = Expando<OverlayEntry>('active +Gás notice');

  static void show(
    BuildContext context,
    String message, {
    AppNoticeTone tone = AppNoticeTone.info,
  }) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final previous = _active[overlay];
    if (previous != null) {
      previous.remove();
      previous.dispose();
    }

    late final OverlayEntry entry;
    void remove() {
      if (!overlay.mounted || _active[overlay] != entry) return;
      _active[overlay] = null;
      entry.remove();
      entry.dispose();
    }

    entry = OverlayEntry(
      builder: (_) => _NoticeCard(message: message, tone: tone, remove: remove),
    );
    _active[overlay] = entry;
    overlay.insert(entry);
  }
}

class _NoticeCard extends StatefulWidget {
  const _NoticeCard({
    required this.message,
    required this.tone,
    required this.remove,
  });

  final String message;
  final AppNoticeTone tone;
  final VoidCallback remove;

  @override
  State<_NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends State<_NoticeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    reverseDuration: const Duration(milliseconds: 160),
  );
  Timer? _timer;
  bool _initialized = false;
  bool _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = 1;
    } else {
      _animation.forward();
    }
    if (!MediaQuery.accessibleNavigationOf(context)) {
      _timer = Timer(
        Duration(seconds: widget.tone == AppNoticeTone.error ? 8 : 6),
        _close,
      );
    }
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.remove();
    } else {
      _animation.reverse().whenComplete(() {
        if (mounted) widget.remove();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (title, icon, accent, tint) = switch (widget.tone) {
      AppNoticeTone.success => (
        'Sucesso',
        Icons.check_circle_outline_rounded,
        const Color(0xFF136645),
        const Color(0xFFE4F5ED),
      ),
      AppNoticeTone.warning => (
        'Atenção',
        Icons.warning_amber_rounded,
        const Color(0xFF854B00),
        const Color(0xFFFFF0D6),
      ),
      AppNoticeTone.error => (
        'Erro',
        Icons.error_outline_rounded,
        const Color(0xFFAE271D),
        const Color(0xFFFFEBE8),
      ),
      AppNoticeTone.info => (
        'Informação',
        Icons.info_outline_rounded,
        const Color(0xFF6B402A),
        const Color(0xFFFFF1E6),
      ),
    };
    final textStyle = Theme.of(context).textTheme;
    final progress = _animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 12,
      left: 12,
      right: 12,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: FadeTransition(
            opacity: progress,
            child: SlideTransition(
              position: progress.drive(
                Tween(begin: const Offset(0, -.16), end: Offset.zero),
              ),
              child: Material(
                key: const ValueKey('app-notice'),
                color: Colors.white,
                elevation: 8,
                shadowColor: const Color(0x350C0805),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: accent.withValues(alpha: .25)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 5, 9),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tint,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(9),
                            child: Icon(icon, size: 22, color: accent),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: textStyle.titleSmall?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.message,
                                  style: textStyle.bodyMedium?.copyWith(
                                    color: const Color(0xFF302823),
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: const Color(0xFF6B625C),
                        tooltip: 'Fechar aviso',
                        onPressed: _close,
                      ),
                    ],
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
