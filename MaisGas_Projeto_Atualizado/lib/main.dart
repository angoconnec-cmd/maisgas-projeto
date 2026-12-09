import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/password_recovery_screen.dart';
import 'features/splash/presentation/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  } catch (_) {
    debugPrint('Não foi possível iniciar a autenticação.');
  }

  runApp(const MaisGasApp());
}

/// Aplicação principal do +Gás (Namibe, Angola).
class MaisGasApp extends StatefulWidget {
  const MaisGasApp({super.key});

  @override
  State<MaisGasApp> createState() => _MaisGasAppState();
}

class _MaisGasAppState extends State<MaisGasApp> {
  GoTrueClient? _auth;
  StreamSubscription<AuthState>? _authSubscription;
  String? _recoveryUserId;
  bool _openLogin = false;
  bool _returning = false;
  int _navigationGeneration = 0;

  @override
  void initState() {
    super.initState();
    try {
      _auth = Supabase.instance.client.auth;
    } catch (_) {
      // Normal UI still opens if the auth provider is unavailable.
    }
    _authSubscription = _auth?.onAuthStateChange.listen((change) {
      if (!mounted) return;
      final session = change.session;
      if (change.event == AuthChangeEvent.passwordRecovery &&
          session != null &&
          _auth?.currentSession?.accessToken == session.accessToken) {
        setState(() {
          _recoveryUserId = session.user.id;
          _navigationGeneration++;
        });
      } else if (_recoveryUserId != null &&
          !_returning &&
          !_validRecoverySession(_recoveryUserId!)) {
        _goToLogin();
      }
    }, onError: (_, __) {});
  }

  bool _validRecoverySession(String userId) =>
      _recoveryUserId == userId && _auth?.currentSession?.user.id == userId;

  Future<void> _finishRecovery() async {
    if (_returning) return;
    _returning = true;
    try {
      final id = _recoveryUserId;
      if (id != null && _validRecoverySession(id)) {
        await _auth!.signOut(scope: SignOutScope.local);
      }
    } catch (_) {
      // The password is already updated; continue to the sign-in screen.
    } finally {
      _returning = false;
      _goToLogin();
    }
  }

  void _goToLogin() {
    if (!mounted) return;
    setState(() {
      _recoveryUserId = null;
      _openLogin = true;
      _navigationGeneration++;
    });
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = _recoveryUserId;
    final requestInBrowser =
        kIsWeb && Uri.base.queryParameters['recuperar'] == '1';
    final home = id != null
        ? PasswordResetScreen(
            recoveryUserId: id,
            isRecoverySession: _validRecoverySession,
            updatePassword: (password) async {
              if (!_validRecoverySession(id)) {
                throw const AuthException('Recovery session unavailable');
              }
              await _auth!.updateUser(UserAttributes(password: password));
            },
            onFinished: _finishRecovery,
          )
        : _openLogin
        ? const LoginScreen()
        : requestInBrowser
        ? PasswordRecoveryRequestScreen(onBackToLogin: _goToLogin)
        : const SplashScreen();
    return MaterialApp(
      key: ValueKey(_navigationGeneration),
      title: '+Gás',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.light,
      home: home,
    );
  }
}
