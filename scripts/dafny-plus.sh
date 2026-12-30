#!/usr/bin/env bash
# dafny-plus of this checkout: derive, verify, test and build for a project. Without arguments it says how. See tools/README.md.
#   scripts/dafny-plus.sh COMMAND ...     as `dotnet dafny-plus COMMAND ...` where it is installed
# It builds tools/dafny-plus first, when that changed: 20 seconds.
set -euo pipefail
root="$(cd "$(dirname "$(realpath "$0")")/.." && pwd)"
tool="$root/tools/dafny-plus"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v "${LEM_DAFNY:-dafny}" >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
key="$(cat "$root/scripts/pack-tool.sh" "$tool"/{lemmata.toml,src/*.dfy,src/*.cs,runtime/*.cs} "$root"/packages/plus-{core,sys}/src/*.dfy \
  "$root"/packages/plus-sys/src/*{Externs,Interop}.cs | sha256sum | cut -d' ' -f1)"
if [ "$(cat "$tool/bin/key" 2>/dev/null)" != "$key" ]; then
  mkdir -p "$tool/bin"; exec 9> "$tool/bin/lock"; flock 9   # one at a time
  if [ "$(cat "$tool/bin/key" 2>/dev/null)" != "$key" ]; then
    echo "building dafny-plus, once" >&2
    "$root/scripts/pack-tool.sh" --program "$tool/bin" 9>&- >&2
    echo "$key" > "$tool/bin/key"
  fi
  exec 9>&-
fi
exec dotnet "$tool/bin/dafny-plus.dll" "$@"
