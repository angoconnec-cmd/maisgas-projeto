import 'dart:math';

import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';

import '../../../core/services/supabase_auth_service.dart';
import '../../../shared/widgets/app_notice.dart';

Future<bool> runPhoneOtpFlow({
  required BuildContext context,
  required String phone,
  required bool createUser,
}) async {
  try {
    await SupabaseAuthService.instance.requestPhoneOtp(
      phone,
      createUser: createUser,
    );
    if (!context.mounted) return false;
    final verified = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PhoneVerification(phone),
    );
    return verified ?? false;
  } catch (_) {
    if (context.mounted)
      AppNotice.show(
        context,
        'Não foi possível enviar o SMS. Tenta novamente.',
        tone: AppNoticeTone.error,
      );
    return false;
  }
}

class _PhoneVerification extends StatefulWidget {
  const _PhoneVerification(this.phone);
  final String phone;
  @override
  State<_PhoneVerification> createState() => _VerificationState();
}

class _VerificationState extends State<_PhoneVerification> {
  final code = TextEditingController();
  bool busy = false, success = false;
  String? error;
  int attempt = 0;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> verify() async {
    if (busy || code.text.length != 6) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await SupabaseAuthService.instance.verifyPhoneOtp(
        phone: widget.phone,
        token: code.text,
      );
      if (!mounted) return;
      setState(() => success = true);
    } catch (e) {
      if (mounted)
        setState(() {
          attempt++;
          error =
              'Não foi possível verificar o código. Confira os dígitos e tente novamente.';
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('Confirmar telefone'),
      content: success
          ? TweenAnimationBuilder<double>(
              tween: Tween(begin: .7, end: 1),
              duration: motion(context, 520),
              onEnd: () {
                if (mounted) Navigator.pop(context, true);
              },
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: const Icon(
                Icons.check_circle,
                color: Color(0xff1e9e5a),
                size: 52,
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  key: ValueKey(attempt),
                  tween: Tween(begin: 0, end: 1),
                  duration: motion(context, 320),
                  builder: (_, v, c) => Transform.translate(
                    offset: Offset(
                      attempt == 0 ? 0 : 6 * sin(v * 4 * pi) * (1 - v),
                      0,
                    ),
                    child: c,
                  ),
                  child: CodeField(
                    controller: code,
                    length: 6,
                    label: 'Código SMS',
                    enabled: !busy,
                    error: error != null,
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: const TextStyle(color: Color(0xffd92d20)),
                  ),
              ],
            ),
      actions: success
          ? []
          : [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              ValueListenableBuilder(
                valueListenable: code,
                builder: (_, value, __) => FilledButton(
                  onPressed: busy || value.text.length != 6 ? null : verify,
                  child: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Confirmar'),
                ),
              ),
            ],
    ),
  );
}
