import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../legal/presentation/legal_document_screen.dart';
import 'login_screen.dart';

class TermsRelease {
  const TermsRelease({
    required this.version,
    required this.terms,
    required this.privacy,
  });
  final String version;
  final String terms;
  final String privacy;

  static Future<TermsRelease?> currentForDisplay() async {
    try {
      return await current();
    } catch (_) {
      // Fallback labelled draft is only for reading, never accepting.
      return null;
    }
  }

  static Future<TermsRelease?> current() async {
    final row = await Supabase.instance.client
        .from('legal_releases')
        .select('version,terms,privacy')
        .eq('active', true)
        .maybeSingle();
    if (row == null) return null;
    return TermsRelease(
      version: row['version'] as String,
      terms: row['terms'] as String,
      privacy: row['privacy'] as String,
    );
  }
}

class AuthLegalLinks extends StatelessWidget {
  const AuthLegalLinks({super.key, this.release});
  final TermsRelease? release;

  Future<void> _open(BuildContext context, LegalDocument document) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ReleaseLegalDocumentScreen(document: document, release: release),
        ),
      );

  @override
  Widget build(BuildContext context) => Center(
    child: Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton(
          onPressed: () => _open(context, LegalDocument.terms),
          child: const Text('Termos de Utilização'),
        ),
        TextButton(
          onPressed: () => _open(context, LegalDocument.privacy),
          child: const Text('Política de Privacidade'),
        ),
      ],
    ),
  );
}

class ReleaseLegalDocumentScreen extends StatefulWidget {
  const ReleaseLegalDocumentScreen({
    super.key,
    required this.document,
    this.release,
  });
  final LegalDocument document;
  final TermsRelease? release;

  @override
  State<ReleaseLegalDocumentScreen> createState() =>
      _ReleaseLegalDocumentScreenState();
}

class _ReleaseLegalDocumentScreenState
    extends State<ReleaseLegalDocumentScreen> {
  late final Future<TermsRelease?> _release = widget.release == null
      ? TermsRelease.currentForDisplay()
      : Future.value(widget.release);

  @override
  Widget build(BuildContext context) => FutureBuilder<TermsRelease?>(
    future: _release,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      final release = snapshot.data;
      return LegalDocumentScreen(
        document: widget.document,
        publishedVersion: release?.version,
        publishedContent: widget.document == LegalDocument.terms
            ? release?.terms
            : release?.privacy,
      );
    },
  );
}

/// All authenticated entry points use this before opening the app. Existing
/// accounts predate published terms; a new OAuth identity remains provisional
/// until this authenticated acceptance is recorded by the server.
class TermsAccessGate extends StatefulWidget {
  const TermsAccessGate({
    super.key,
    required this.destination,
    this.check,
    this.save,
  });
  final Widget destination;
  final Future<TermsRelease?> Function()? check;
  final Future<void> Function(String version)? save;

  @override
  State<TermsAccessGate> createState() => _TermsAccessGateState();
}

class _TermsAccessGateState extends State<TermsAccessGate> {
  late Future<TermsRelease?> _required = _check();
  bool _accept = false;
  bool _busy = false;
  String? _error;

  Future<TermsRelease?> _check() async {
    if (widget.check != null) return widget.check!();
    final client = Supabase.instance.client;
    final release = await TermsRelease.current();
    if (release == null ||
        await client.rpc(
              'maisgas_terms_satisfied',
              params: {'p_version': release.version},
            ) ==
            true)
      return null;
    return release;
  }

  Future<void> _save(TermsRelease release) async {
    if (!_accept || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final save = widget.save;
      if (save != null) {
        await save(release.version);
      } else {
        await Supabase.instance.client.rpc(
          'maisgas_accept_terms',
          params: {'p_version': release.version},
        );
      }
      if (mounted)
        setState(() {
          _required = _check();
          _accept = false;
        });
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Não foi possível guardar. Tenta novamente ou recarrega os termos.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = 'Não foi possível terminar a sessão. Tenta novamente.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TermsRelease?>(
    future: _required,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final release = snapshot.data;
      if (!snapshot.hasError && release == null) return widget.destination;
      return Scaffold(
        appBar: AppBar(title: const Text('Antes de continuar')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (release != null) ...[
                    AuthLegalLinks(release: release),
                    CheckboxListTile(
                      value: _accept,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _accept = value == true),
                      title: const Text('Li e aceito os Termos de Utilização'),
                    ),
                    FilledButton(
                      onPressed: _accept && !_busy
                          ? () => _save(release)
                          : null,
                      child: const Text('Aceitar e continuar'),
                    ),
                  ],
                  if (snapshot.hasError)
                    const Text('Não foi possível verificar os termos.'),
                  if (_error != null) Text(_error!),
                  if (snapshot.hasError || _error != null)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _error = null;
                              _accept = false;
                              _required = _check();
                            }),
                      child: const Text('Tentar novamente'),
                    ),
                  TextButton(
                    onPressed: _busy ? null : _signOut,
                    child: const Text('Sair sem aceitar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
