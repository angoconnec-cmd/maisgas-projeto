import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

import 'app_colors.dart';
import 'app_tokens.dart';
import 'app_typography.dart';

/// Configuração de ThemeData Light e Dark para o aplicativo +Gás.
abstract final class AppTheme {
  static ThemeData light() => _build(AppColorPalette.light, Brightness.light);

  static ThemeData dark() => _build(AppColorPalette.dark, Brightness.dark);

  static ThemeData _build(AppColorPalette palette, Brightness brightness) {
    final textTheme = AppTypography.buildTextTheme(
      palette.primaryText,
      palette.secondaryText,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: palette.background,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: palette.primary,
        onPrimary: palette.onPrimary,
        secondary: palette.secondary,
        onSecondary: palette.onSecondary,
        surface: palette.surface,
        onSurface: palette.onSurface,
        error: Colors.red,
        onError: Colors.white,
        outline: palette.outline,
      ),
      textTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      dividerTheme: DividerThemeData(
        color: palette.outline,
        thickness: 1,
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.lgAll,
          side: BorderSide(color: palette.outline),
        ),
      ),
    );
  }
}

