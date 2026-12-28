#!/usr/bin/env bash
# Writes X.derived.dfy for every X.dfy with annotated datatypes: their schemas and tables. See tools/README.md.
#   scripts/derive.sh [--check] FILE|FOLDER...     --check: write nothing, fail when a file is not up to date
# It builds tools/derive first, when that changed: 20 seconds.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tool="$root/tools/derive"
key="$(cat "$root/scripts/dafny-native.sh" "$tool"/{lemmata.toml,src/*.dfy} "$root"/packages/plus-{core,sys}/src/*.dfy \
  "$root"/packages/plus-sys/src/*{Externs,Interop}.cs | sha256sum | cut -d' ' -f1)"
if [ "$(cat "$tool/bin/key" 2>/dev/null)" != "$key" ]; then
  mkdir -p "$tool/bin"; exec 9> "$tool/bin/lock"; flock 9   # one at a time
fi
if [ "$(cat "$tool/bin/key" 2>/dev/null)" != "$key" ]; then
  echo "building derive, once" >&2
  env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
  # shellcheck disable=SC1090
  command -v lem >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
  log="$(mktemp)"; trap 'rm -f "$log"' EXIT
  { (cd "$tool" && lem lock) && "$root/scripts/dafny-native.sh" "$tool" -- --no-verify; } > "$log" 2>&1 || { cat "$log" >&2; exit 1; }
  echo "$key" > "$tool/bin/key"
fi
"$tool/bin/derive" "$@"
