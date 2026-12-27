#!/usr/bin/env bash
# Servers and clients of examples/ talking to each other on 127.0.0.1. Run by scripts/check.sh, after the programs are built.
#   - examples/http-notes driven with examples/http-get over HTTP and HTTPS; both transcripts are compared
#     with examples/samples/expected/http-session.out. Then stalled clients and parallel requests.
# Ports: PLUS_HTTP_TEST_PORT (default 18571) and the next few.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
samples="$root/examples/samples"
step() { echo; echo "=== $*"; }
logs="$(mktemp -d)"; server=""; stalled=()
trap 'kill $server "${stalled[@]}" 2>/dev/null || true; rm -rf "$logs"' EXIT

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
