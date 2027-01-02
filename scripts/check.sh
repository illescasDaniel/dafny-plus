#!/usr/bin/env bash
# Verify, test and build everything in this repository. Exits non-zero when something fails.
#   scripts/check.sh [--full] [PART...]     PART: packages, proofs, tests, programs, sessions (default: all)
#
#   packages  what a proof does not see (scripts/check-compiled.py), and the documents: links, and code that is from a program
#             (scripts/check-docs.py). Then `lem build` at the workspace root
#             (packages/): proves the packages, one after the other
#   proofs    proves the tests of every package, and every example and template
#   tests     the {:test} methods of all packages and templates, compiled as one program (so plus-core is compiled once, not once
#             per package); with --full, `lem test` in every package
#   programs  the examples that need no network, as native executables (scripts/dafny-plus.sh build), and their
#             output on examples/samples/ compared with examples/samples/expected/; a new project from each template;
#             whether the sequences that dafny-plus puts into programs do the same as those of Dafny,
#             whether pages do the same in a browser as in .NET (scripts/page-live.sh, needs Chrome, and npm for Playwright),
#             whether the *.derived.dfy files are up to date, and dafny-plus as a .NET tool (scripts/pack-tool.sh)
#   sessions  the other examples, and the template for services, as native executables, talking to each other: see scripts/sessions.sh.
#             And windows with pages in them (tools/desktop-live), where WebKitGTK and xvfb are installed; desktop.yml does it on three systems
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
# a MySQL server, with PLUS_TEST_MYSQL (mysql://...), PLUS_REQUIRE_MYSQL and mysql; and for servers that only
# tests use, PLUS_TEST_REDIS (redis://...), PLUS_TEST_MONGO (mongodb://.../NAME?replicaSet=...) and
# PLUS_TEST_S3 ("http://HOST:PORT ID SECRET"), all three needed when PLUS_REQUIRE_CONNECTORS is set.
set -euo pipefail

export LEM_BUILD_TIMEOUT="${LEM_BUILD_TIMEOUT:-0}"   # otherwise lem stops a package after 15 minutes, which a busy machine needs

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
if wants tests && [[ -n "${PLUS_REQUIRE_CONNECTORS:-}" && ( -z "${PLUS_TEST_REDIS:-}" || -z "${PLUS_TEST_MONGO:-}" || -z "${PLUS_TEST_S3:-}" ) ]]; then
  echo "error: PLUS_TEST_REDIS, PLUS_TEST_MONGO or PLUS_TEST_S3 has no address" >&2; exit 1
fi

step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }   # known noise, see PLAN.md 2.3

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
proved="$HOME/.cache/dafny-plus/proved"; built="$HOME/.cache/dafny-plus/built"; mkdir -p "$proved" "$built"
# The C# project that `lem test` generates is in a temporary folder; this is how it finds its extra references.
export DirectoryBuildPropsPath="$root/packages/Directory.Build.props"
dafny="${DAFNY:-${LEM_DAFNY:-dafny}}"; export LEM_DAFNY="$dafny"   # lem and this script use the same one
export DOTNET_TieredPGO=0   # Dafny takes a third less time without the measuring of .NET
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
# What builds the examples.
tool=("$root"/scripts/{pack-tool,dafny-plus}.sh "$root"/tools/dafny-plus/{src/*.dfy,src/*.cs,runtime/*.cs} "$root"/packages/plus-{core,sys}/src/*.dfy
  "$root"/packages/plus-sys/src/*{Externs,Interop}.cs)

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

prove() { # prove packages:X | examples:X | templates:X: the tests of a package, the sources of an example, or both
  local files=() used=() libraries=() file key code=0 what="${1/://}" log="$logs/dafny-${1/:/-}"
  if [[ "$what" == packages/* ]]; then
    files=("$root/$what"/tests/*.dfy); mapfile -t used < <(sources "$what")
  else
    files=("$root/$what"/src/*.dfy)
    [ ! -d "$root/$what/tests" ] || files+=("$root/$what"/tests/*.dfy)
    mapfile -t used < <(sources "$what" | grep -v "^$root/$what/")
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

tests=(); used=()
all_tests() { # needs the names of modules to differ between the tests of all packages
  # Not the links, nor templates/desktop-react, which has the same Dafny as templates/desktop: they are the same modules.
  mapfile -t tests < <(find "$root"/packages/*/tests "$root"/{templates,tools}/*/tests "$root"/examples/{tasks-*,stargazer,jars}/tests -name '*.dfy' -type f | grep -v /desktop-react/ | sort)
  mapfile -t used < <(ls "$root"/packages/*/src/*.dfy "$root"/templates/*/src/*.dfy "$root"/examples/{tasks-model,tasks-server,stargazer,jars}/src/*.dfy "$root"/tools/dafny-plus/src/*.dfy \
    | grep -v '/\(templates\|examples\|tools\)/.*/Main.dfy$\|/desktop-react/')
}

test_native() { # the same tests in one native executable, as `dafny-plus build` makes it for users: with its sequences, and without what .NET trims away
  local file="$logs/native/AllTests.dfy" passed all key ready externs=("$root"/packages/*/src/*{Externs,Interop}.cs "$root"/tools/dafny-plus/src/*Externs.cs)
  step "tests of all packages, native"
  all_tests; mkdir "$logs/native"
  awk '/^module /{ module = $2; if (!(module in seen)) { seen[module] = 1; imports = imports "  import T" ++n " = " module "\n" }; names[module] = "T" n }
       /\{:test\}/{ match($0, /\{:test\} *(\{:[a-z_]+\} *)*[A-Za-z0-9_]+/); name = substr($0, RSTART, RLENGTH); sub(/.*[} ]/, "", name)
                    calls = calls "    " names[module] "." name "();\n    print \"" module "." name ": PASSED\\n\";\n" }
       END { print "module AllTests {\n" imports "\n  method Main()\n    decreases *\n  {\n" calls "  }\n}" }' "${tests[@]}" > "$file"
  # The tests always run; the program is not built again when nothing that goes into it changed.
  key="$( { "$dafny" --version; dotnet --version; cat "${tool[@]}" "$file" "${used[@]}" "${tests[@]}" "${externs[@]}"; } | sha256sum | cut -d' ' -f1)"
  ready="$built/tests-native/$key"
  if [ -z "$full" ] && [ -d "$ready" ]; then
    echo "already built"; cp -r "$ready" "$logs/native/bin"
  else
    "$root/scripts/dafny-plus.sh" build "$file" "${used[@]}" "${tests[@]}" "${externs[@]}" -o "$logs/native/bin" \
      -- --no-verify --standard-libraries --unicode-char > "$logs/native/log" 2>&1 || { cat "$logs/native/log"; return 1; }
    # The native compiler left a type out: a call that needs it ends the program.
    if grep IL3054 "$logs/native/log" >&2; then echo "FAILED native tests: a type without an end" >&2; return 1; fi
    rm -rf "$built/tests-native"; mkdir "$built/tests-native"; cp -r "$logs/native/bin" "$ready"
  fi
  # A failed `expect` ends the program.
  "$logs/native/bin/AllTests" > "$logs/native/out" 2> "$logs/native/err" || { tail -n 5 "$logs/native/out"; tail -n 40 "$logs/native/err" >&2; return 1; }
  passed="$(grep -c -E ': PASSED$' "$logs/native/out" || true)"; all="$(cat "${tests[@]}" | grep -c '{:test}')"
  [ "$passed" = "$all" ] || { echo "FAILED native tests: $passed of $all passed" >&2; return 1; }
  echo "$passed tests passed in a native executable"
}

test_all() {
  local code=0 passed all
  step "tests of all packages, the templates and tasks-server"
  all_tests
  mkdir "$logs/tests"
  # Standard error is shown after the rest: in between, it would break up the lines that are counted.
  (cd "$logs/tests" && "$dafny" test --no-verify --allow-warnings --standard-libraries --unicode-char --output "$logs/tests/tests" \
    "${used[@]}" "${tests[@]}" "$root"/packages/*/src/*{Externs,Interop}.cs "$root"/tools/dafny-plus/src/*Externs.cs) 2> "$logs/tests.err" \
    | quiet | tee "$logs/tests.out" || code=$?
  echo "--- standard error"; cat "$logs/tests.err"
  [ "$code" = 0 ] || return "$code"
  # A test that prints something has its PASSED on a later line.
  passed="$(grep -c -E '(^|: )PASSED$' "$logs/tests.out" || true)"; all="$(cat "${tests[@]}" | grep -c '{:test}')"
  [ "$passed" = "$all" ] || { echo "FAILED tests: $passed of $all passed" >&2; return 1; }
  echo "$passed tests passed$([ -n "${PLUS_TEST_POSTGRES:-}" ] || echo ", but nothing was tried on PostgreSQL")$(
    [ -n "${PLUS_TEST_MYSQL:-}" ] || echo ", but nothing was tried on MySQL")$(
    [ -n "${PLUS_TEST_REDIS:-}" ] || echo ", but nothing was tried on Redis")$(
    [ -n "${PLUS_TEST_MONGO:-}" ] || echo ", but nothing was tried on MongoDB")$(
    [ -n "${PLUS_TEST_S3:-}" ] || echo ", but nothing was tried on S3")"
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

build_example() { # build_example NAME | templates:NAME | tools:NAME: not built again when nothing that goes into it changed
  local key used externs what="examples/$1" example built="$built/${1/:/-}"
  [[ "$1" != *:* ]] || what="${1/://}"
  example="$root/$what"
  rm -rf "$example/bin"   # a failed build must not leave an old program behind
  step "$what: ${full:+lem build, }native executable"
  mapfile -t used < <(sources "$what")
  mapfile -t externs < <(for file in "${used[@]}"; do ls "$(dirname "$file")"/*{{Externs,Interop}.cs,{Externs,Runtime}.js} 2>/dev/null; done | sort -u)
  key="$( { "$dafny" --version; dotnet --version; cat "${tool[@]}" "$example/lemmata.toml" "${used[@]}" "${externs[@]}"
            [ ! -d "$example/web" ] || (cd "$example" && find web -type f -not -path 'web/node_modules/*' -not -path 'web/dist/*' | sort | xargs -d '\n' sha256sum)   # what goes into the program as it is
          } | sha256sum | cut -d' ' -f1)"
  if [ -z "$full" ] && [ -d "$built/$key" ]; then
    mkdir -p "$example/bin"; cp -r "$built/$key/." "$example/bin/"; touch "$built"
    echo "already built"; return 0
  fi
  (cd "$example" && lem lock && { [ -z "$full" ] || lem build; }) 2>&1 | quiet
  # --no-verify: `packages` and `proofs` verify the same sources with the same Dafny.
  "$root/scripts/dafny-plus.sh" build "$example" -- --no-verify 2>&1
  rm -rf "${built:?}"; mkdir "$built"; cp -r "$example/bin" "$built/$key"
}

compare_sequences() { # the sequences that `dafny-plus build` puts into programs do what those of Dafny do
  local key program="$root/tools/sequences-check"
  key="$( { "$dafny" --version; dotnet --version; cat "${tool[@]}" "$program"/src/*; } | sha256sum | cut -d' ' -f1)"
  step "the sequences of dafny-plus and those of Dafny: the same answers"
  if [ -e "$proved/$key" ]; then touch "$proved/$key"; echo "already compared"; return 0; fi
  "$root/scripts/dafny-plus.sh" build "$program" -o "$logs/ours" -- --no-verify > "$logs/built" || { cat "$logs/built"; return 1; }
  "$root/scripts/dafny-plus.sh" build "$program" -o "$logs/plain" --plain -- --no-verify > "$logs/built" || { cat "$logs/built"; return 1; }
  "$logs/ours/sequences-check" > "$logs/ours.out" && return 1; "$logs/plain/sequences-check" > "$logs/plain.out" && return 1   # both halt at the end
  cmp "$logs/ours.out" "$logs/plain.out"
  tail -1 "$logs/ours.out" | grep -q '^\[Program halted\] .*a constant can halt as well$' || { echo "FAILED: it did not get to its end" >&2; return 1; }
  local hashes; hashes="$("$logs/ours/sequences-check" hashes)"
  [ "$hashes" -ge 9990 ] || { echo "FAILED: 10000 texts have $hashes hashes, so maps with such keys are slow" >&2; return 1; }
  echo "$(wc -l < "$logs/ours.out") lines, the same in both"
  touch "$proved/$key"
}

compare_pages() { # what dafny-plus makes of a page does in a browser what Dafny does in .NET, and the page shows what the program says
  local key used program="$root/tools/page-live"
  step "a page in a browser"
  mapfile -t used < <(sources tools/page-live; sources tools/page-events; sources templates/page; sources examples/jars; sources packages/plus-ui-test; ls "$root"/{packages/plus-ui-test,templates/page,examples/jars}/tests/*.dfy)
  key="page-$( { "$dafny" --version; cat "${tool[@]}" "${used[@]}" "$root"/packages/plus-ui/src/*.js "$program"/{src/*.js,check/*.dfy,lemmata.toml} "$root"/tools/page-events/{check.py,driver.mjs,e2e/*,lemmata.toml} "$root"/templates/page/{e2e/*.js*,lemmata.toml} "$root/examples/jars/lemmata.toml" "$root/scripts/page-live.sh"; } | sha256sum | cut -d' ' -f1)"
  if [ -e "$proved/$key" ]; then touch "$proved/$key"; echo "already tried"; return 0; fi
  "$root/scripts/page-live.sh"
  touch "$proved/$key"
}

find "$proved" "$built" -mindepth 1 -maxdepth 1 -mtime +30 -exec rm -rf {} +   # not used for a month
if wants packages; then
  step "what Dafny makes of the packages: lost results, and recursion that is no loop"
  "$root/scripts/check-compiled.py"
  step "documents"
  "$root/scripts/check-docs.py"
  (cd "$root" && python3 .claude/skills/docs-1/scripts/docs_index.py check)
  step "workspace: lem build (packages/)"
  (cd "$root/packages" && lem build) 2>&1 | quiet
fi
if wants proofs; then
  together $(( (cores + 1) / 2 )) prove "${packages[@]/#/packages:}" "${programs[@]/#/examples:}" "${networked[@]/#/examples:}" "${shared[@]/#/examples:}" \
    templates:program templates:service templates:page templates:desktop tools:dafny-plus tools:derive-sample tools:sequences-check tools:desktop-live tools:files-live tools:unicode-live tools:page-live tools:page-events benchmarks:functions
fi
if wants tests; then
  if [ -n "$full" ]; then together $(( (cores + 1) / 2 )) test_package "${packages[@]}"; else test_all; fi
  test_native
fi
if wants programs; then
  step "schemas, tables, calls and test methods from annotations: up to date"
  "$root/scripts/dafny-plus.sh" derive --check "$root"/{templates,examples,tools,benchmarks}/*/src "$root"/{packages,templates,examples}/*/tests
  for folder in src tests web/src/dafny.ts web/src/style.css; do
    diff -r "$root/templates/desktop/$folder" "$root/templates/desktop-react/$folder" || { echo "FAILED templates: the two desktop ones differ only in their page" >&2; exit 1; }
  done
  "$root/scripts/pack-tool.sh" --try "$logs/tool"
fi
if wants programs; then
  compare_sequences
  compare_pages
  together $(( (cores + 1) / 2 )) build_example "${programs[@]}" templates:page
fi
if wants sessions; then together $(( (cores + 1) / 2 )) build_example "${networked[@]}" templates:service templates:desktop templates:desktop-react tools:desktop-live; fi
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
if printf 'a,b,a\n1,2,3\n' | "$csv2json" 2> /dev/null; then echo "FAILED csv2json: two columns with one name" >&2; exit 1; fi
if [ -e /dev/full ]; then   # what could not be written has to be told
  tells_full() { # tells_full PROGRAM ARGUMENT...
    if "$@" > /dev/full 2> "$logs/full"; then echo "FAILED $*: exit code 0 on a full disk" >&2; exit 1; fi
    [ -s "$logs/full" ] || { echo "FAILED $*: says nothing about a full disk" >&2; exit 1; }
  }
  tells_full "$wc" prose.txt
  tells_full "$csv2json" < people.csv
  tells_full "$sha256" prose.txt
  # More than its buffer holds.
  awk 'BEGIN { for (i = 0; i < 20000; i++) print "{\"a\":1}" }' > "$logs/many"
  tells_full "$filter" a 1 < "$logs/many"
  echo "ok: a full disk"
fi
printf '{"k":{"a":1.0,"b":[1e0]}}\n{"k":{"b":[1],"a":1}}\n{"k":{"b":[2],"a":1}}\n' > "$logs/nested"
[ "$("$filter" k '{"a":1,"b":[1]}' < "$logs/nested")" = "$(head -2 "$logs/nested")" ] || { echo "FAILED jsonl-filter: equal values inside others" >&2; exit 1; }
odd="$logs/"$'odd\n\nname'; echo odd > "$odd"
# As the sha256sum of GNU has it. That of Ubuntu 26.04 is another program, and does not read such lines with -c.
[ "$("$sha256" "$odd")" = "\\$(sha256sum < "$odd" | cut -d' ' -f1)  $logs/odd\n\nname" ] || { echo "FAILED sha256: a name with a line break" >&2; exit 1; }
rm "$odd"
expect_output sha256 1 "$sha256" prose.txt missing.txt events.jsonl < /dev/null
sha256sum -c expected/sha256.out --quiet || { echo "FAILED sha256: sha256sum disagrees" >&2; exit 1; }

step "new projects from the templates"
for template in program service page desktop desktop-react; do
  made="$logs/new, projects (1)/My $template"
  "$root/scripts/new-project.sh" "$template" "$made" > /dev/null
  diff -r "$root/templates/$template/src" "$made/src"; diff -r "$root/templates/$template/tests" "$made/tests"
  own="$(sed -n 's/^name = "\(.*\)"/\1/p' "$root/templates/$template/lemmata.toml")"
  (cd "$made" && lem lock) > "$logs/lock" 2>&1 && grep -q "^name = \"my-$template\"" "$made/lemmata.toml" \
    && [ ! -e "$made/web/node_modules" ] && ! grep -q "$own\|template = " "$made/lemmata.toml" "$made/README.md" \
    || { echo "FAILED new-project $template" >&2; cat "$logs/lock" >&2; exit 1; }
  while read -r link; do   # the links of the README, which start in the folder of the project
    [ -e "$made/$link" ] || { echo "FAILED new-project $template: $link is not there" >&2; exit 1; }
  done < <(grep -o '](\.[^)]*)' "$made/README.md" | tr -d '()]' | sed 's|#.*||')
  echo "ok: new-project-$template"
done
mkdir "$logs/twice"
printf 'const Table := seq(300_000_000, i => i)\nmethod Main(args: seq<string>) { print if |args| > 1 then |Table| else 1, "\\n"; }\n' > "$logs/twice/twice.dfy"
key="twice-$( { "$dafny" --version; cat "${tool[@]}" "$logs/twice/twice.dfy"; } | sha256sum | cut -d' ' -f1)"
if [ -e "$proved/$key" ]; then touch "$proved/$key"; echo "ok: two builds at once, no memory left (as before)"; else
  mkdir -p "$logs/twice/.dafny-native/twice/0123456789abcdef/gen"; touch "$logs/twice/.dafny-native/twice/0123456789abcdef.lock"   # left by a build that was stopped
  "$root/scripts/dafny-plus.sh" build "$logs/twice/twice.dfy" -o "$logs/twice/bin" -- --no-verify > "$logs/twice/one" 2>&1 & first=$!
  "$root/scripts/dafny-plus.sh" build "$logs/twice/twice.dfy" -o "$logs/twice/bin" -- --no-verify > "$logs/twice/two" 2>&1 || { cat "$logs/twice/two" >&2; exit 1; }
  wait "$first" || { cat "$logs/twice/one" >&2; exit 1; }
  [ "$(ls -A "$logs/twice/bin")" = twice ] && [ -z "$(ls -A "$logs/twice/.dafny-native/twice")" ] && [ "$("$logs/twice/bin/twice")" = 1 ] \
    || { echo "FAILED two builds at once" >&2; ls -AR "$logs/twice" >&2; exit 1; }
  code=0; said="$(DOTNET_GCHeapHardLimit=C800000 "$logs/twice/bin/twice" big 2>&1)" || code=$?
  [ "$code $said" = "137 [Program halted] out of memory: this program may use 200 MiB" ] || { echo "FAILED no memory left: exit code $code, '$said'" >&2; exit 1; }
  touch "$proved/$key"; echo "ok: two builds at once, no memory left"
fi
# Built like this, and not in templates/, because spaces and brackets in the path have been a problem.
mapfile -t used < <(sources templates/program; ls "$root"/packages/plus-sys/src/*.cs)
key="new-project-$( { "$dafny" --version; cat "$root/scripts/new-project.sh" "${tool[@]}" "${used[@]}"; } | sha256sum | cut -d' ' -f1)"
if [ -e "$proved/$key" ]; then touch "$proved/$key"; echo "ok: template-program (as before)"; else
  made="$logs/new, projects (1)/My program"; sums="$made/bin/my-program"
  "$root/scripts/dafny-plus.sh" build "$made" 2>&1 | tee "$logs/tried"
  grep -q " verified, 0 errors" "$logs/tried" || { echo "FAILED dafny-plus build: it proved nothing" >&2; exit 1; }
  [ "$(printf '1\n 41 \n\n' | "$sums")" = 42 ] && [ "$(printf '1\nx\n' | "$sums" 2>&1 || true)" = "total: line 2 is not a number: x" ] \
    || { echo "FAILED template program" >&2; exit 1; }
  (cd "$made" && "$root/scripts/dafny-plus.sh" verify && "$root/scripts/dafny-plus.sh" test) > "$logs/tried" 2>&1 \
    && grep -q " verified, 0 errors" "$logs/tried" && grep -q ": PASSED" "$logs/tried" && ! grep -q "FAILED" "$logs/tried" \
    || { echo "FAILED dafny-plus verify, test" >&2; cat "$logs/tried" >&2; exit 1; }
  # One file and those that need it, several times, and two commands of which one waits for the other.
  (cd "$made" && "$root/scripts/dafny-plus.sh" verify src/Total.dfy && "$root/scripts/dafny-plus.sh" verify --users src/Total.dfy && "$root/scripts/dafny-plus.sh" verify --seeds 2 src/Total.dfy) > "$logs/tried" 2>&1 \
    && [ "$(grep -c "^not proved again: 2 files that need it (Main.dfy, TotalTests.dfy)" "$logs/tried")" = 1 ] && [ "$(grep " verified, 0 errors" "$logs/tried" | sort -u | wc -l)" = 2 ] \
    && grep -q "^[1-9][0-9]* proofs, 0 failed at least once" "$logs/tried" || { echo "FAILED dafny-plus verify --users, --seeds" >&2; cat "$logs/tried" >&2; exit 1; }
  (cd "$made" && export DAFNY_PLUS_PROOFS=1 XDG_CACHE_HOME="$logs/cache"; "$root/scripts/dafny-plus.sh" verify > "$logs/one" 2>&1 & "$root/scripts/dafny-plus.sh" verify > "$logs/two" 2>&1 && wait $!) \
    && [ "$(cat "$logs/one" "$logs/two" | grep -c "^waiting for other commands that prove")" = 1 ] || { echo "FAILED dafny-plus verify: DAFNY_PLUS_PROOFS" >&2; cat "$logs/one" "$logs/two" >&2; exit 1; }
  printf 'module Bad {\n  const Bad: int := true\n}\n' > "$made/src/Bad.dfy"
  code=0; (cd "$made" && "$root/scripts/dafny-plus.sh" verify --seeds 2 src/Bad.dfy) > "$logs/tried" 2>&1 || code=$?; rm "$made/src/Bad.dfy"
  [ "$code" = 2 ] && grep -q "Bad.dfy(2,.*Error" "$logs/tried" || { echo "FAILED dafny-plus verify --seeds: a wrong type, exit code $code" >&2; cat "$logs/tried" >&2; exit 1; }
  # What it adds to what Dafny says, and a note about a list that is made again and again.
  printf 'module Bad {\n  import Plus.Text\n  function F(s: string): string { Text.ToLowerAsci(s) }\n}\n' > "$made/src/Bad.dfy"
  code=0; (cd "$made" && "$root/scripts/dafny-plus.sh" verify src/Bad.dfy) > "$logs/tried" 2>&1 || code=$?
  [ "$code" != 0 ] && grep -q "^Text has no ToLowerAsci. Nearest: Text.ToLowerAscii.*/Text.md$" "$logs/tried" || { echo "FAILED dafny-plus verify: nearest names" >&2; cat "$logs/tried" >&2; exit 1; }
  printf 'module Bad {\n  predicate P(n: nat) { n in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 17] }\n}\n' > "$made/src/Bad.dfy"
  code=0; (cd "$made" && "$root/scripts/dafny-plus.sh" verify src/Bad.dfy) > "$logs/tried" 2>&1 || code=$?; rm "$made/src/Bad.dfy"
  [ "$code" = 0 ] && grep -q "^note: Bad.dfy:2: these 16 values are made again at each call of P;" "$logs/tried" || { echo "FAILED dafny-plus verify: a list in a function, exit code $code" >&2; cat "$logs/tried" >&2; exit 1; }
  sed -i 's/\bensures\b/ensures false\n    ensures/' "$made"/src/Total.dfy
  code=0; (cd "$made" && "$root/scripts/dafny-plus.sh" verify --seeds 2) > "$logs/tried" 2>&1 || code=$?
  [ "$code" = 1 ] && grep -q "^failed: Total\..*: 2 of 2 times" "$logs/tried" || { echo "FAILED dafny-plus verify --seeds: a wrong proof, exit code $code" >&2; cat "$logs/tried" >&2; exit 1; }
  if (cd "$made" && "$root/scripts/dafny-plus.sh" verify) > "$logs/tried" 2>&1; then echo "FAILED dafny-plus verify: a wrong proof passed" >&2; exit 1; fi
  rm "$sums"
  if "$root/scripts/dafny-plus.sh" build "$made" > "$logs/tried" 2>&1 || [ -e "$sums" ]; then echo "FAILED dafny-plus build: a wrong proof passed" >&2; exit 1; fi
  # A package of one's own is proved as well.
  sed -i 's/\bensures false$//' "$made"/src/Total.dfy
  mkdir -p "$logs/new, projects (1)/mine/src"
  printf '[package]\nname = "mine"\nversion = "0.1.0"\n' > "$logs/new, projects (1)/mine/lemmata.toml"
  printf 'module Mine {\n  lemma Wrong() ensures false { }\n}\n' > "$logs/new, projects (1)/mine/src/Mine.dfy"
  sed -i 's/^\[dependencies\]$/&\nmine = { path = "..\/mine" }/' "$made/lemmata.toml"
  code=0; "$root/scripts/dafny-plus.sh" build "$made" > "$logs/tried" 2>&1 || code=$?
  [ "$code" = 4 ] && grep -q "Mine.dfy(2,.* postcondition" "$logs/tried" && [ ! -e "$sums" ] || { echo "FAILED dafny-plus build: a package of one's own is not proved" >&2; cat "$logs/tried" >&2; exit 1; }
  touch "$proved/$key"; echo "ok: template-program"
fi
fi

if wants sessions; then "$root/scripts/sessions.sh"; fi

echo; echo "All checks passed: ${parts[*]}${full:+ (full)}."
