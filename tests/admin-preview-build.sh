#!/usr/bin/env bash
# Exercises the real build wrapper without fetching Flutter or contacting Supabase.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
sandbox="$(mktemp -d)"
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/home" TMPDIR="$sandbox/tmp"
mkdir -p "$HOME" "$TMPDIR/flutter-3.50.1/bin" "$sandbox/work/MaisGas_Projeto_Atualizado"
cat >"$TMPDIR/flutter-3.50.1/bin/flutter" <<'FLUTTER'
#!/usr/bin/env bash
if [[ "$1" == build ]]; then
  mkdir -p build/web/admin
  printf '%s\n' "$@" >build/args.txt
fi
FLUTTER
chmod +x "$TMPDIR/flutter-3.50.1/bin/flutter"
cd "$sandbox/work"
export VERCEL_ENV=preview
unset MAISGAS_STAGING_SUPABASE_URL MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY
if bash "$repo/scripts/build-web.sh" >"$sandbox/missing.log" 2>&1; then exit 1; fi
grep -q 'Configure the isolated' "$sandbox/missing.log"
export MAISGAS_STAGING_SUPABASE_PUBLISHABLE_KEY=sb_publishable_example
export MAISGAS_STAGING_SUPABASE_URL=https://lnitaxomqdeadhzxduqf.supabase.co
if bash "$repo/scripts/build-web.sh" >"$sandbox/live.log" 2>&1; then exit 1; fi
grep -q 'dedicated hosted test project' "$sandbox/live.log"
export MAISGAS_STAGING_SUPABASE_URL=https://exampletestproject.supabase.co/
bash "$repo/scripts/build-web.sh"
grep -qx -- '--dart-define=SUPABASE_URL=https://exampletestproject.supabase.co' MaisGas_Projeto_Atualizado/build/args.txt
grep -qx -- '--dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_example' MaisGas_Projeto_Atualizado/build/args.txt
node -e 'const fs=require("node:fs"), vm=require("node:vm"), c={window:{}}; vm.runInNewContext(fs.readFileSync("MaisGas_Projeto_Atualizado/build/web/admin/config.js","utf8"),c); if(c.window.MAISGAS_ADMIN_CONFIG.url!=="https://exampletestproject.supabase.co"||c.window.MAISGAS_ADMIN_CONFIG.publishableKey!=="sb_publishable_example")process.exit(1)'
printf 'PASS: preview fails closed and both clients use the same test backend\n'
