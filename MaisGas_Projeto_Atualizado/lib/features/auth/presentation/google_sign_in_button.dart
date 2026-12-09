import 'package:flutter/material.dart';

import '../../../core/services/google_auth_service.dart';

class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({
    super.key,
    required this.registration,
    required this.driverForm,
    this.formBusy = false,
    this.checkAvailability,
    this.start,
  });

  final bool registration;
  final bool driverForm;
  final bool formBusy;
  final Future<GoogleAuthAvailability> Function()? checkAvailability;
  final Future<bool> Function(bool registration, bool driverForm)? start;

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  late final _availability =
      (widget.checkAvailability ?? GoogleAuthService.instance.availability)();
  bool _busy = false;

  Future<void> _start() async {
    if (_busy || widget.formBusy) return;
    setState(() => _busy = true);
    var started = false;
    try {
      started =
          await (widget.start ??
              (registration, driverForm) => GoogleAuthService.instance.begin(
                registration: registration,
                driverForm: driverForm,
              ))(widget.registration, widget.driverForm);
    } catch (_) {
      // The email option remains usable when Google sign-in cannot start.
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (!started) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Não foi possível abrir o Google. Tente novamente ou use o e-mail.',
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<GoogleAuthAvailability>(
    future: _availability,
    builder: (context, snapshot) {
      final provider = snapshot.data;
      if (provider?.enabled != true ||
          (widget.registration && provider?.signupEnabled != true)) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _busy || widget.formBusy ? null : _start,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF1F1F1F),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF747775)),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            icon: Image.asset(
              'assets/images/google-g.png',
              width: 20,
              height: 20,
              excludeFromSemantics: true,
            ),
            label: Text(_busy ? 'A abrir Google…' : 'Continuar com Google'),
          ),
        ),
      );
    },
  );
}
