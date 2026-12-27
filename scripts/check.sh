#!/usr/bin/env bash
# Verify, test and build everything in this repository. Exits non-zero when something fails.
#   scripts/check.sh [--full] [PART...]     PART: packages, proofs, tests, programs, sessions (default: all)
#
#   packages  `lem build` at the workspace root (packages/): proves the packages, one after the other
#   proofs    proves the tests of every package, and every example
#   tests     the {:test} methods of all packages, compiled as one program (so plus-core is compiled once, not once
#             per package); with --full, `lem test` in every package
#   programs  the examples that need no network, as native executables (scripts/dafny-native.sh), and their
#             output on examples/samples/ compared with examples/samples/expected/
#   sessions  the other examples as native executables, talking to each other: see scripts/sessions.sh
#
# What was proved once is not proved again: lem remembers packages, this script tests and examples (by a hash
# of everything that goes into the proof, in ~/.cache/dafny-plus). Tests and programs are compiled
# without proving their sources a second time. The parts do not need each other: CI runs them side by side.
# --full forgets all that: `lem build` and a verifying `lem test` in every package and example, as a user
# would run them. Slow, meant for the nightly run and before a release.
#
# Needs openssl, and the toolchain of scripts/setup.sh (it sources the env file when lem is missing).
# The database parts use a PostgreSQL server when PLUS_TEST_POSTGRES has its address (postgres://...), and need psql then.
# Without it they are skipped, and that is an error when PLUS_REQUIRE_POSTGRES is set. The same goes for
# a MySQL server, with PLUS_TEST_MYSQL (mysql://...), PLUS_REQUIRE_MYSQL and mysql.
set -euo pipefail

full=""; parts=()
for argument in "$@"; do
  case "$argument" in
    --full) full=yes ;;
    packages|proofs|tests|programs|sessions) parts+=("$argument") ;;
    *) echo "usage: scripts/check.sh [--full] [packages|proofs|tests|programs|sessions ...]" >&2; exit 2 ;;
  esac
done
[ ${#parts[@]} -gt 0 ] || parts=(packages proofs tests programs sessions)
wants() { [[ " ${parts[*]} " == *" $1 "* ]]; }

root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
command -v lem >/dev/null || { echo "error: lem not found; run scripts/setup.sh" >&2; exit 1; }

if wants tests || wants sessions; then
  if [[ "${PLUS_TEST_POSTGRES:-}" != postgres://* && -n "${PLUS_REQUIRE_POSTGRES:-}" ]]; then
    echo "error: PLUS_TEST_POSTGRES has no postgres:// address" >&2; exit 1
  fi
fi
if { wants tests || wants sessions; } && [[ "${PLUS_TEST_MYSQL:-}" != mysql://* && -n "${PLUS_REQUIRE_MYSQL:-}" ]]; then
  echo "error: PLUS_TEST_MYSQL has no mysql:// address" >&2; exit 1
fi

step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }   # known noise, see PLAN.md 2.3

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
proved="$HOME/.cache/dafny-plus/proved"; built="$HOME/.cache/dafny-plus/built"; mkdir -p "$proved" "$built"
# The C# project that `lem test` generates is in a temporary folder; this is how it finds its extra references.
export DirectoryBuildPropsPath="$root/packages/Directory.Build.props"
dafny="${DAFNY:-${LEM_DAFNY:-dafny}}"; export LEM_DAFNY="$dafny"   # lem and this script use the same one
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

sources() { # sources FOLDER...: the Dafny files of these packages and of everything they depend on
  local todo=("$@") seen=" " folder name
  while [ ${#todo[@]} -gt 0 ]; do
    folder="${todo[0]}"; todo=("${todo[@]:1}")
    [[ "$seen" != *" $folder "* ]] || continue
    seen+="$folder "
    ls "$root/$folder"/src/*.dfy
    for name in $(sed -n 's/^\([a-z][a-z0-9-]*\) *= *["{].*/\1/p' "$root/$folder/lemmata.toml"); do
      if [ -d "$root/packages/$name" ]; then todo+=("packages/$name")
      elif [ -d "$root/examples/$name" ]; then todo+=("examples/$name"); fi
    done
  done
}

prove() { # prove packages:X | examples:X: verifies the tests of a package, or the sources of an example
  local files=() used=() libraries=() file key code=0 what="${1/://}" log="$logs/dafny-${1/:/-}"
  if [[ "$what" == packages/* ]]; then
    files=("$root/$what"/tests/*.dfy); mapfile -t used < <(sources "$what")
  else
    files=("$root/$what"/src/*.dfy); mapfile -t used < <(sources "$what" | grep -v "^$root/$what/")
  fi
  for file in "${used[@]}"; do libraries+=(--library "$file"); done
  key="$( { "$dafny" --version; cat "${files[@]}" "${used[@]}"; } | sha256sum | cut -d' ' -f1)"
  step "$what: dafny verify"
  if [ -e "$proved/$key" ]; then touch "$proved/$key"; echo "already proved"; return 0; fi
  # Dafny warns about every library that is a source file. All other warnings are errors, as for `lem build`.
  "$dafny" verify --allow-warnings --standard-libraries --unicode-char "${libraries[@]}" "${files[@]}" > "$log" 2>&1 || code=$?
  quiet < "$log"
  [ "$code" = 0 ] || return "$code"
  if quiet < "$log" | grep -q 'Warning'; then echo "error: warnings" >&2; return 1; fi
  touch "$proved/$key"
}

test_all() { # needs the names of modules to differ between the tests of all packages
  local tests code=0 passed all
  step "tests of all packages"
  mapfile -t tests < <(find "$root"/packages/*/tests -name '*.dfy' -type f)   # not the links: they are the same modules
  mkdir "$logs/tests"
  # Standard error is shown after the rest: in between, it would break up the lines that are counted.
  (cd "$logs/tests" && "$dafny" test --no-verify --allow-warnings --standard-libraries --unicode-char --output "$logs/tests/tests" \
    "$root"/packages/*/src/*.dfy "${tests[@]}" "$root"/packages/*/src/*{Externs,Interop}.cs) 2> "$logs/tests.err" \
    | quiet | tee "$logs/tests.out" || code=$?
  echo "--- standard error"; cat "$logs/tests.err"
  [ "$code" = 0 ] || return "$code"
  # A test that prints something has its PASSED on a later line.
  passed="$(grep -c -E '(^|: )PASSED$' "$logs/tests.out" || true)"; all="$(cat "${tests[@]}" | grep -c '{:test}')"
  [ "$passed" = "$all" ] || { echo "FAILED tests: $passed of $all passed" >&2; return 1; }
  echo "$passed tests passed$([ -n "${PLUS_TEST_POSTGRES:-}" ] || echo ", but nothing was tried on PostgreSQL")$(
    [ -n "${PLUS_TEST_MYSQL:-}" ] || echo ", but nothing was tried on MySQL")"
}

test_package() { # `lem test` writes its C# project into a src/ folder, so every package gets its own copy
  step "$1: lem lock, lem build, lem test"
  mkdir "$logs/copy-$1"   # without what earlier builds left
  (cd "$root/packages" && tar -c --exclude=.lem --exclude=.lem-publish --exclude='*-lib' --exclude=deps .) \
    | tar -x -C "$logs/copy-$1"
  cd "$logs/copy-$1/$1"
  { lem lock && lem build && lem test; } 2>&1 | quiet
  rm -rf "$logs/copy-$1"
}

build_example() { # not built again when nothing that goes into it changed
  local key used externs example="$root/examples/$1"
  rm -rf "$example/bin"   # a failed build must not leave an old program behind
  step "example $1: ${full:+lem build, }native executable"
  mapfile -t used < <(sources "examples/$1")
  mapfile -t externs < <(for file in "${used[@]}"; do ls "$(dirname "$file")"/*{Externs,Interop}.cs 2>/dev/null; done | sort -u)
  key="$( { "$dafny" --version; dotnet --version; cat "$root/scripts/dafny-native.sh" "$example/lemmata.toml" "${used[@]}" "${externs[@]}"
          } | sha256sum | cut -d' ' -f1)"
  if [ -z "$full" ] && [ -d "$built/$1/$key" ]; then
    mkdir -p "$example/bin"; cp -r "$built/$1/$key/." "$example/bin/"; touch "$built/$1"
    echo "already built"; return 0
  fi
  (cd "$example" && lem lock && { [ -z "$full" ] || lem build; }) 2>&1 | quiet
  # --no-verify: `packages` and `proofs` verify the same sources with the same Dafny.
  "$root/scripts/dafny-native.sh" "$example" -- --no-verify 2>&1 | quiet
  rm -rf "${built:?}/$1"; mkdir "$built/$1"; cp -r "$example/bin" "$built/$1/$key"
}

find "$proved" "$built" -mindepth 1 -maxdepth 1 -mtime +30 -exec rm -rf {} +   # not used for a month
if wants packages; then
  step "workspace: lem build (packages/)"
  (cd "$root/packages" && lem build) 2>&1 | quiet
fi
if wants proofs; then
  together $(( (cores + 1) / 2 )) prove "${packages[@]/#/packages:}" "${programs[@]/#/examples:}" "${networked[@]/#/examples:}" "${shared[@]/#/examples:}"
fi
if wants tests; then
  if [ -n "$full" ]; then together $(( (cores + 1) / 2 )) test_package "${packages[@]}"; else test_all; fi
fi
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
