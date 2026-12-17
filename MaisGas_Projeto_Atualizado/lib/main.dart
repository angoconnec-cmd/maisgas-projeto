import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/services/browser_push_service.dart';
import 'core/services/google_auth_service.dart';
import 'core/services/supabase_auth_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/account_access_gate.dart';
import 'features/auth/presentation/driver_registration_screen.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/password_recovery_screen.dart';
import 'features/home/presentation/customer_main_screen.dart';
import 'features/splash/presentation/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
    BrowserPushService.watchSession();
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
  bool _finishingGoogle = false;
  bool? _googleDriverHome;
  late final bool _googleWebCallback =
      kIsWeb && Uri.base.path == '/auth/google';
  int _navigationGeneration = 0;

  @override
  void initState() {
    super.initState();
    try {
      _auth = Supabase.instance.client.auth;
    } catch (_) {
      // Normal UI still opens if the auth provider is unavailable.
    }
    _openLogin = _googleWebCallback && _auth?.currentSession == null;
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
      } else if (session != null &&
          change.event == AuthChangeEvent.signedIn &&
          (!kIsWeb || _googleWebCallback)) {
        unawaited(_finishGoogleSignIn(session));
      }
    }, onError: (_, __) {});
  }

  Future<void> _finishGoogleSignIn(Session session) async {
    if (_recoveryUserId != null ||
        _finishingGoogle ||
        _auth?.currentSession?.accessToken != session.accessToken)
      return;
    _finishingGoogle = true;
    try {
      final intent = await GoogleAuthService.instance.consume(session);
      if (intent == null ||
          !mounted ||
          _recoveryUserId != null ||
          _auth?.currentUser?.id != session.user.id)
        return;

      final driver = await SupabaseAuthService.instance.isDriver();
      if (!mounted ||
          _recoveryUserId != null ||
          _auth?.currentUser?.id != session.user.id)
        return;
      if (intent.driverForm && !driver) {
        // This flag only resumes the application form; it does not grant a role.
        // The server maintains driver approval independently of user metadata.
        try {
          await _auth!.updateUser(
            UserAttributes(data: const {'requested_driver': true}),
          );
        } catch (_) {
          // Still let the customer start the application form in this session.
        }
      }
      if (!mounted ||
          _recoveryUserId != null ||
          _auth?.currentUser?.id != session.user.id)
        return;
      setState(() {
        _googleDriverHome = driver || intent.driverForm;
        _navigationGeneration++;
      });
    } catch (_) {
      if (mounted && _recoveryUserId == null) _goToLogin();
    } finally {
      _finishingGoogle = false;
    }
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
      _googleDriverHome = null;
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
        : _googleDriverHome != null
        ? (_googleDriverHome!
              ? const DriverRegistrationScreen()
              : const CustomerMainScreen())
        : _openLogin
        ? const LoginScreen()
        : requestInBrowser
        ? PasswordRecoveryRequestScreen(onBackToLogin: _goToLogin)
        : const SplashScreen();
    final auth = _auth;
    return MaterialApp(
      key: ValueKey(_navigationGeneration),
      title: '+Gás',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.light,
      home: home,
      builder: auth == null
          ? null
          : (context, child) => AccountAccessGate(
              currentUserId: () => auth.currentSession?.user.id,
              userChanges: auth.onAuthStateChange.map(
                (event) => event.session?.user.id,
              ),
              loadAccess: SupabaseAuthService.instance.accountAccess,
              sendAppeal: SupabaseAuthService.instance.submitSuspensionAppeal,
              signOut: () async {
                await auth.signOut(scope: SignOutScope.local);
                _goToLogin();
              },
              child: child!,
            ),
    );
  }
}
