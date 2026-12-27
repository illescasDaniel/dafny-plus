#!/usr/bin/env bash
# Verify, test and build everything in this repository. Exits non-zero at the first failure.
#   scripts/check.sh [--full]
#   1. `lem build` at the workspace root (packages/): every package verified in dependency order
#   2. per package: `lem lock`, `lem test`
#   3. per example: verified against the packages of step 1, native executable with scripts/dafny-native.sh,
#      then its output on examples/samples/ is compared with examples/samples/expected/
#   4. HTTP and HTTPS: examples/http-notes is started on 127.0.0.1 (port PLUS_HTTP_TEST_PORT, default
#      18571, and the next one for HTTPS) and driven with examples/http-get; both transcripts are
#      compared with expected/http-session.out. Then stalled clients and parallel requests.
# Steps 2 and 3 run at the same time, and so do the examples of step 3; their output is shown in order.
#
# `lem build` and `lem test` prove the sources of path dependencies again for every consumer. To prove each package
# only a few times, the examples use the .doo files of step 1, except http-notes: it depends on all four packages
# and is built with `lem build`, as a user would. --full runs `lem build` in every package and example.
#
# Needs openssl, and the toolchain of scripts/setup.sh on PATH (it sources the env file when lem is missing).
set -euo pipefail

full=""
case "${1:-}" in
  --full) full=yes ;;
  "") ;;
  *) echo "usage: scripts/check.sh [--full]" >&2; exit 2 ;;
esac

root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || { [ -f "$env_file" ] && source "$env_file"; }
command -v lem >/dev/null || { echo "error: lem not found; run scripts/setup.sh" >&2; exit 1; }

step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }   # known noise, see PLAN.md 2.3

step "workspace: lem build (packages/)"
(cd "$root/packages" && lem build) 2>&1 | quiet

logs="$(mktemp -d)"; server=""; stalled=()
trap 'kill $server "${stalled[@]}" 2>/dev/null || true; rm -rf "$logs"' EXIT

dafny="${DAFNY:-$(dirname "$(realpath "$(command -v lem)")")/dafny/dafny}"   # the one that lem uses
libraries=()
for doo in "$root"/packages/plus-*/plus-*.doo; do libraries+=(--library "$doo"); done

check_packages() { # check_packages WORKSPACE PACKAGE...
  local package workspace="$1"; shift
  for package in "$@"; do
    step "$package: lem lock, ${full:+lem build, }lem test"
    (cd "$workspace/$package" && lem lock && { [ -z "$full" ] || lem build; } && lem test) 2>&1 | quiet
  done
}
check_example() {
  if [ -n "$full" ] || [ "$1" = http-notes ]; then
    step "example $1: lem lock, lem build, native executable"
    (cd "$root/examples/$1" && lem lock && lem build) 2>&1 | quiet
  else
    step "example $1: dafny verify, native executable"
    "$dafny" verify --standard-libraries --unicode-char "${libraries[@]}" "$root/examples/$1"/src/*.dfy 2>&1 | quiet
    (cd "$root/examples/$1" && lem lock) 2>&1 | quiet
  fi
  # --no-verify: the same sources were verified above, by the same Dafny.
  "$root/scripts/dafny-native.sh" "$root/examples/$1" -- --no-verify 2>&1 | quiet
}

examples=(wc jsonl-filter csv2json sha256 http-notes http-get)
# Subshells started with `&` keep `set -e`; the exit code of each is collected by `wait`.
# `lem test` writes its C# project into the src/ folder of a dependency, so two of them cannot run in one workspace.
cp -r "$root/packages" "$logs/copy"
check_packages "$root/packages" plus-core plus-http-server > "$logs/packages-1" 2>&1 & jobs_=($!)
check_packages "$logs/copy" plus-sys plus-http > "$logs/packages-2" 2>&1 & jobs_+=($!)
for example in "${examples[@]}"; do
  check_example "$example" > "$logs/$example" 2>&1 & jobs_+=($!)
done
failed=""; i=0
for name in packages-1 packages-2 "${examples[@]}"; do
  code=0; wait "${jobs_[$i]}" || code=$?; i=$((i + 1))
  cat "$logs/$name"
  [ "$code" = 0 ] || { echo "FAILED $name: exit code $code" >&2; failed=yes; }
done
[ -z "$failed" ] || exit 1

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

port="${PLUS_HTTP_TEST_PORT:-18571}"
notes="$root/examples/http-notes/bin/http-notes"; get="$root/examples/http-get/bin/http-get"
ask() { # ask ARGS...: one http-get call; prints the call, the status (stderr), the body and the exit code
  local code=0
  echo "> ${*//$base/}"
  "$get" "$@" 2>&1 || code=$?
  echo "[exit $code]"
}
session() {
  ask "$base/notes"
  ask -d 'buy "bread"' "$base/notes"
  ask -X POST -d $'two\nlines, ñ and 😀' "$base/notes"
  ask "$base/notes"
  ask "$base/notes/2"
  ask -X PUT -d 'changed' "$base/notes/1"
  ask -X DELETE "$base/notes/2"
  ask "$base/notes/2"
  ask "$base/notes"
  ask "$base/notes/abc"
  ask -X PATCH "$base/notes/1"
  ask "$base/nothing"
  ask -H 'no colon here' "$base/notes"
}
start_server() { # start_server BASE ARGS...: starts http-notes and waits until it answers, at most 10 s
  local code; base="$1"; shift
  "$notes" "$@" 2> "$samples/actual-http-server.err" &
  server=$!
  for _ in $(seq 100); do
    code=0; "$get" "$base/ready" >/dev/null 2>&1 || code=$?
    [ "$code" != 1 ] || return 0   # 404: the server answers
    kill -0 "$server" 2>/dev/null || break
    sleep 0.1
  done
  echo "FAILED: http-notes did not start on $base" >&2; cat "$samples/actual-http-server.err" >&2; exit 1
}
stop_server() { kill "$server"; wait "$server" 2>/dev/null || true; server=""; rm "$samples/actual-http-server.err"; }
expect_session() { # expect_session NAME
  session > "$samples/actual-$1.out"
  diff -u "$samples/expected/http-session.out" "$samples/actual-$1.out" \
    || { echo "FAILED $1: transcript differs" >&2; exit 1; }
  rm "$samples/actual-$1.out"
  echo "ok: $1"
}

step "examples: HTTP and HTTPS sessions (http-get against http-notes)"
start_server "http://127.0.0.1:$port" "$port"
expect_session http-session
stop_server

# A certificate made for this run. .NET on Linux trusts the certificates in SSL_CERT_FILE.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 -subj /CN=dafny-plus-test \
  -addext "subjectAltName=IP:127.0.0.1" -keyout "$logs/key.pem" -out "$logs/cert.pem" 2>/dev/null
export SSL_CERT_FILE="$logs/cert.pem"
start_server "https://127.0.0.1:$((port + 1))" "$((port + 1))" "$logs/cert.pem" "$logs/key.pem"
expect_session https-session
untrusted="$(SSL_CERT_FILE=/dev/null "$get" "$base/notes" 2>&1 || true)"
case "$untrusted" in
  "http-get: TLS failed: "*) echo "ok: https-untrusted" ;;
  *) echo "FAILED https-untrusted: got '$untrusted'" >&2; exit 1 ;;
esac
stop_server

step "examples: stalled clients and parallel requests"
start_server "http://127.0.0.1:$port" "$port"
for _ in $(seq 20); do   # each sends part of a request and waits
  (exec 3<>"/dev/tcp/127.0.0.1/$port"
   printf 'POST /notes HTTP/1.1\r\nHost: x\r\nContent-Length: 10\r\n\r\nabc' >&3; exec sleep 60) &
  stalled+=($!)
done
sleep 0.3
timeout 3 "$get" "$base/notes" >/dev/null 2>&1 || { echo "FAILED: stalled clients block the others" >&2; exit 1; }
kill "${stalled[@]}"; wait "${stalled[@]}" 2>/dev/null || true; stalled=()
echo "ok: http-stalled-clients"
# Every note must get its own id, and none may be lost.
seq 200 | xargs -P 16 -I '{}' "$get" -d 'note {}' "$base/notes" > "$logs/created" 2>/dev/null \
  || { echo "FAILED http-parallel: a request failed" >&2; exit 1; }
"$get" "$base/notes" > "$logs/stored" 2>/dev/null
created="$(grep -o '"id":[0-9]*' "$logs/created" | sort -u)"; stored="$(grep -o '"id":[0-9]*' "$logs/stored" | sort -u)"
[ "$(wc -l <<< "$created")" = 200 ] && [ "$created" = "$stored" ] \
  || { echo "FAILED http-parallel: created and stored notes differ" >&2; exit 1; }
echo "ok: http-parallel"
stop_server

echo; echo "All checks passed."
