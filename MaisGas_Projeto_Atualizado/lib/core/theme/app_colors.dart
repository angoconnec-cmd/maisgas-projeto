import 'package:flutter/material.dart';

class AppColorPalette {
  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Color onSecondary;
  final Color background;
  final Color surface;
  final Color onSurface;
  final Color primaryText;
  final Color secondaryText;
  final Color outline;

  const AppColorPalette({
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    required this.background,
    required this.surface,
    required this.onSurface,
    required this.primaryText,
    required this.secondaryText,
    required this.outline,
  });

  static const light = AppColorPalette(
    primary: Color(0xFFFF6D00),
    onPrimary: Colors.white,
    secondary: Color(0xFF2979FF),
    onSecondary: Colors.white,
    background: Colors.white,
    surface: Color(0xFFF5F5F5),
    onSurface: Color(0xFF212121),
    primaryText: Color(0xFF212121),
    secondaryText: Color(0xFF757575),
    outline: Color(0xFFE0E0E0),
  );

  static const dark = AppColorPalette(
    primary: Color(0xFFFF9100),
    onPrimary: Colors.black,
    secondary: Color(0xFF448AFF),
    onSecondary: Colors.white,
    background: Color(0xFF121212),
    surface: Color(0xFF1E1E1E),
    onSurface: Colors.white,
    primaryText: Colors.white,
    secondaryText: Color(0xFFBDBDBD),
    outline: Color(0xFF333333),
  );
}

extension AppColorsExtension on BuildContext {
  AppColorPalette get appColors {
    return Theme.of(this).brightness == Brightness.dark
        ? AppColorPalette.dark
        : AppColorPalette.light;
  }
}

