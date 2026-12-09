import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/services/driver_location_service.dart';
import '../../features/auth/presentation/login_screen.dart';
import 'app_notice.dart';

class LogoutButton extends StatefulWidget {
  const LogoutButton({super.key});

  @override
  State<LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends State<LogoutButton> {
  bool _busy = false;

  Future<void> _logout() async {
    setState(() => _busy = true);
    try {
      await SupabaseAuthService.instance.signOut();
      await DriverLocationService.instance.stop();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } catch (_) {
      if (mounted) {
        AppNotice.show(
          context,
          'Não foi possível sair. Tente novamente.',
          tone: AppNoticeTone.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _busy ? null : _logout,
    icon: const Icon(Icons.logout),
    label: Text(_busy ? 'A sair…' : 'Sair'),
  );
}
