import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Duration motion(BuildContext context, int milliseconds) => Duration(
  milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : milliseconds,
);

String kwanzas(num value) =>
    "${value.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')} Kz";

class MotionValue extends StatelessWidget {
  const MotionValue(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motion(context, 300),
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .22),
          end: Offset.zero,
        ).animate(a),
        child: child,
      ),
    ),
    child: Text(text, key: ValueKey(text), style: style),
  );
}

class MotionEntry extends StatelessWidget {
  const MotionEntry({super.key, required this.child, this.duration = 300});
  final Widget child;
  final int duration;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: motion(context, duration),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, (1 - v) * 10), child: child),
    ),
  );
}

class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'A carregar',
    child: MotionEntry(
      child: Column(
        children: List.generate(
          3,
          (_) => Container(
            height: 64,
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    ),
  );
}

class CodeField extends StatefulWidget {
  const CodeField({
    super.key,
    required this.controller,
    required this.length,
    required this.label,
    this.enabled = true,
    this.error = false,
  });
  final TextEditingController controller;
  final int length;
  final String label;
  final bool enabled, error;
  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  final focus = FocusNode();
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.label),
      Stack(
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([widget.controller, focus]),
            builder: (_, __) {
              final text = widget.controller.text;
              return ExcludeSemantics(
                child: Row(
                  children: List.generate(
                    widget.length,
                    (i) => Expanded(
                      child: AnimatedContainer(
                        duration: motion(context, 180),
                        margin: EdgeInsets.symmetric(
                          horizontal: text.length == widget.length ? 1 : 3,
                        ),
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: widget.error
                                ? const Color(0xffd92d20)
                                : focus.hasFocus && i == text.length
                                ? const Color(0xffff6a13)
                                : Colors.black26,
                          ),
                        ),
                        child: MotionValue(i < text.length ? text[i] : ''),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              alwaysIncludeSemantics: true,
              child: TextField(
                controller: widget.controller,
                focusNode: focus,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(widget.length),
                ],
                decoration: InputDecoration(labelText: widget.label),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

class SlideConfirm extends StatefulWidget {
  const SlideConfirm({
    super.key,
    required this.label,
    required this.busy,
    required this.confirm,
  });
  final String label;
  final bool busy;
  final VoidCallback confirm;
  @override
  State<SlideConfirm> createState() => _SlideConfirmState();
}

class _SlideConfirmState extends State<SlideConfirm> {
  double progress = 0;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) => GestureDetector(
      excludeFromSemantics: true,
      onHorizontalDragUpdate: widget.busy
          ? null
          : (d) => setState(
              () =>
                  progress = (progress + d.delta.dx / box.maxWidth).clamp(0, 1),
            ),
      onHorizontalDragCancel: () => setState(() => progress = 0),
      onHorizontalDragEnd: (_) {
        if (progress > .65 && !widget.busy) {
          HapticFeedback.selectionClick();
          widget.confirm();
        }
        setState(() => progress = 0);
      },
      child: FilledButton(
        onPressed: widget.busy ? null : widget.confirm,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment(-1 + 2 * progress, 0),
              child: const Icon(Icons.chevron_right),
            ),
            if (widget.busy)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Text(widget.label),
          ],
        ),
      ),
    ),
  );
}

class PressFeedback extends StatefulWidget {
  const PressFeedback({super.key, required this.child});
  final Widget child;
  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool down = false;
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => down = true),
    onPointerUp: (_) => setState(() => down = false),
    onPointerCancel: (_) => setState(() => down = false),
    child: AnimatedScale(
      scale: down ? 0.94 : 1,
      duration: motion(context, 125),
      curve: Curves.easeOutBack,
      child: widget.child,
    ),
  );
}
