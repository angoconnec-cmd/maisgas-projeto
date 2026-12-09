import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import 'app_notice.dart';

class AppUpdateButton extends StatefulWidget {
  const AppUpdateButton({super.key});

  @override
  State<AppUpdateButton> createState() => _AppUpdateButtonState();
}

class _AppUpdateButtonState extends State<AppUpdateButton> {
  static const _bucket = String.fromEnvironment(
    'MAIS_GAS_APP_UPDATE_BUCKET',
    defaultValue: 'maisgas-android-releases',
  );
  static const _channel = MethodChannel('ao.maisgas/updates');
  bool _busy = false;

  Future<void> _check() async {
    if (_busy) return;
    setState(() => _busy = true);
    var tone = AppNoticeTone.error;
    var message = 'Não foi possível verificar a atualização. Tente novamente.';
    try {
      final current = await _channel.invokeMethod<int>('versionCode');
      if (current == null) throw StateError('Versão instalada indisponível.');
      final storage = Supabase.instance.client.storage.from(_bucket);
      final raw = await storage.download('android.json');
      final manifest = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      final version = manifest['versionCode'] as int;
      final path = manifest['apk'] as String;
      final sha256 = manifest['sha256'] as String;
      if (!RegExp(
            r'^mais-gas-(?:android|teste)-v[0-9]+\.apk$',
          ).hasMatch(path) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256)) {
        throw const FormatException('Metadados da atualização inválidos.');
      }
      if (version <= current) {
        message = 'Já tem a versão mais recente.';
        tone = AppNoticeTone.success;
      } else if (mounted) {
        final accepted = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Nova versão do +Gás'),
            content: Text(
              'Descarregar a versão ${manifest['versionName'] ?? version} e abrir o instalador do Android?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Agora não'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Atualizar'),
              ),
            ],
          ),
        );
        if (accepted != true) return;
        final url = await storage.createSignedUrl(path, 1800);
        final outcome = await _channel.invokeMethod<String>('install', {
          'url': url,
          'origin': SupabaseConfig.url,
          'sha256': sha256,
          'versionCode': version,
        });
        tone = outcome == 'permission'
            ? AppNoticeTone.warning
            : AppNoticeTone.info;
        message = outcome == 'permission'
            ? 'Permita instalações a partir do +Gás e toque novamente em Atualizar.'
            : 'Confirme a instalação no Android para concluir a atualização.';
      }
    } on PlatformException catch (error) {
      message = error.message ?? message;
    } on StorageException catch (error) {
      if (error.statusCode == '404' || error.error == 'not_found') {
        message = 'Ainda não há uma atualização publicada.';
        tone = AppNoticeTone.info;
      }
    } catch (_) {
      // The action can be retried after a connection or manifest error.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) AppNotice.show(context, message, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _bucket.isEmpty) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      onPressed: _busy ? null : _check,
      icon: _busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.system_update_outlined),
      label: const Text('Atualizar'),
    );
  }
}
