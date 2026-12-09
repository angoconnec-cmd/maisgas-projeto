import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_install_channel.dart';
import 'platform_stub.dart' if (dart.library.js_interop) 'platform_web.dart';

class AndroidInstallOffer extends StatefulWidget {
  const AndroidInstallOffer({
    super.key,
    this.channel = const SupabaseAndroidInstallChannel(),
    this.androidWeb,
    this.alwaysShow = false,
  });

  final AndroidInstallChannel channel;
  final bool? androidWeb;
  final bool alwaysShow;

  static bool get availableOnDevice => isAndroidWebInstaller;

  @override
  State<AndroidInstallOffer> createState() => _AndroidInstallOfferState();
}

class _AndroidInstallOfferState extends State<AndroidInstallOffer> {
  static const _dismissedKey = 'android-install-offer-dismissed-version';
  AndroidInstallRelease? _release;
  String? _user;
  bool _loading = true;
  bool _busy = false;
  bool _dismissed = false;
  String? _message;

  bool get _eligible => widget.androidWeb ?? isAndroidWebInstaller;
  AndroidInstallChannel get _channel => widget.channel;

  @override
  void initState() {
    super.initState();
    if (_eligible) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _release = null;
      _message = null;
      _dismissed = false;
    });
    try {
      final user = _channel.currentUser;
      if (user == null) return;
      final release = await _channel.readRelease();
      if (!mounted || _channel.currentUser != user) return;
      var dismissed = false;
      if (!widget.alwaysShow) {
        try {
          final prefs = await SharedPreferences.getInstance();
          dismissed = prefs.getInt(_dismissedKey) == release.code;
        } catch (_) {
          // A browser that blocks local storage can still show the offer.
        }
      }
      if (!mounted || _channel.currentUser != user) return;
      setState(() {
        _user = user;
        _release = release;
        _dismissed = dismissed;
      });
    } catch (_) {
      // No release, network error or unsigned session must not interrupt the app.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _dismiss() async {
    final release = _release;
    setState(() => _dismissed = true);
    if (release != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_dismissedKey, release.code);
      } catch (_) {
        // Keep the current screen dismissed even when preferences cannot be saved.
      }
    }
  }

  Future<void> _download() async {
    final shown = _release;
    if (_busy ||
        shown == null ||
        _user == null ||
        _channel.currentUser != _user)
      return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Instalar o +Gás'),
          content: Text(
            'Descarregar o APK oficial ${shown.name}? '
            'Depois abre o ficheiro e confirma a instalação no Android. '
            'Também podes continuar a usar o site.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Agora não'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Descarregar APK'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted || _channel.currentUser != _user) return;
      final latest = await _channel.readRelease();
      if (!mounted || _channel.currentUser != _user) return;
      if (!latest.matches(shown)) {
        setState(() {
          _release = latest;
          _message = 'Saiu outra versão. Confirme para a descarregar.';
        });
        return;
      }
      final uri = await _channel.signedDownload(latest);
      if (!mounted || _channel.currentUser != _user) return;
      if (!await _channel.openDownload(uri)) throw StateError('download');
      if (mounted)
        setState(
          () => _message =
              'Quando o ficheiro acabar de descarregar, abre-o para instalar.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () => _message =
              'Não foi possível descarregar a aplicação. Tenta novamente.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_eligible || _dismissed) return const SizedBox.shrink();
    final release = _release;
    if (release == null) {
      if (!widget.alwaysShow) return const SizedBox.shrink();
      return _loading
          ? const Center(child: CircularProgressIndicator())
          : ListTile(
              title: const Text('Aplicação indisponível para descarregar'),
              trailing: TextButton(
                onPressed: _load,
                child: const Text('Tentar novamente'),
              ),
            );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.install_mobile_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Instalar +Gás no Android',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (!widget.alwaysShow)
                  IconButton(
                    onPressed: _busy ? null : _dismiss,
                    tooltip: 'Dispensar sugestão',
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            Text('Versão oficial ${release.name} · Android 7 ou superior'),
            const SizedBox(height: 6),
            FilledButton.tonal(
              onPressed: _busy ? null : _download,
              child: Text(_busy ? 'A preparar…' : 'Instalar +Gás'),
            ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!),
            ],
          ],
        ),
      ),
    );
  }
}
