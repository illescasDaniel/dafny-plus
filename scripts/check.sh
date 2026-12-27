#!/usr/bin/env bash
# Verify, test and build everything in this repository. Exits non-zero when something fails.
#   scripts/check.sh [--full] [PART...]     PART: proofs, tests, programs, sessions (default: all)
#
#   proofs    `lem build` at the workspace root (packages/), then the tests of every package and every
#             example verified against the resulting .doo files
#   tests     the {:test} methods of every package, run with `lem test`
#   programs  the examples that need no network, as native executables (scripts/dafny-native.sh), and their
#             output on examples/samples/ compared with examples/samples/expected/
#   sessions  the other examples as native executables, talking to each other: see scripts/sessions.sh
#
# What was proved once is not proved again: lem remembers packages, this script tests and examples (by a hash
# of everything that goes into the proof, in ~/.cache/dafny-plus). Tests and programs are compiled
# without proving their sources a second time.
# --full forgets all that: `lem build` and a verifying `lem test` in every package and example, as a user
# would run them. Slow, meant for the nightly run and before a release.
#
# Needs openssl, and the toolchain of scripts/setup.sh (it sources the env file when lem is missing).
# The database parts use a PostgreSQL server when PLUS_TEST_POSTGRES has its address (postgres://...), and need psql then.
set -euo pipefail

full=""; parts=()
for argument in "$@"; do
  case "$argument" in
    --full) full=yes ;;
    proofs|tests|programs|sessions) parts+=("$argument") ;;
    *) echo "usage: scripts/check.sh [--full] [proofs|tests|programs|sessions ...]" >&2; exit 2 ;;
  esac
done
[ ${#parts[@]} -gt 0 ] || parts=(proofs tests programs sessions)
wants() { [[ " ${parts[*]} " == *" $1 "* ]]; }

root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
command -v lem >/dev/null || { echo "error: lem not found; run scripts/setup.sh" >&2; exit 1; }

step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }   # known noise, see PLAN.md 2.3

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
proved="$HOME/.cache/dafny-plus/proved"; built="$HOME/.cache/dafny-plus/built"; mkdir -p "$proved" "$built"
# The C# project that `lem test` generates is in a temporary folder; this is how it finds its extra references.
export DirectoryBuildPropsPath="$root/packages/Directory.Build.props"
dafny="${DAFNY:-$(dirname "$(realpath "$(command -v lem)")")/dafny/dafny}"   # the one that lem uses
packages=(); for d in "$root"/packages/*/lemmata.toml; do packages+=("$(basename "$(dirname "$d")")"); done
# Examples that talk HTTP, the others, and what several of them share (nothing to run in it).
programs=(); networked=(); shared=()
for d in "$root"/examples/*/lemmata.toml; do
  if ! grep -q 'method Main' "$(dirname "$d")"/src/*.dfy; then shared+=("$(basename "$(dirname "$d")")")
  elif grep -q '^plus-http' "$d"; then networked+=("$(basename "$(dirname "$d")")")
  else programs+=("$(basename "$(dirname "$d")")"); fi
done

# together LIMIT FUNCTION NAME...: runs `FUNCTION NAME` for every name, at most LIMIT at the same time, shows
# the output of each in order, and sets `failed` when one of them failed.
# Never call it, or anything here, as `f || ...`: bash then ignores every failure inside f but the last.
failed=""
together() {
  local limit="$1" run="$2" name code; shift 2
  for name in "$@"; do
    while [ "$(jobs -rp | wc -l)" -ge "$limit" ]; do wait -n || true; done
    ( trap 'echo $? > "$logs/$run-$name.code"' EXIT; "$run" "$name" ) > "$logs/$run-$name" 2>&1 &
  done
  wait
  for name in "$@"; do
    cat "$logs/$run-$name"
    code="$(cat "$logs/$run-$name.code")"
    [ "$code" = 0 ] || { echo "FAILED $run $name: exit code $code" >&2; failed=yes; }
  done
}
cores="$(nproc)"

prove() { # prove packages/X | examples/X: verifies the tests of a package, or the sources of an example
  local files=() libraries=() used=() doo dependency file key what="${1/://}"
  if [[ "$what" == packages/* ]]; then files=("$root/$what"/tests/*.dfy); else files=("$root/$what"/src/*.dfy); fi
  for doo in "$root"/packages/plus-*/plus-*.doo; do libraries+=(--library "$doo"); done
  if [[ "$what" == examples/* ]]; then   # other examples that it uses are proved on their own
    while read -r dependency; do
      for file in "$root/examples/$dependency"/src/*.dfy; do libraries+=(--library "$file"); used+=("$file"); done
    done < <(sed -n 's/.*path = "\.\.\/\([^."/]*\)".*/\1/p' "$root/$what/lemmata.toml")
  fi
  # A .doo is a zip file with a time in it: hash what is inside.
  key="$( { "$dafny" --version; cat "${files[@]}" ${used[@]+"${used[@]}"}; for doo in "$root"/packages/plus-*/plus-*.doo; do
             unzip -p "$doo"; done; } | sha256sum | cut -d' ' -f1)"
  step "$what: dafny verify"
  if [ -e "$proved/$key" ]; then touch "$proved/$key"; echo "already proved"; return 0; fi
  "$dafny" verify --standard-libraries --unicode-char "${libraries[@]}" "${files[@]}" 2>&1 | quiet
  touch "$proved/$key"
}

test_package() { # `lem test` writes its C# project into a src/ folder, so every package gets its own copy
  step "$1: lem lock, ${full:+lem build, }lem test"
  mkdir "$logs/copy-$1"   # without what earlier builds left
  (cd "$root/packages" && tar -c --exclude=.lem --exclude=.lem-publish --exclude='*-lib' --exclude=deps .) \
    | tar -x -C "$logs/copy-$1"
  cd "$logs/copy-$1/$1"
  [ -n "$full" ] || printf '\n[test.options]\nno-verify = true\n' >> lemmata.toml
  { lem lock && { [ -z "$full" ] || lem build; } && lem test; } 2>&1 | quiet
  rm -rf "$logs/copy-$1"
}

build_example() { # not built again when nothing that goes into it changed
  local key example="$root/examples/$1"
  rm -rf "$example/bin"   # a failed build must not leave an old program behind
  step "example $1: ${full:+lem build, }native executable"
  key="$( { cat "$root/scripts/dafny-native.sh" "$example"/lemmata.toml "$example"/src/*.dfy
            sed -n 's/.*path = "\(.*\)".*/\1/p' "$example/lemmata.toml" | sort | while read -r dependency; do
              cat "$example/$dependency"/src/*.dfy; cat "$example/$dependency"/src/*{Externs,Interop}.cs 2>/dev/null || true
            done; } | sha256sum | cut -d' ' -f1)"
  if [ -z "$full" ] && [ -d "$built/$1-$key" ]; then
    mkdir -p "$example/bin"; cp -r "$built/$1-$key/." "$example/bin/"; touch "$built/$1-$key"
    echo "already built"; return 0
  fi
  (cd "$example" && lem lock && { [ -z "$full" ] || lem build; }) 2>&1 | quiet
  # --no-verify: `proofs` verifies the same sources with the same Dafny.
  "$root/scripts/dafny-native.sh" "$example" -- --no-verify 2>&1 | quiet
  rm -rf "$built/$1"-*; cp -r "$example/bin" "$built/$1-$key"
}

find "$proved" "$built" -mindepth 1 -maxdepth 1 -mtime +30 -exec rm -rf {} +   # not used for a month
if wants proofs; then
  step "workspace: lem build (packages/)"
  (cd "$root/packages" && lem build) 2>&1 | quiet
  together $(( (cores + 1) / 2 )) prove "${packages[@]/#/packages:}" "${programs[@]/#/examples:}" "${networked[@]/#/examples:}" "${shared[@]/#/examples:}"
fi
if wants tests; then together $(( (cores + 1) / 2 )) test_package "${packages[@]}"; fi
if wants programs; then together $(( (cores + 1) / 2 )) build_example "${programs[@]}"; fi
if wants sessions; then together $(( (cores + 1) / 2 )) build_example "${networked[@]}"; fi
[ -z "$failed" ] || exit 1

if wants programs; then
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

step "examples: run on samples"
cd "$samples"
wc="$root/examples/wc/bin/wc"; filter="$root/examples/jsonl-filter/bin/jsonl-filter"
expect_output wc-stdin 0 "$wc" < prose.txt
expect_output wc-files 1 "$wc" prose.txt events.jsonl missing.txt < /dev/null
expect_output filter-level-error 2 "$filter" level error < events.jsonl
expect_output filter-status-500 2 "$filter" status 500 < events.jsonl
expect_output filter-status-500 2 "$filter" status 5000e-1 < events.jsonl   # numbers are compared by value
expect_output filter-usage 64 "$filter" < /dev/null
csv2json="$root/examples/csv2json/bin/csv2json"; sha256="$root/examples/sha256/bin/sha256"
expect_output csv2json 0 "$csv2json" < people.csv
expect_output csv2json-ragged 1 "$csv2json" ';' < ragged.csv
expect_output sha256 1 "$sha256" prose.txt missing.txt events.jsonl < /dev/null
sha256sum -c expected/sha256.out --quiet || { echo "FAILED sha256: sha256sum disagrees" >&2; exit 1; }
fi

if wants sessions; then "$root/scripts/sessions.sh"; fi

echo; echo "All checks passed: ${parts[*]}${full:+ (full)}."
