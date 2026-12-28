#!/usr/bin/env bash
# Writes X.derived.dfy for every X.dfy with annotated datatypes: their schemas and tables. See tools/README.md.
#   scripts/derive.sh [--check] FILE|FOLDER...     --check: write nothing, fail when a file is not up to date
# It builds tools/derive first, when that changed.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
check=(); [ "${1:-}" != --check ] || { check=(--check); shift; }
[ $# -gt 0 ] || { sed -n '3p' "$0" >&2; exit 2; }

tool="$root/tools/derive"
key="$(cat "$root/scripts/dafny-native.sh" "$tool"/{lemmata.toml,src/*.dfy} "$root"/packages/plus-{core,sys}/src/*.dfy "$root"/packages/plus-sys/src/*{Externs,Interop}.cs | sha256sum | cut -d' ' -f1)"
if [ "$(cat "$tool/bin/key" 2>/dev/null)" != "$key" ]; then
  log="$(mktemp)"; trap 'rm -f "$log"' EXIT
  { (cd "$tool" && lem lock) && "$root/scripts/dafny-native.sh" "$tool" -- --no-verify; } > "$log" 2>&1 || { cat "$log" >&2; exit 1; }
  echo "$key" > "$tool/bin/key"
fi
mapfile -d '' -t files < <(find "$@" -name '*.dfy' -not -name '*.derived.dfy' -not -path '*/deps/*' -not -path '*/.dafny-native/*' -print0 | sort -z)
"$tool/bin/derive" "${check[@]}" "${files[@]}"
