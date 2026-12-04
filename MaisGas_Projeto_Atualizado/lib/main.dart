import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/theme/app_theme.dart';
import 'features/splash/presentation/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  } catch (error) {
    debugPrint('Supabase indisponível durante o arranque: $error');
  }

  runApp(const MaisGasApp());
}

/// Aplicação principal do +Gás (Namibe, Angola).
class MaisGasApp extends StatelessWidget {
  const MaisGasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '+Gás',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.light,
      home: const SplashScreen(),
    );
  }
}

