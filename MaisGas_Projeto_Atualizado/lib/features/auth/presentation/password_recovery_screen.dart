import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_auth_service.dart';

const recoveryWebAddress = 'https://maisgas-projeto.vercel.app/?recuperar=1';
const _recoveryConfirmation =
    'Se existir uma conta com este e-mail, aguarde a mensagem de recuperação. '
    'Verifique o spam e abra a ligação no mesmo navegador onde fez o pedido.';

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
  bool _busy = false;
  bool _requested = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    final address = _email.text.trim();
    if (_busy || _requested) return;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      setState(() => _error = 'Introduza um e-mail válido.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.sendRecovery ??
          SupabaseAuthService.instance.requestPasswordRecovery)(address);
    } catch (_) {
      // Retain the neutral confirmation for all outcomes.
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _requested = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _RecoveryPage(
    title: 'Recuperar senha',
    children: [
      if (_requested)
        const Text(_recoveryConfirmation, key: Key('recovery-confirmation'))
      else ...[
        const Text('Indique o e-mail usado para criar a conta +Gás.'),
        const SizedBox(height: 18),
        TextField(
          controller: _email,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(labelText: 'E-mail', errorText: _error),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _request,
          child: Text(_busy ? 'A processar…' : 'Pedir ligação de recuperação'),
        ),
      ],
      if (widget.onBackToLogin case final goBack?)
        TextButton(
          onPressed: _busy ? null : goBack,
          child: const Text('Voltar a entrar'),
        ),
    ],
  );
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
