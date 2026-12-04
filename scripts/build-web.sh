#!/usr/bin/env bash
set -euo pipefail
FLUTTER_REVISION=3.35.5
FLUTTER_BUILD_SDK="${TMPDIR:-/tmp}/maisgas-flutter"
if [ ! -d "$FLUTTER_BUILD_SDK/.git" ]; then
  git init "$FLUTTER_BUILD_SDK"
  git -C "$FLUTTER_BUILD_SDK" remote add origin https://github.com/flutter/flutter.git
fi
git -C "$FLUTTER_BUILD_SDK" fetch --depth 1 origin "refs/tags/$FLUTTER_REVISION"
git -C "$FLUTTER_BUILD_SDK" checkout --detach FETCH_HEAD
# A shallow checkout does not include Flutter's release metadata.  Supplying
# it keeps pub's SDK constraint checks working in Vercel's clean builder.
printf '{"frameworkVersion":"3.35.5","channel":"stable"}\n' > "$FLUTTER_BUILD_SDK/VERSION"
mkdir -p "$FLUTTER_BUILD_SDK/bin/internal"
printf '3.35.5\n' > "$FLUTTER_BUILD_SDK/bin/internal/flutter.version"
export PATH="$FLUTTER_BUILD_SDK/bin:$PATH"
flutter config --no-analytics
cd MaisGas_Projeto_Atualizado
flutter pub get
flutter build web --release --no-wasm-dry-run
