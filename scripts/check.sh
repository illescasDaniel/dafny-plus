#!/usr/bin/env bash
# Verify, test and build everything in this repository. Exits non-zero at the first failure.
#   1. `lem build` at the workspace root (packages/): every package verified in dependency order
#   2. per package: `lem lock`, `lem build`, `lem test`
#   3. per example: `lem lock`, `lem build`, native executable with scripts/dafny-native.sh,
#      then its output on examples/samples/ is compared with examples/samples/expected/
#
# Needs the toolchain of scripts/setup.sh on PATH (it sources the env file when lem is missing).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
command -v lem >/dev/null || { echo "error: lem not found; run scripts/setup.sh" >&2; exit 1; }

step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }   # known noise, see PLAN.md 2.3

step "workspace: lem build (packages/)"
(cd "$root/packages" && lem build) 2>&1 | quiet

for package in plus-core plus-sys; do
  step "$package: lem lock, lem build, lem test"
  (cd "$root/packages/$package" && lem lock && lem build && lem test) 2>&1 | quiet
done

samples="$root/examples/samples"
expect_output() { # expect_output NAME EXPECTED_EXIT_CODE COMMAND... (reads stdin)
  local name="$1" want="$2" got=0; shift 2
  "$@" > "$samples/actual-$name.out" 2> "$samples/actual-$name.err" || got=$?
  [ "$got" = "$want" ] || { echo "FAILED $name: exit code $got, expected $want" >&2; exit 1; }
  for stream in out err; do
    diff -u "$samples/expected/$name.$stream" "$samples/actual-$name.$stream" \
      || { echo "FAILED $name: std$stream differs" >&2; exit 1; }
    rm "$samples/actual-$name.$stream"
  done
  echo "ok: $name"
}

for example in wc jsonl-filter; do
  step "example $example: lem lock, lem build, native executable"
  (cd "$root/examples/$example" && lem lock && lem build) 2>&1 | quiet
  "$root/scripts/dafny-native.sh" "$root/examples/$example" 2>&1 | quiet
done

step "examples: run on samples"
cd "$samples"
wc="$root/examples/wc/bin/wc"; filter="$root/examples/jsonl-filter/bin/jsonl-filter"
expect_output wc-stdin 0 "$wc" < prose.txt
expect_output wc-files 1 "$wc" prose.txt events.jsonl missing.txt < /dev/null
expect_output filter-level-error 2 "$filter" level error < events.jsonl
expect_output filter-status-500 2 "$filter" status 500 < events.jsonl
expect_output filter-usage 64 "$filter" < /dev/null

echo; echo "All checks passed."
