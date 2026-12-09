import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_auth_service.dart';
import '../../../shared/widgets/local_gif.dart';
import '../../onboarding/presentation/onboarding_screen.dart';
import '../../auth/presentation/welcome_features_screen.dart';
import '../../auth/presentation/registration_terms.dart';
import '../../home/presentation/customer_main_screen.dart';
import '../../auth/presentation/driver_registration_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _play = false;
  bool _leaving = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  Future<void> _prepare() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (prefs.getBool('splash_intro_seen') == true) {
      await _finish();
    } else {
      setState(() => _play = true);
    }
  }

  Future<void> _finish() async {
    if (_leaving) return;
    _leaving = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('splash_intro_seen', true);
    Widget destination = prefs.getBool('onboarding_complete') == true
        ? const WelcomeFeaturesScreen()
        : const OnboardingScreen();
    try {
      if (Supabase.instance.client.auth.currentSession != null) {
        final driver = await SupabaseAuthService.instance.isDriver();
        destination = TermsAccessGate(
          destination: driver
              ? const DriverRegistrationScreen()
              : const CustomerMainScreen(),
        );
      }
    } catch (_) {
      // Keep the normal entry screen if the session cannot be resolved.
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, animation, secondaryAnimation) => destination,
        transitionsBuilder: (_, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SizedBox.expand(
      child: _play
          ? LocalGif(
              asset: 'assets/animations/splash/splash_intro.gif',
              repeat: false,
              onEnd: _finish,
            )
          : const SizedBox.shrink(),
    ),
  );
}
