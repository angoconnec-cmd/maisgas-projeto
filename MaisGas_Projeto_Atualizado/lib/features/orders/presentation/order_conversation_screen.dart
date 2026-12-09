import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/order_conversation_repository.dart';

typedef OrderDialler = Future<bool> Function(Uri);

Future<bool> _openDialler(Uri uri) => launchUrl(uri);

Future<void> _callCounterparty(
  BuildContext context, {
  required String orderId,
  required OrderConversationRepository repository,
  required OrderDialler dialler,
}) async {
  String? phone;
  try {
    // Recheck the server in case the delivery ended after the card was drawn.
    phone = (await repository.access(orderId)).phoneForDialler;
  } catch (_) {
    // Do not keep or dial a stale number.
  }
  if (!context.mounted) return;
  if (phone == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('A chamada não está disponível para este pedido.'),
      ),
    );
    return;
  }
  final dialNumber = phone;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Ligar pelo telefone'),
      content: SelectableText(dialNumber),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.call_outlined),
          label: const Text('Abrir telefone'),
          onPressed: () async {
            // Launch from a user gesture, as required by web browsers.
            try {
              if (await dialler(Uri(scheme: 'tel', path: dialNumber))) {
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                return;
              }
            } catch (_) {
              // Keep the selectable number available if no dialler is installed.
            }
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Não foi possível abrir o telefone neste dispositivo.',
                  ),
                ),
              );
            }
          },
        ),
      ],
    ),
  );
}

class OrderContactCard extends StatefulWidget {
  const OrderContactCard({
    super.key,
    required this.orderId,
    required this.status,
    required this.driverView,
    this.repository,
    this.dialler = _openDialler,
  });

  final String orderId;
  final String status;
  final bool driverView;
  final OrderConversationRepository? repository;
  final OrderDialler dialler;

  @override
  State<OrderContactCard> createState() => _OrderContactCardState();
}

class _OrderContactCardState extends State<OrderContactCard> {
  late final _repository =
      widget.repository ?? SupabaseOrderConversationRepository();
  late Future<OrderContact> _access = _repository.access(widget.orderId);

  @override
  void didUpdateWidget(covariant OrderContactCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId ||
        oldWidget.status != widget.status) {
      _access = _repository.access(widget.orderId);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<OrderContact>(
    // Do not show old contact data while an order or phase is changing.
    key: ValueKey((widget.orderId, widget.status)),
    future: _access,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton.icon(
          onPressed: () =>
              setState(() => _access = _repository.access(widget.orderId)),
          icon: const Icon(Icons.refresh),
          label: const Text('Tentar obter contacto'),
        );
      }
      final contact = snapshot.data;
      if (contact == null) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text('A carregar contacto…'),
        );
      }
      final name = contact.name?.trim();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ContactAvatar(
                key: ValueKey(contact.avatarPath),
                repository: _repository,
                path: contact.avatarPath,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name != null && name.isNotEmpty
                          ? name
                          : widget.driverView
                          ? 'Cliente'
                          : 'Entregador',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (contact.plate case final plate? when plate.isNotEmpty)
                      Text(plate),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderConversationScreen(
                      orderId: widget.orderId,
                      repository: _repository,
                      dialler: widget.dialler,
                    ),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(contact.canSend ? 'Mensagens' : 'Ver conversa'),
              ),
              if (contact.phoneForDialler != null)
                OutlinedButton.icon(
                  onPressed: () => _callCounterparty(
                    context,
                    orderId: widget.orderId,
                    repository: _repository,
                    dialler: widget.dialler,
                  ),
                  icon: const Icon(Icons.call_outlined),
                  label: const Text('Ligar'),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _ContactAvatar extends StatefulWidget {
  const _ContactAvatar({super.key, required this.repository, this.path});

  final OrderConversationRepository repository;
  final String? path;

  @override
  State<_ContactAvatar> createState() => _ContactAvatarState();
}

class _ContactAvatarState extends State<_ContactAvatar> {
  late final _url = widget.path == null
      ? null
      : widget.repository.avatarUrl(widget.path!);

  @override
  Widget build(BuildContext context) {
    const fallback = CircleAvatar(child: Icon(Icons.person_outline));
    return FutureBuilder<String>(
      future: _url,
      builder: (_, snapshot) {
        if (!snapshot.hasData) return fallback;
        return ClipOval(
          child: Image.network(
            snapshot.data!,
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, error, stack) => fallback,
          ),
        );
      },
    );
  }
}

class OrderConversationScreen extends StatefulWidget {
  const OrderConversationScreen({
    super.key,
    required this.orderId,
    this.repository,
    this.dialler = _openDialler,
    this.refreshEvery = const Duration(seconds: 5),
  });

  final String orderId;
  final OrderConversationRepository? repository;
  final OrderDialler dialler;
  final Duration refreshEvery;

  @override
  State<OrderConversationScreen> createState() =>
      _OrderConversationScreenState();
}

class _OrderConversationScreenState extends State<OrderConversationScreen>
    with WidgetsBindingObserver {
  late final _repository =
      widget.repository ?? SupabaseOrderConversationRepository();
  final _draft = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <int, OrderMessage>{};
  Timer? _timer;
  OrderContact? _access;
  bool _loading = true;
  bool _refreshing = false;
  bool _sending = false;
  bool _more = false;
  String? _warning;
  String? _sendWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
    _timer = Timer.periodic(widget.refreshEvery, (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent != false &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_refresh(keepScroll: true));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_refresh(keepScroll: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _draft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool older = false, bool keepScroll = false}) async {
    if (_refreshing || !mounted || (older && _messages.isEmpty)) return;
    _refreshing = true;
    final oldest = _messages.keys.fold<int?>(
      null,
      (min, id) => min == null || id < min ? id : min,
    );
    final oldNewest = _messages.keys.fold<int?>(
      null,
      (max, id) => max == null || id > max ? id : max,
    );
    try {
      final access = await _repository.access(widget.orderId);
      final batch = await _repository.messages(
        widget.orderId,
        beforeId: older ? oldest : null,
      );
      if (!mounted) return;
      setState(() {
        _access = access;
        final reset =
            !older &&
            (oldNewest == null ||
                (batch.length >= orderMessagePageSize &&
                    batch.every((value) => value.id > oldNewest)));
        if (reset) _messages.clear();
        for (final entry in batch) {
          _messages[entry.id] = entry;
        }
        if (older || reset) _more = batch.length >= orderMessagePageSize;
        _warning = null;
      });
      if (!older && !keepScroll && _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    } on PostgrestException catch (error) {
      if (mounted)
        setState(() {
          if (error.code == '42501' ||
              error.code == 'PGRST301' ||
              error.code == 'PGRST303') {
            _access = null;
            _messages.clear();
            _more = false;
            _warning = 'A conversa não está disponível para esta conta.';
          } else {
            _warning = 'Não foi possível actualizar a conversa.';
          }
        });
    } catch (_) {
      if (mounted)
        setState(() => _warning = 'Não foi possível actualizar a conversa.');
    } finally {
      _refreshing = false;
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final body = _draft.text.trim();
    if (_sending || _access?.canSend != true || body.isEmpty) return;
    if (body.runes.length > orderMessageMaxLength) {
      setState(
        () => _sendWarning =
            'A mensagem é demasiado longa. Reduza o texto e tente de novo.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _sendWarning = null;
    });
    try {
      await _repository.send(widget.orderId, body);
      if (!mounted) return;
      if (_draft.text.trim() == body) _draft.clear();
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(
        () => _sendWarning = switch ((error.code, error.message)) {
          ('42501', _) => 'Já não é possível enviar mensagens neste pedido.',
          ('P0001', 'message rate limit exceeded') =>
            'Foram enviadas muitas mensagens. Espere um minuto e tente novamente.',
          _ =>
            'Não foi possível confirmar o envio. Actualize a conversa antes de tentar de novo.',
        },
      );
      await _refresh(keepScroll: true);
    } catch (_) {
      if (mounted)
        setState(
          () => _sendWarning =
              'Não foi possível confirmar o envio. Actualize a conversa antes de tentar de novo.',
        );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final messages = _messages.values.toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversa do pedido'),
        actions: [
          if (access?.phoneForDialler != null)
            IconButton(
              tooltip: 'Ligar',
              icon: const Icon(Icons.call_outlined),
              onPressed: () => _callCounterparty(
                context,
                orderId: widget.orderId,
                repository: _repository,
                dialler: widget.dialler,
              ),
            ),
          IconButton(
            tooltip: 'Actualizar conversa',
            onPressed: () => _refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                  child: Text(
                    'A conversa fica ligada ao pedido. A equipa pode consultá-la se for necessário investigar uma irregularidade.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (_warning case final warning?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        warning,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : messages.isEmpty
                      ? Center(
                          child: Text(
                            access == null
                                ? 'Sem conversa disponível.'
                                : 'Ainda não há mensagens neste pedido.',
                          ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          reverse: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          itemCount: messages.length + (_more ? 1 : 0),
                          itemBuilder: (_, index) => index == messages.length
                              ? Center(
                                  child: TextButton(
                                    onPressed: () => _refresh(older: true),
                                    child: const Text(
                                      'Ver mensagens anteriores',
                                    ),
                                  ),
                                )
                              : _MessageBubble(
                                  message: messages[index],
                                  mine:
                                      messages[index].senderId ==
                                      _repository.viewerId,
                                ),
                        ),
                ),
                if (_sendWarning case final warning?)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Semantics(liveRegion: true, child: Text(warning)),
                  ),
                if (access?.canSend == true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 12, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _draft,
                            maxLength: orderMessageMaxLength,
                            maxLines: 4,
                            minLines: 1,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Escrever mensagem',
                              border: OutlineInputBorder(),
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          tooltip: 'Enviar mensagem',
                          icon: const Icon(Icons.send_outlined),
                          onPressed: _sending ? null : _send,
                        ),
                      ],
                    ),
                  )
                else if (access != null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Conversa encerrada. O histórico continua disponível.',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine});

  final OrderMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(message.createdAt.toLocal()),
      alwaysUse24HourFormat: true,
    );
    final author = mine ? 'Eu' : 'Contacto';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$author · $time: ${message.body}',
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: mine ? const Color(0xFFFFEDE0) : const Color(0xFFF0F0F0),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$author · $time',
                  style: const TextStyle(
                    color: Color(0xFF6D5142),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                SelectionArea(
                  child: Text(
                    message.body,
                    style: const TextStyle(color: Color(0xFF211714)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
