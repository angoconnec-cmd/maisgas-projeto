#!/usr/bin/env bash
set -euo pipefail

# A preview must never fall back to the live Supabase used by production.
preview_args=()
if [[ "${VERCEL_ENV:-}" == "preview" || "${MAISGAS_ISOLATED_PREVIEW:-}" == "1" ]]; then
  : "${MAISGAS_STAGING_SUPABASE_URL:?Configure the isolated +Gas preview URL}"
  : "${MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY:?Configure the isolated +Gas preview publishable key}"
  node --input-type=commonjs <<'NODE'
const url = new URL(process.env.MAISGAS_STAGING_SUPABASE_URL);
const key = process.env.MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY;
const live = 'lnitaxomqdeadhzxduqf';
if (
  url.protocol !== 'https:' || !/^[a-z0-9]+\.supabase\.co$/.test(url.hostname) ||
  url.hostname === `${live}.supabase.co` || url.port || url.username || url.password ||
  url.pathname !== '/' || url.search || url.hash ||
  !/^sb_publishable_[\w-]+$/.test(key)
) {
  throw new Error('Use a dedicated hosted test project and its publishable key.');
}
NODE
  preview_args+=(
    "--dart-define=SUPABASE_URL=${MAISGAS_STAGING_SUPABASE_URL%/}"
    "--dart-define=SUPABASE_PUBLISHABLE_KEY=${MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY}"
  )
fi

FLUTTER_VERSION=3.50.1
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
flutter build web --release --no-wasm-dry-run "${preview_args[@]}"
install -D web/.well-known/assetlinks.json build/web/.well-known/assetlinks.json

if (( ${#preview_args[@]} )); then
  node --input-type=commonjs <<'NODE'
const { writeFileSync } = require('node:fs');
const config = {
  url: new URL(process.env.MAISGAS_STAGING_SUPABASE_URL).origin,
  publishableKey: process.env.MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY,
};
writeFileSync('build/web/admin/config.js', `window.MAISGAS_ADMIN_CONFIG = ${JSON.stringify(config)};\n`);
NODE
fi
