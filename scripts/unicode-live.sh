#!/usr/bin/env bash
# Plus.Unicode next to golang.org/x/text and Go's own packages unicode and strings: every character and 200,000 texts made at random, each result. Then all of the
# official NormalizationTest.txt, and how long it takes. The tests of plus-unicode have a small part of it, which needs neither Go nor the network.
#   scripts/unicode-live.sh [WORK]    WORK: a folder to keep, for looking at what went wrong
# Needs Go 1.27, as another version has another Unicode, and the network for NormalizationTest.txt and x/text.
# For a new version of Unicode: VERSION in scripts/make-unicode.py, run that, then this, and put what `go run . sums` prints into tests/UnicodeSums.dfy.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v "${LEM_DAFNY:-dafny}" >/dev/null || source "$env_file"
work="${1:-}"; [ -n "$work" ] || { work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT; }
mkdir -p "$work"; work="$(cd "$work" && pwd)"
"$root/scripts/make-unicode.py" --check   # gets the files of the version as well
(cd "$root/tools/unicode-live/go" && go run . lines > "$work/go" && go run . sums > "$work/sums")
while read -r line; do
  grep -qF "$line" "$root/packages/plus-unicode/tests/UnicodeSums.dfy" || { echo "error: tests/UnicodeSums.dfy needs: $line" >&2; exit 1; }
done < "$work/sums"
"$root/scripts/dafny-plus.sh" build "$root/tools/unicode-live" -o "$work/bin" -- --no-verify > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
"$work/bin/unicode-live" go "$work/go"
"$work/bin/unicode-live" standard "$HOME/.cache/dafny-plus/ucd-17.0.0/NormalizationTest.txt"
"$work/bin/unicode-live" time
