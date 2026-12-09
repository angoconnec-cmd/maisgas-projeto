import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_auth_service.dart';

String signupCodeError(Object error) =>
    error is AuthException &&
        (error.statusCode == '429' || error.code == 'over_request_rate_limit')
    ? 'Demasiadas tentativas. Aguarda um momento e tenta novamente.'
    : 'O código não foi aceite. Se tiver expirado ou já tiver sido usado, '
          'tenta entrar ou pede um código novo.';

class EmailConfirmationScreen extends StatefulWidget {
  const EmailConfirmationScreen({super.key, this.initialEmail = ''});
  final String initialEmail;

  @override
  State<EmailConfirmationScreen> createState() =>
      _EmailConfirmationScreenState();
}

class _EmailConfirmationScreenState extends State<EmailConfirmationScreen> {
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  bool _busy = false;
  String _status = '';

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run({required bool resend}) async {
    if (_busy) return;
    final email = _email.text.trim();
    final code = _code.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email) ||
        (!resend && !RegExp(r'^\d{6,10}$').hasMatch(code))) {
      setState(() => _status = 'Confere o e-mail e, para confirmar, o código.');
      return;
    }
    setState(() => _busy = true);
    const resendFeedback =
        'Se o e-mail tiver uma confirmação pendente, '
        'verifica a caixa de entrada e o spam. Usa a mensagem mais recente.';
    try {
      final service = SupabaseAuthService.instance;
      if (resend) {
        await service.resendEmailConfirmation(email);
        if (mounted) setState(() => _status = resendFeedback);
      } else {
        await service.verifyEmailConfirmation(email: email, code: code);
        if (mounted) Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _status = resend ? resendFeedback : signupCodeError(error),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Confirmar e-mail')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Abre a mensagem mais recente do +Gás e introduz o '
                'código. Se a mensagem trouxer um link, segue-o e volta para '
                'iniciar sessão. Se já confirmaste o e-mail, podes entrar.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'E-mail'),
                enabled: !_busy,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: const InputDecoration(labelText: 'Código'),
                enabled: !_busy,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : () => _run(resend: false),
                child: const Text('Confirmar código'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _run(resend: true),
                child: const Text('Pedir novo código ou link'),
              ),
              Semantics(liveRegion: true, child: Text(_status)),
            ],
          ),
        ),
      ),
    ),
  );
}
