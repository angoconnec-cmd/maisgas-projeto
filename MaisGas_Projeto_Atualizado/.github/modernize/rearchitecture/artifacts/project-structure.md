# Project Structure

## Project type
- Cross-platform client application (Flutter)
- Platforms present: Android, iOS, web, Windows, macOS, Linux
- Main source size: 9 Dart source files
- Tests: 1 widget test file

## Top-level structure
- `lib/main.dart`: application entry point and root `MaterialApp`
- `lib/core/theme/`: centralized theme, colors, spacing/radii/shadows, and typography
- `lib/features/splash/presentation/`: splash feature implementation
- `lib/shared/widgets/`: reusable badge, button, and card widgets
- `assets/videos/`: splash MP4 asset
- `test/`: Flutter widget test
- `android/`, `ios/`, `web/`, `windows/`, `macos/`, `linux/`: platform runners

## Layers
- Application shell: `lib/main.dart`
- Feature presentation: `lib/features/splash/presentation/splash_screen.dart`
- Shared presentation components: `lib/shared/widgets/`
- Design-system/core theme: `lib/core/theme/`
- Platform integration: generated and native runner directories

## Entry points
- Dart entry point: `lib/main.dart:6`
- Application root: `MaisGasApp` at `lib/main.dart:12`
- Initial visible unit: `SplashScreen` at `lib/features/splash/presentation/splash_screen.dart:15`
- Android launcher activity: `android/app/src/main/kotlin/ao/maisgas/mais_gas/MainActivity.kt`
- iOS scene: `ios/Runner/Runner.swift` / `Info.plist` and Xcode project
- Web bootstrap: `web/index.html`

## Functional areas
- Application startup and theme selection
- Splash-screen video playback
- Loading, retry, fallback, and brand reveal presentation
- Shared design-system widgets

## Key configuration
- `pubspec.yaml`: SDK constraints, dependencies, asset registration
- `analysis_options.yaml`: Dart analyzer and Flutter lint configuration
- `android/app/src/main/AndroidManifest.xml`: Android application/activity launcher metadata
- `web/index.html` and `web/manifest.json`: web bootstrap and PWA metadata
