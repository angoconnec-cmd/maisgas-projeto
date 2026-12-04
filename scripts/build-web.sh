#!/usr/bin/env bash
set -euo pipefail
FLUTTER_REVISION=ae9b586f34a8443573f82ef57c3bf914a908cbf7
FLUTTER_BUILD_SDK="${TMPDIR:-/tmp}/maisgas-flutter"
if [ ! -d "$FLUTTER_BUILD_SDK/.git" ]; then
  git init "$FLUTTER_BUILD_SDK"
  git -C "$FLUTTER_BUILD_SDK" remote add origin https://github.com/flutter/flutter.git
fi
git -C "$FLUTTER_BUILD_SDK" fetch --depth 1 origin "$FLUTTER_REVISION"
git -C "$FLUTTER_BUILD_SDK" checkout --detach FETCH_HEAD
export PATH="$FLUTTER_BUILD_SDK/bin:$PATH"
flutter config --no-analytics
cd MaisGas_Projeto_Atualizado
flutter pub get
flutter build web --release --no-wasm-dry-run
