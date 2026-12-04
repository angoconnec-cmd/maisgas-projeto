# Tech Stack

## Runtime and language
- Dart SDK constraint: `^3.14.0`
- Current installed Dart SDK: `3.14.0`
- Current Flutter SDK: `3.50.1`, channel `stable`
- DevTools: `2.61.0`
- Primary UI framework: Flutter with Material 3

## Direct dependencies
- `material_ui: ^1.1.0` (resolved `1.11.1`)
- `cupertino_icons: ^1.0.8` (resolved `1.0.9`)
- `google_fonts: ^9.0.0` (resolved `9.0.0`)
- `video_player: ^2.14.1` (resolved `2.3.1` for transitive platform packages; inspect pubspec.lock for complete package set)
- `video_player_win: ^3.3.2`
- `flutter_lints: ^6.0.0` (resolved `6.0.0`)

## Framework configuration
- Material 3 enabled in `AppTheme._build`
- Theme extensions use `AppColorPalette`
- Initial theme mode is forced to light
- Google Fonts select Plus Jakarta Sans, Manrope, and Space Grotesk

## Asset and platform plugins
- MP4 asset: `assets/videos/splash_intro.mp4`
- Android plugin embedding v2
- Web, Windows, macOS, iOS, and Linux runner directories are present
- `video_player_win` is explicitly declared for Windows support

## Tooling
- Analyzer configuration includes `package:flutter_lints/flutter.yaml`
- Native directories are excluded from Dart analyzer scope
- Widget tests use `flutter_test`

## Source facts and constraints
- The project is not a monorepo and contains a single Flutter package
- The repository has no server/API package in the inspected source
- No database/ORM configuration was found
- No deprecated framework API migration is established by the request
