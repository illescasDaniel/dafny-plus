#!/usr/bin/env bash
# Servers and clients of examples/ talking to each other on 127.0.0.1. Run by scripts/check.sh, after the programs are built.
#   - examples/http-notes driven with examples/http-get over HTTP and HTTPS; both transcripts are compared
#     with examples/samples/expected/http-session.out. Then stalled clients and parallel requests.
#   - examples/tasks-server driven with examples/tasks-client, on SQLite and, when PLUS_TEST_POSTGRES has an address
#     (postgres://...), on PostgreSQL; the transcripts are compared with examples/samples/expected/tasks-session.out.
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

# ---------------------------------------------------------------- the task list

tasks="$root/examples/tasks-client/bin/tasks-client"
task() { # task ARGS...: one tasks-client call, like `ask`
  local code=0
  echo "> $*"
  "$tasks" "$@" 2>&1 || code=$?
  echo "[exit $code]"
}
tasks_session() {
  task register "Ana"
  task add "Buy milk" --project home --priority high --due 2026-02-01
  task add "Write ñ 😀 '; DROP TABLE tasks; --" --project work
  task list
  task done 1
  task list --done no
  task list --search MILK
  task list --search 100%
  task projects
  task export
  printf 'title,project,priority,due\nOne,home,low,2026-03-01\n"Two, too",garden,,\n' | task import
  task list --sort priority
  task list --project home --sort due
  printf 'title,priority\nOne,urgent\n' | task import
  task show 99
  task remove 2
  task remove 2
  task add ""
  task list --sort nonsense
  task show one
  TASKS_TOKEN=wrong task list
}
tasks_on() { # tasks_on NAME DATABASE PORT
  local first other pages
  export TASKS_URL="http://127.0.0.1:$3"
  TASKS_DATABASE="$2" TASKS_PORT="$3" "$root/examples/tasks-server/bin/tasks-server" 2> "$logs/$1.err" &
  server=$!
  for _ in $(seq 100); do
    first="$("$tasks" register "Ana" 2>/dev/null)" && break
    kill -0 "$server" 2>/dev/null || break
    sleep 0.1
  done
  [ -n "$first" ] || { echo "FAILED $1: tasks-server did not start" >&2; cat "$logs/$1.err" >&2; exit 1; }
  export TASKS_TOKEN="$first"
  tasks_session > "$samples/actual-$1.out"
  diff -u "$samples/expected/tasks-session.out" "$samples/actual-$1.out" \
    || { echo "FAILED $1: transcript differs" >&2; exit 1; }
  rm "$samples/actual-$1.out"
  echo "ok: $1"

  # Another account sees nothing of the first. Then 16 clients at once, all with new tasks for the same new
  # projects: transactions that get in each other's way.
  other="$("$tasks" register "Ben")"
  [ -z "$(TASKS_TOKEN="$other" "$tasks" list)" ] && ! TASKS_TOKEN="$other" "$tasks" show 1 2>/dev/null \
    || { echo "FAILED $1: accounts see each other's tasks" >&2; exit 1; }
  TASKS_TOKEN="$other" bash -c 'seq 240 | xargs -P 16 -I "{}" bash -c '"'"'"$0" add "task {}" --project "p$(({} % 3))"'"'"' "$0"' "$tasks" \
    > "$logs/added" 2>&1 || { echo "FAILED $1: a parallel request failed" >&2; tail "$logs/added" "$logs/$1.err" >&2; exit 1; }
  pages="$(TASKS_TOKEN="$other" "$tasks" list | grep -o 'task [0-9]*' | sort -u | wc -l)"
  [ "$pages $(TASKS_TOKEN="$other" "$tasks" projects | tr '\n' ' ')" = "240 p0: 80 open, 0 done p1: 80 open, 0 done p2: 80 open, 0 done " ] \
    || { echo "FAILED $1: tasks were lost" >&2; exit 1; }
  echo "ok: $1-parallel"
  # Everything is still there after a restart, and no migration is done twice.
  kill "$server"; wait "$server" 2>/dev/null || true
  TASKS_DATABASE="$2" TASKS_PORT="$3" "$root/examples/tasks-server/bin/tasks-server" 2> "$logs/$1.err" &
  server=$!
  for _ in $(seq 100); do "$tasks" show 1 > "$logs/again" 2>/dev/null && break; sleep 0.1; done
  grep -q 'Buy milk' "$logs/again" && ! grep -q migration "$logs/$1.err" \
    || { echo "FAILED $1: not the same after a restart" >&2; cat "$logs/$1.err" >&2; exit 1; }
  echo "ok: $1-restart"
  kill "$server"; wait "$server" 2>/dev/null || true; server=""
}

step "examples: a task list on databases (tasks-client against tasks-server)"
tasks_on tasks-sqlite "$logs/tasks.db" "$((port + 2))"
case "${PLUS_TEST_POSTGRES:-}" in
  postgres://*)
    # A database of its own, made with the tool that comes with PostgreSQL.
    psql -q "$PLUS_TEST_POSTGRES" -c "DROP SCHEMA IF EXISTS tasks_session CASCADE" -c "CREATE SCHEMA tasks_session" 2>/dev/null
    tasks_on tasks-postgres "$PLUS_TEST_POSTGRES?Search%20Path=tasks_session" "$((port + 3))"
    psql -q "$PLUS_TEST_POSTGRES" -c "DROP SCHEMA tasks_session CASCADE" 2>/dev/null ;;
  *) echo "SKIPPED tasks-postgres: PLUS_TEST_POSTGRES has no postgres:// address" ;;
esac
