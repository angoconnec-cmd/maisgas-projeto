import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/support_repository.dart';
import '../../../shared/widgets/app_notice.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({
    super.key,
    this.orderId,
    this.initialCategory,
    this.isDriver = false,
    this.initialTicketId,
    this.repository,
  });

  final String? orderId;
  final String? initialCategory;
  final bool isDriver;
  final String? initialTicketId;
  final SupportRepository? repository;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  late final SupportRepository _repo =
      widget.repository ?? SupabaseSupportRepository();
  final _body = TextEditingController();
  final _reply = TextEditingController();
  final _form = GlobalKey<FormState>();
  StreamSubscription<String?>? _session;
  String? _viewer;
  int _context = 0;
  bool _creating = false;
  bool _loading = false;
  bool _sending = false;
  List<SupportTicket>? _tickets;
  SupportTicket? _ticket;
  String? _ticketId;
  String? _error;
  String _category = 'complaint';

  @override
  void initState() {
    super.initState();
    _viewer = _repo.viewerId;
    _category = _validatedCategory(widget.initialCategory);
    if (_viewer != null) _ticketId = widget.initialTicketId;
    _creating =
        widget.initialCategory != null && _viewer != null && _ticketId == null;
    _session = _repo.viewerChanges.listen((_) => _syncSession());
    if (_viewer != null && !_creating) _refresh();
  }

  String _validatedCategory(String? value) {
    if (!supportCategories.containsKey(value) ||
        (widget.isDriver && value == 'no_show') ||
        (value == 'change_driver' &&
            (widget.orderId == null || widget.isDriver))) {
      return 'complaint';
    }
    return value!;
  }

  void _syncSession() {
    if (!mounted || _viewer == _repo.viewerId) return;
    setState(() {
      _viewer = _repo.viewerId;
      _context++;
      _loading = false;
      _sending = false;
      _creating = false;
      _ticketId = null;
      _ticket = null;
      _tickets = null;
      _error = null;
      _category = 'complaint';
      _body.clear();
      _reply.clear();
    });
    if (_viewer != null) _refresh();
  }

  bool _sameContext(int expected) =>
      mounted &&
      expected == _context &&
      _viewer != null &&
      _viewer == _repo.viewerId;

  void _newTicket() {
    if (!_sameContext(_context) || _sending) return;
    setState(() {
      _context++;
      _creating = true;
      _loading = false;
      _error = null;
      _category = _validatedCategory(widget.initialCategory);
      _body.clear();
    });
  }

  void _open(String id) {
    if (!_sameContext(_context) || _sending) return;
    setState(() {
      _context++;
      _creating = false;
      _loading = false;
      _error = null;
      _ticket = null;
      _ticketId = id;
      _reply.clear();
    });
    _refresh();
  }

  void _back() {
    if (_sending) return;
    setState(() {
      _context++;
      _loading = false;
      _creating = false;
      _ticketId = null;
      _ticket = null;
      _error = null;
      _body.clear();
      _reply.clear();
    });
    _refresh();
  }

  Future<void> _refresh() async {
    if (!_sameContext(_context) || _sending || _loading || _creating) return;
    final target = _ticketId;
    final expected = _context;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (target == null) {
        final rows = await _repo.listTickets();
        if (!_sameContext(expected)) return;
        setState(() => _tickets = rows);
      } else {
        final ticket = await _repo.getTicket(target);
        if (!_sameContext(expected)) return;
        setState(() => _ticket = ticket);
      }
    } catch (error) {
      if (!_sameContext(expected)) return;
      setState(() {
        if (error is PostgrestException && error.code == '42501') {
          _ticket = null;
          _tickets = null;
          _reply.clear();
        }
        _error = _friendlyError(
          error,
          'Não foi possível carregar o apoio. Tente novamente.',
        );
      });
    } finally {
      if (_sameContext(expected)) setState(() => _loading = false);
    }
  }

  String _friendlyError(Object error, String fallback) {
    if (error is PostgrestException) {
      return switch (error.code) {
        '42501' => 'Não tem acesso a este pedido de apoio.',
        '23505' =>
          'Já existe um pedido de troca de entregador em análise. Consulte os pedidos de apoio.',
        '22023' =>
          'Esta ação já não está disponível ou os dados não são válidos. Actualize o estado e tente novamente.',
        'P0001' =>
          'Fez vários pedidos há pouco. Aguarde um pouco e tente novamente.',
        _ => fallback,
      };
    }
    return fallback;
  }

  String? _invalidBody(String? value) {
    final count = (value ?? '').trim().runes.length;
    if (count == 0) return 'Escreva uma mensagem.';
    if (count > supportBodyLimit) {
      return 'Use até $supportBodyLimit caracteres.';
    }
    return null;
  }

  Future<void> _create() async {
    if (_loading ||
        _sending ||
        !_sameContext(_context) ||
        _form.currentState?.validate() != true) {
      return;
    }
    final expected = _context;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final id = await _repo.createTicket(
        _category,
        _body.text.trim(),
        widget.orderId,
      );
      if (!mounted || !_sameContext(expected)) return;
      setState(() {
        _sending = false;
        _body.clear();
      });
      _open(id);
      AppNotice.show(
        context,
        'Pedido de apoio enviado à equipa.',
        tone: AppNoticeTone.success,
      );
    } catch (error) {
      if (_sameContext(expected)) {
        setState(() {
          _sending = false;
          _error = _friendlyError(
            error,
            'Não foi possível enviar o pedido de apoio.',
          );
        });
      }
    }
  }

  Future<void> _sendReply() async {
    final ticket = _ticket;
    if (_loading ||
        _sending ||
        ticket == null ||
        !ticket.canReply ||
        !_sameContext(_context) ||
        _form.currentState?.validate() != true) {
      return;
    }
    final expected = _context;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _repo.reply(ticket.id, _reply.text.trim());
      if (!_sameContext(expected)) return;
      setState(() {
        _sending = false;
        _reply.clear();
      });
      await _refresh();
    } catch (error) {
      if (_sameContext(expected)) {
        setState(() {
          _sending = false;
          if (error is PostgrestException && error.code == '42501') {
            _ticket = null;
            _reply.clear();
          }
          _error = _friendlyError(error, 'Não foi possível enviar a resposta.');
        });
      }
    }
  }

  @override
  void dispose() {
    _session?.cancel();
    _body.dispose();
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final innerPage = _creating || _ticketId != null;
    final hasSession = _viewer != null && _viewer == _repo.viewerId;
    return PopScope(
      canPop: !innerPage && !_sending,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && innerPage && !_sending) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_creating ? 'Novo pedido de apoio' : 'Apoio +Gás'),
          leading: innerPage
              ? BackButton(onPressed: _sending ? () {} : _back)
              : null,
          actions: [
            if (!_creating && hasSession)
              IconButton(
                tooltip: 'Actualizar apoio',
                onPressed: _loading || _sending ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        body: !hasSession
            ? const Center(child: Text('Inicie sessão para consultar o apoio.'))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    children: [
                      if (_loading) const LinearProgressIndicator(),
                      if (_creating)
                        ..._creation()
                      else if (_ticketId != null)
                        ..._detail()
                      else
                        ..._list(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _errorLabel() => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        _error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  Widget _status(String status) => Text(
    supportStatusLabel(status),
    style: const TextStyle(fontWeight: FontWeight.w700),
  );

  List<Widget> _list() {
    final rows = _tickets;
    final visible = widget.orderId == null
        ? rows
        : rows?.where((t) => t.orderId == widget.orderId).toList();
    return [
      Text(
        'Meus pedidos de apoio',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      if (widget.orderId != null)
        Text('Pedido #${supportReference(widget.orderId!)}'),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _newTicket,
        icon: const Icon(Icons.add),
        label: const Text('Abrir pedido de apoio'),
      ),
      if (_error != null) _errorLabel(),
      if (visible?.isEmpty == true)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Ainda não tem pedidos de apoio.'),
        ),
      for (final ticket in visible ?? const <SupportTicket>[])
        Card(
          margin: const EdgeInsets.only(top: 12),
          child: ListTile(
            title: Text(ticket.title),
            subtitle: Text(
              [
                if (ticket.orderId != null)
                  'Pedido #${supportReference(ticket.orderId!)}',
                _date(ticket.updatedAt),
              ].join(' · '),
            ),
            trailing: _status(ticket.status),
            onTap: () => _open(ticket.id),
          ),
        ),
    ];
  }

  List<Widget> _creation() => [
    const Text(
      'Explique o que aconteceu. A sua mensagem ficará privada no apoio +Gás.',
    ),
    if (widget.orderId != null)
      Text('Pedido associado: #${supportReference(widget.orderId!)}'),
    const SizedBox(height: 16),
    Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _category,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Assunto'),
            items: [
              for (final entry in supportCategories.entries)
                if ((!widget.isDriver || entry.key != 'no_show') &&
                    (entry.key != 'change_driver' ||
                        (widget.orderId != null && !widget.isDriver)))
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: _sending
                ? null
                : (value) {
                    if (value != null) setState(() => _category = value);
                  },
          ),
          if (_category == 'change_driver')
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'A equipa vai analisar o pedido. O entregador não muda automaticamente.',
              ),
            ),
          if (widget.orderId == null && !widget.isDriver)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Para pedir outro entregador, abra o apoio a partir do pedido em curso.',
              ),
            ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _body,
            enabled: !_sending,
            decoration: const InputDecoration(labelText: 'A sua mensagem'),
            minLines: 3,
            maxLines: 6,
            maxLength: supportBodyLimit,
            validator: _invalidBody,
            textCapitalization: TextCapitalization.sentences,
          ),
          if (_error != null) _errorLabel(),
          FilledButton(
            onPressed: _sending ? null : _create,
            child: Text(_sending ? 'A enviar…' : 'Enviar ao apoio'),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _detail() {
    final ticket = _ticket;
    return [
      if (ticket != null) ...[
        Text(ticket.title, style: Theme.of(context).textTheme.headlineSmall),
        _status(ticket.status),
        if (ticket.orderId != null)
          Text('Pedido #${supportReference(ticket.orderId!)}'),
        const SizedBox(height: 14),
        for (final message in ticket.messages)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    message.fromTeam ? 'Equipa +Gás' : 'Você',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(_date(message.createdAt)),
                  const SizedBox(height: 5),
                  SelectableText(message.body),
                ],
              ),
            ),
          ),
      ],
      if (_error != null) _errorLabel(),
      if (ticket != null && !ticket.canReply)
        const Text(
          'Este pedido de apoio está fechado. Abra um novo pedido de apoio se precisar de mais ajuda.',
        ),
      if (ticket?.canReply == true)
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _reply,
                enabled: !_sending,
                decoration: const InputDecoration(
                  labelText: 'Responder à equipa',
                ),
                minLines: 2,
                maxLines: 4,
                maxLength: supportBodyLimit,
                validator: _invalidBody,
                textCapitalization: TextCapitalization.sentences,
              ),
              FilledButton(
                onPressed: _sending || _loading ? null : _sendReply,
                child: Text(_sending ? 'A enviar…' : 'Enviar resposta'),
              ),
            ],
          ),
        ),
    ];
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    final format = MaterialLocalizations.of(context);
    return '${format.formatShortDate(local)}, ${format.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }
}
