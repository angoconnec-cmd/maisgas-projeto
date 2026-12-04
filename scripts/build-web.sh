#!/usr/bin/env bash
set -euo pipefail
FLUTTER_VERSION=3.35.5
FLUTTER_BUILD_SDK="${TMPDIR:-/tmp}/flutter-${FLUTTER_VERSION}"
if [ ! -x "$FLUTTER_BUILD_SDK/bin/flutter" ]; then
  archive="${TMPDIR:-/tmp}/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" -o "$archive"
  rm -rf "$FLUTTER_BUILD_SDK" "${TMPDIR:-/tmp}/flutter"
  tar -xJf "$archive" -C "${TMPDIR:-/tmp}"
  mv "${TMPDIR:-/tmp}/flutter" "$FLUTTER_BUILD_SDK"
fi
git config --global --add safe.directory "$FLUTTER_BUILD_SDK"
export PATH="$FLUTTER_BUILD_SDK/bin:$PATH"
flutter config --no-analytics
cd MaisGas_Projeto_Atualizado
flutter pub get
flutter build web --release --no-wasm-dry-run
