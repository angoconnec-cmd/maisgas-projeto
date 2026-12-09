import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_auth_service.dart';

const recoveryWebAddress = 'https://maisgas-projeto.vercel.app/?recuperar=1';
const _recoveryConfirmation =
    'Se existir uma conta com este e-mail, receberá uma mensagem de recuperação.';

// Keep responses uniform, including provider errors, so this screen cannot
// reveal whether any particular address has a registered account.
class PasswordRecoveryRequestScreen extends StatefulWidget {
  const PasswordRecoveryRequestScreen({
    super.key,
    this.initialEmail = '',
    this.sendRecovery,
    this.onBackToLogin,
  });

  final String initialEmail;
  final Future<void> Function(String)? sendRecovery;
  final VoidCallback? onBackToLogin;

  @override
  State<PasswordRecoveryRequestScreen> createState() =>
      _PasswordRecoveryRequestScreenState();
}

class _PasswordRecoveryRequestScreenState
    extends State<PasswordRecoveryRequestScreen> {
  late final _email = TextEditingController(text: widget.initialEmail);
  final _resendTimers = <String, Timer>{};
  String? _requestedEmail;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final timer in _resendTimers.values) {
      timer.cancel();
    }
    _email.dispose();
    super.dispose();
  }

  Future<void> _request({String? resendAddress}) async {
    if (_busy) return;
    final address = resendAddress ?? _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      setState(() => _error = 'Introduza um e-mail válido.');
      return;
    }
    final cooldownKey = address.toLowerCase();
    if (_resendTimers.containsKey(cooldownKey)) {
      // Returning to the form and submitting the same address does not resend.
      setState(() => _requestedEmail = address);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.sendRecovery ??
          SupabaseAuthService.instance.requestPasswordRecovery)(address);
    } catch (_) {
      // Retain the neutral confirmation, and the same retry UI, for all outcomes.
    } finally {
      if (mounted) {
        _resendTimers[cooldownKey] = Timer(const Duration(minutes: 1), () {
          setState(() => _resendTimers.remove(cooldownKey));
        });
        setState(() {
          _busy = false;
          _requestedEmail = address;
        });
      }
    }
  }

  void _edit() {
    final address = _requestedEmail!;
    _email.value = TextEditingValue(
      text: address,
      selection: TextSelection.collapsed(offset: address.length),
    );
    setState(() {
      _requestedEmail = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final address = _requestedEmail;
    final reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return _RecoveryPage(
      title: 'Recuperar senha',
      children: [
        AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 220),
          // Only the incoming view participates in layout and keyboard navigation.
          layoutBuilder: (currentChild, _) =>
              currentChild ?? const SizedBox.shrink(),
          child: address == null
              ? Column(
                  key: const ValueKey('recovery-form'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Indique o e-mail usado para criar a conta +Gás.',
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _request(),
                      decoration: InputDecoration(
                        labelText: 'E-mail',
                        errorText: _error,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _request,
                      child: Text(
                        _busy ? 'A processar…' : 'Pedir ligação de recuperação',
                      ),
                    ),
                  ],
                )
              : _RecoveryNextSteps(
                  key: const ValueKey('recovery-next-steps'),
                  email: address,
                  busy: _busy,
                  waiting: _resendTimers.containsKey(address.toLowerCase()),
                  onEdit: _edit,
                  onResend: () => _request(resendAddress: address),
                ),
        ),
        if (widget.onBackToLogin case final goBack?)
          TextButton(
            onPressed: _busy ? null : goBack,
            child: const Text('Voltar a entrar'),
          ),
      ],
    );
  }
}

class _RecoveryNextSteps extends StatelessWidget {
  const _RecoveryNextSteps({
    super.key,
    required this.email,
    required this.busy,
    required this.waiting,
    required this.onEdit,
    required this.onResend,
  });
  final String email;
  final bool busy;
  final bool waiting;
  final VoidCallback onEdit;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEFE3),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(
                        Icons.mark_email_unread_outlined,
                        color: Color(0xFF994100),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    'Verifique o seu e-mail',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 8),
                Text(email, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                const Text(
                  _recoveryConfirmation,
                  key: Key('recovery-confirmation'),
                ),
                const SizedBox(height: 16),
                const Text(
                  '1. Abra a caixa de entrada e procure uma mensagem do +Gás.',
                ),
                const SizedBox(height: 8),
                const Text(
                  '2. Se não encontrar a mensagem, verifique a pasta Spam ou Lixo electrónico.',
                ),
                const SizedBox(height: 8),
                const Text(
                  '3. Abra a ligação mais recente no mesmo navegador onde fez o pedido.',
                ),
                const SizedBox(height: 8),
                const Text(
                  '4. Escolha uma nova senha e volte a entrar no +Gás.',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: busy || waiting ? null : onResend,
          child: Text(busy ? 'A processar…' : 'Pedir nova ligação'),
        ),
        if (waiting)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Aguarde 1 minuto antes de pedir uma nova ligação.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
        TextButton(
          onPressed: busy ? null : onEdit,
          child: const Text('Alterar e-mail'),
        ),
      ],
    );
  }
}

/// Only opened after a verified PASSWORD_RECOVERY event, not simply a URL
/// flag or the presence of a normal signed-in session.
class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({
    super.key,
    required this.recoveryUserId,
    required this.isRecoverySession,
    required this.updatePassword,
    required this.onFinished,
  });

  final String recoveryUserId;
  final bool Function(String) isRecoverySession;
  final Future<void> Function(String) updatePassword;
  final Future<void> Function() onFinished;

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _saved = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _saved) return;
    final password = _password.text;
    if (!widget.isRecoverySession(widget.recoveryUserId)) {
      setState(() => _error = 'A ligação já não está activa. Peça outra.');
      return;
    }
    if (password.length < 8 || password != _confirmation.text) {
      setState(
        () => _error = 'Use pelo menos 8 caracteres e confirme a senha.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.updatePassword(password);
      if (!mounted) return;
      _password.clear();
      _confirmation.clear();
      setState(() => _saved = true);
    } on AuthException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.code == 'same_password'
              ? 'Escolha uma senha diferente da anterior.'
              : 'Não foi possível guardar a senha. Peça outra ligação se necessário.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Não foi possível guardar a senha. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _RecoveryPage(
    title: 'Definir nova senha',
    children: [
      if (_saved) ...[
        const Text('Senha alterada. Entre novamente com a nova senha.'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: widget.onFinished,
          child: const Text('Voltar a entrar'),
        ),
      ] else ...[
        const Text('Introduza e confirme uma nova senha para o +Gás.'),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          enabled: !_busy,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(labelText: 'Nova senha'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _confirmation,
          enabled: !_busy,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Confirmar senha'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Guardar nova senha'),
        ),
      ],
    ],
  );
}

class _RecoveryPage extends StatelessWidget {
  const _RecoveryPage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(padding: const EdgeInsets.all(20), children: children),
      ),
    ),
  );
}
