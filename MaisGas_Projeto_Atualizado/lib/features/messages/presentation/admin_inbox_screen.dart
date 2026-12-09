import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared/widgets/app_notice.dart';

class AdminInboxButton extends StatelessWidget {
  const AdminInboxButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Mensagens do +Gás',
    icon: const Icon(Icons.mail_outline_rounded),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const AdminInboxScreen()),
    ),
  );
}

class AdminInboxMessage {
  const AdminInboxMessage(
    this.id,
    this.body,
    this.createdAt,
    this.readAt, {
    this.createdAtRaw,
  });

  factory AdminInboxMessage.fromJson(Map<String, dynamic> json) =>
      AdminInboxMessage(
        json['id'] as String,
        json['body'] as String,
        DateTime.parse(json['created_at'] as String),
        json['read_at'] == null
            ? null
            : DateTime.parse(json['read_at'] as String),
        createdAtRaw: json['created_at'] as String,
      );

  final String id;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? createdAtRaw;
}

const _pageSize = 30;

Future<List<AdminInboxMessage>> fetchMyAdminMessages(
  AdminInboxMessage? cursor,
) async {
  final data = await Supabase.instance.client.rpc(
    'list_my_admin_messages',
    params: {
      'p_before':
          cursor?.createdAtRaw ?? cursor?.createdAt.toUtc().toIso8601String(),
      'p_limit': _pageSize,
      if (cursor != null) 'p_before_id': cursor.id,
    },
  );
  return (data as List<dynamic>)
      .map(
        (item) =>
            AdminInboxMessage.fromJson(Map<String, dynamic>.from(item as Map)),
      )
      .toList(growable: false);
}

Future<void> _markMessageRead(String id) async {
  final marked = await Supabase.instance.client.rpc(
    'mark_admin_message_read',
    params: {'p_id': id},
  );
  if (marked != true) throw StateError('Message unavailable');
}

Stream<String?> _watchInboxUser() async* {
  final auth = Supabase.instance.client.auth;
  yield auth.currentUser?.id;
  yield* auth.onAuthStateChange.map((event) => event.session?.user.id);
}

class AdminInboxScreen extends StatefulWidget {
  const AdminInboxScreen({
    super.key,
    this.fetch = fetchMyAdminMessages,
    this.markRead = _markMessageRead,
    this.watchUser = _watchInboxUser,
  });

  final Future<List<AdminInboxMessage>> Function(AdminInboxMessage?) fetch;
  final Future<void> Function(String) markRead;
  final Stream<String?> Function() watchUser;

  @override
  State<AdminInboxScreen> createState() => _AdminInboxScreenState();
}

class _AdminInboxScreenState extends State<AdminInboxScreen> {
  List<AdminInboxMessage> _messages = [];
  var _busy = false;
  var _failed = false;
  var _more = false;
  var _opening = false;
  var _sessionEnded = false;
  String? _userId;
  StreamSubscription<String?>? _subscription;
  DialogRoute<void>? _dialog;

  @override
  void initState() {
    super.initState();
    _subscription = widget.watchUser().listen((userId) {
      if (!mounted || _sessionEnded) return;
      if (userId == null || (_userId != null && _userId != userId)) {
        _clearSession();
      } else {
        _userId = userId;
      }
    }, onError: (Object _) => _clearSession());
    _load();
  }

  void _clearSession() {
    if (!mounted || _sessionEnded) return;
    setState(() {
      _sessionEnded = true;
      _messages = [];
    });
    final dialog = _dialog;
    if (dialog != null && dialog.isActive) {
      dialog.navigator?.removeRoute(dialog);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (_busy || _sessionEnded) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final page = await widget.fetch(append ? _messages.last : null);
      if (!mounted || _sessionEnded) return;
      setState(() {
        _messages = append ? [..._messages, ...page] : page;
        _more = page.length == _pageSize;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(DateTime time) {
    final local = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _open(AdminInboxMessage message) async {
    if (_opening || _sessionEnded) return;
    _opening = true;
    try {
      final navigator = Navigator.of(context, rootNavigator: true);
      final dialog = DialogRoute<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Mensagem do +Gás'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_date(message.createdAt)),
                const SizedBox(height: 12),
                SelectableText(message.body),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
      _dialog = dialog;
      final detail = navigator.push(dialog);
      var readFailed = false;
      if (message.readAt == null) {
        try {
          await widget.markRead(message.id);
          if (mounted && !_sessionEnded) {
            setState(() {
              _messages = [
                for (final item in _messages)
                  if (item.id == message.id)
                    AdminInboxMessage(
                      item.id,
                      item.body,
                      item.createdAt,
                      DateTime.now(),
                      createdAtRaw: item.createdAtRaw,
                    )
                  else
                    item,
              ];
            });
          }
        } catch (_) {
          readFailed = true;
        }
      }
      await detail;
      if (mounted && !_sessionEnded && readFailed) {
        AppNotice.show(
          context,
          'Não foi possível confirmar a leitura. Abre a mensagem de novo.',
          tone: AppNoticeTone.error,
        );
      }
    } finally {
      _opening = false;
      _dialog = null;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mensagens do +Gás'),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _busy || _sessionEnded ? null : () => _load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _sessionEnded
        ? const Center(
            child: Text(
              'Sessão terminada. Entra de novo para ver as mensagens.',
            ),
          )
        : RefreshIndicator(
            onRefresh: () => _load(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_failed)
                  ListTile(
                    title: const Text(
                      'Não foi possível carregar as mensagens.',
                    ),
                    trailing: TextButton(
                      onPressed: () => _load(),
                      child: const Text('Tentar de novo'),
                    ),
                  ),
                if (!_busy && !_failed && _messages.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Ainda não recebeste mensagens.'),
                  ),
                for (final message in _messages)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        message.readAt == null
                            ? Icons.mark_email_unread_outlined
                            : Icons.drafts_outlined,
                      ),
                      title: Text(
                        message.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_date(message.createdAt)} · ${message.readAt == null ? 'Por ler' : 'Lida'}',
                      ),
                      onTap: () => _open(message),
                    ),
                  ),
                if (_more && !_failed)
                  TextButton(
                    onPressed: _busy ? null : () => _load(append: true),
                    child: const Text('Carregar mais'),
                  ),
              ],
            ),
          ),
  );
}
