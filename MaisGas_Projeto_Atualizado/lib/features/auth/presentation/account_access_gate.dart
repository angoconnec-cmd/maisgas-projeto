import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/motion.dart';

/// The navigator is discarded on suspension, so no previously opened route,
/// dialog, deep link, or cached in-app screen is available while restricted.
class AccountAccessGate extends StatefulWidget {
  const AccountAccessGate({
    super.key,
    required this.currentUserId,
    required this.userChanges,
    required this.loadAccess,
    required this.sendAppeal,
    required this.signOut,
    required this.child,
    this.interval = const Duration(seconds: 4),
  });

  final String? Function() currentUserId;
  final Stream<String?> userChanges;
  final Future<Map<String, dynamic>> Function() loadAccess;
  final Future<void> Function(String) sendAppeal;
  final Future<void> Function() signOut;
  final Widget child;
  final Duration interval;

  /// Recheck before turning missing, permission-filtered data into a
  /// misleading feature-specific message.
  static Future<void> verifyBeforeAccessError(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AccountAccessScope>()?.verify() ??
      Future<void>.value();

  @override
  State<AccountAccessGate> createState() => _AccountAccessGateState();
}

class _AccountAccessScope extends InheritedWidget {
  const _AccountAccessScope({required this.verify, required super.child});

  final Future<void> Function() verify;

  @override
  bool updateShouldNotify(_AccountAccessScope oldWidget) => false;
}

class _AccountAccessGateState extends State<AccountAccessGate> {
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<String?> _subscription;
  Timer? _timer;
  String? _user;
  Map<String, dynamic>? _access;
  bool _checking = false;
  Future<void>? _request;
  bool _verified = false;
  bool _failed = false;
  bool _signingOut = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _user = widget.currentUserId();
    _subscription = widget.userChanges.listen(
      (_) => _syncUser(),
      onError: (_, __) {},
    );
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        // Flutter web stays inactive when the active tab/window loses focus
        // but is still visible, including while using the admin in another tab.
        if (state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive) {
          _syncUser();
          if (_user != null) unawaited(_check());
        }
      },
    );
    _timer = Timer.periodic(widget.interval, (_) {
      _syncUser();
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null ||
          state == AppLifecycleState.resumed ||
          state == AppLifecycleState.inactive) {
        unawaited(_check());
      }
    });
    if (_user != null) unawaited(_check());
  }

  void _syncUser() {
    if (!mounted) return;
    final id = widget.currentUserId();
    if (id == _user) return;
    setState(() {
      _user = id;
      _access = null;
      _verified = false;
      _failed = false;
      _checking = false;
      _request = null;
      _generation++;
    });
    if (id != null) unawaited(_check());
  }

  Future<void> _check() {
    final user = _user;
    if (user == null || _signingOut || !mounted) return Future<void>.value();
    final generation = _generation;
    return _request ??= Future<void>.microtask(() async {
      if (mounted && generation == _generation) await _load(user);
    });
  }

  Future<void> _verifyBeforeAccessError() {
    _syncUser();
    if (_user != null && _verified) setState(() => _verified = false);
    return _check();
  }

  Future<void> _load(String user) async {
    final generation = _generation;
    setState(() {
      _checking = true;
      _failed = false;
    });
    try {
      final status = await widget.loadAccess().timeout(
        const Duration(seconds: 6),
      );
      if (!mounted ||
          generation != _generation ||
          user != widget.currentUserId())
        return;
      if (!const {
        'active',
        'suspended',
        'unavailable',
      }.contains(status['state'])) {
        throw const FormatException('Invalid account state');
      }
      setState(() {
        _access = status;
        _verified = true;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _verified = false;
        _failed = true;
      });
    } finally {
      if (mounted && generation == _generation) {
        _request = null;
        setState(() => _checking = false);
      }
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.signOut();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    unawaited(_subscription.cancel());
    super.dispose();
  }

  Widget _shell(Widget child) => Material(
    color: const Color(0xFFFFF6EE),
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Color(0xFFE8DAD0)),
              ),
              child: Padding(padding: const EdgeInsets.all(24), child: child),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_user == null) return widget.child;
    final state = _access?['state'];
    final signOut = TextButton(
      onPressed: _signingOut ? null : _signOut,
      child: const Text('Sair da conta'),
    );
    if (state == 'suspended' || state == 'unavailable') {
      final restricted = _shell(
        state == 'suspended'
            ? MotionEntry(
                duration: 320,
                child: _SuspensionNotice(
                  key: ValueKey(_user),
                  access: _access!,
                  send: (body) async {
                    await widget.sendAppeal(body);
                    await _check();
                  },
                  refresh: _checking ? null : _check,
                  signOut: signOut,
                  verificationFailed: _failed,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Conta indisponível',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Não é possível aceder à plataforma com esta conta.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _checking ? null : _check,
                    child: const Text('Verificar acesso'),
                  ),
                  signOut,
                ],
              ),
      );
      // A separate navigator supplies an Overlay for the appeal text field
      // without restoring the original route stack.
      return Navigator(
        pages: [
          MaterialPage<void>(
            key: ValueKey(('account-restricted', _user)),
            child: PopScope(canPop: false, child: restricted),
          ),
        ],
        onDidRemovePage: (_) {},
      );
    }
    // Preserve the current route through routine checks. While not verified the
    // route is offstage, with no focus or interaction and no visible private data.
    final permitted = _verified && state == 'active';
    return _AccountAccessScope(
      verify: _verifyBeforeAccessError,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: !permitted,
            child: ExcludeFocus(
              excluding: !permitted,
              child: TickerMode(enabled: permitted, child: widget.child),
            ),
          ),
          if (!permitted)
            _shell(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verificação de acesso',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  if (_checking)
                    const LinearProgressIndicator()
                  else
                    const Text(
                      'Não foi possível confirmar o estado da conta. Verifica a ligação e tenta novamente.',
                    ),
                  const SizedBox(height: 12),
                  if (_failed)
                    OutlinedButton(
                      onPressed: _check,
                      child: const Text('Tentar novamente'),
                    ),
                  signOut,
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SuspensionNotice extends StatefulWidget {
  const _SuspensionNotice({
    super.key,
    required this.access,
    required this.send,
    required this.refresh,
    required this.signOut,
    required this.verificationFailed,
  });

  final Map<String, dynamic> access;
  final Future<void> Function(String) send;
  final VoidCallback? refresh;
  final Widget signOut;
  final bool verificationFailed;

  @override
  State<_SuspensionNotice> createState() => _SuspensionNoticeState();
}

class _SuspensionNoticeState extends State<_SuspensionNotice> {
  final _body = TextEditingController();
  bool _instructions = false;
  bool _form = false;
  bool _sending = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    if (_sending) return;
    if (text.isEmpty) {
      setState(
        () => _error =
            'Explica por que consideras que a suspensão deve ser revista.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.send(text);
      if (mounted)
        setState(() {
          _submitted = true;
          _form = false;
          _body.clear();
        });
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Não foi possível enviar. Verifica a ligação e tenta novamente.',
        );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = FilledButton.styleFrom(
      backgroundColor: const Color(0xFFFF6A13),
      foregroundColor: const Color(0xFF14110F),
      minimumSize: const Size(0, 48),
    );
    final reason = widget.access['reason'] as String?;
    final category = widget.access['category'];
    final appeal = widget.access['appeal'] as Map?;
    final responses = (appeal?['messages'] as List? ?? const [])
        .whereType<Map>()
        .where((entry) => entry['from_team'] == true);
    final appealStatus = switch (appeal?['status']) {
      'resolved' => 'Contestação encerrada',
      'in_progress' => 'Contestação em análise',
      _ => 'Contestação recebida',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFFDE8E7),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Icon(
                Icons.lock_outline,
                color: Color(0xFF93231A),
                size: 30,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          '+GÁS  /  ESTADO DA CONTA',
          style: TextStyle(
            color: Color(0xFF6B4035),
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            'A tua conta foi suspensa',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(switch (category) {
          'terms' =>
            'A tua conta foi suspensa por violação dos Termos de Utilização do +Gás.',
          'security' => 'A tua conta foi suspensa por motivos de segurança.',
          _ =>
            'O acesso à plataforma está bloqueado enquanto a suspensão estiver em vigor.',
        }),
        const SizedBox(height: 18),
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFFFF6EE),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Motivo da suspensão',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  reason ??
                      'Não foi publicado um motivo para esta suspensão. Podes pedir esclarecimentos ao apoio.',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (appeal != null || _submitted) ...[
          Text(appealStatus, style: theme.textTheme.titleMedium),
          const SizedBox(height: 5),
          if (responses.isEmpty)
            const Text(
              'A tua mensagem foi enviada à equipa. A resposta ficará disponível neste ecrã.',
            ),
          for (final response in responses)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText('Equipa +Gás: ${response['body']}'),
            ),
        ] else
          AnimatedSize(
            duration: motion(context, 220),
            alignment: Alignment.topCenter,
            curve: Curves.easeOutCubic,
            child: !_instructions
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'A suspensão impede o acesso aos pedidos e às outras funções. Se achas que houve um erro, podes pedir uma revisão.',
                      ),
                      const SizedBox(height: 12),
                      PressFeedback(
                        child: FilledButton.icon(
                          style: primary,
                          onPressed: () => setState(() => _instructions = true),
                          icon: const Icon(Icons.info_outline),
                          label: const Text('Ver como contestar'),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Como pedir uma revisão',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '1. Explica por que consideras que houve um erro.',
                      ),
                      const SizedBox(height: 4),
                      const Text('2. Envia a contestação à equipa de apoio.'),
                      const SizedBox(height: 4),
                      const Text(
                        '3. Consulta a resposta neste ecrã. O acesso só volta quando a equipa levantar a suspensão.',
                      ),
                      const SizedBox(height: 14),
                      if (!_form)
                        PressFeedback(
                          child: FilledButton.icon(
                            style: primary,
                            onPressed: () => setState(() => _form = true),
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('Contestar suspensão'),
                          ),
                        )
                      else ...[
                        TextField(
                          controller: _body,
                          maxLength: 2000,
                          minLines: 3,
                          maxLines: 5,
                          enabled: !_sending,
                          decoration: InputDecoration(
                            labelText: 'Mensagem para o apoio',
                            errorText: _error,
                          ),
                        ),
                        FilledButton(
                          style: primary,
                          onPressed: _sending ? null : _send,
                          child: Text(
                            _sending ? 'A enviar…' : 'Enviar contestação',
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        if (widget.verificationFailed)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text('Não foi possível actualizar. Verifica a ligação.'),
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: widget.refresh,
          child: const Text('Verificar acesso e resposta'),
        ),
        widget.signOut,
      ],
    );
  }
}
