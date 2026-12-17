import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/browser_push_service.dart';

class BrowserPushPrompt extends StatefulWidget {
  const BrowserPushPrompt({super.key, required this.isDriver});
  final bool isDriver;

  @override
  State<BrowserPushPrompt> createState() => _BrowserPushPromptState();
}

class _BrowserPushPromptState extends State<BrowserPushPrompt> {
  SharedPreferences? _preferences;
  String? _owner;
  bool _collapsed = false;
  bool _active = false;
  bool _working = false;
  String? _feedback;
  String get _key => 'gasBrowserPush:$_owner';

  @override
  void initState() {
    super.initState();
    if (BrowserPushService.supported) unawaited(_load());
  }

  Future<void> _load() async {
    final owner = Supabase.instance.client.auth.currentUser?.id;
    if (owner == null) return;
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    final previous = preferences.getString('gasBrowserPush:$owner');
    setState(() {
      _owner = owner;
      _preferences = preferences;
      _collapsed = previous == 'later';
    });
    if (previous == 'enabled' && BrowserPushService.permission == 'granted') {
      await _enable(ask: false);
    }
  }

  Future<void> _enable({required bool ask}) async {
    final owner = _owner;
    if (owner == null || _working) return;
    setState(() {
      _working = true;
      _feedback = null;
    });
    try {
      final result = await BrowserPushService.enable(owner, ask: ask);
      if (!mounted) return;
      if (result == 'active') {
        await _preferences?.setString(_key, 'enabled');
        if (!mounted) return;
        setState(() => _active = true);
      } else {
        setState(
          () => _feedback = result == 'denied'
              ? 'Os avisos estão bloqueados nas definições do navegador.'
              : 'Os avisos não foram activados. Podes continuar a usar o +Gás.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _feedback =
              'Não foi possível activar os avisos. Tenta novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _later() async {
    setState(() {
      _collapsed = true;
      _feedback = null;
    });
    await _preferences?.setString(_key, 'later');
  }

  Future<void> _disable() async {
    setState(() {
      _working = true;
      _feedback = null;
    });
    try {
      await BrowserPushService.disable();
      await _preferences?.setString(_key, 'later');
      if (mounted) {
        setState(() {
          _active = false;
          _collapsed = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _feedback =
              'Não foi possível desligar. Podes bloquear os avisos nas definições do navegador.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_owner == null) return const SizedBox.shrink();
    if (_collapsed && !_active) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: _working ? null : () => setState(() => _collapsed = false),
          icon: const Icon(Icons.notifications_none_rounded),
          label: const Text('Avisos do navegador'),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _active
                  ? 'Avisos do navegador activos'
                  : 'Queres receber avisos do +Gás?',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (!_active)
              Text(
                widget.isDriver
                    ? 'Recebe um aviso quando houver um pedido na tua zona.'
                    : 'Recebe um aviso quando o estado do teu pedido mudar.',
              ),
            if (_feedback != null) Text(_feedback!),
            Wrap(
              spacing: 8,
              children: [
                if (!_active) ...[
                  TextButton(
                    onPressed: _working ? null : () => _enable(ask: true),
                    child: const Text('Permitir notificações'),
                  ),
                  TextButton(
                    onPressed: _working ? null : _later,
                    child: const Text('Agora não'),
                  ),
                ] else
                  TextButton(
                    onPressed: _working ? null : _disable,
                    child: const Text('Desactivar avisos'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
