#!/usr/bin/env bash
# Servers and clients of examples/ talking to each other on 127.0.0.1. Run by scripts/check.sh, after the programs are built.
#   - examples/http-notes driven with examples/http-get over HTTP and HTTPS; both transcripts are compared
#     with examples/samples/expected/http-session.out. Then stalled clients and parallel requests.
#   - examples/split-bill, as the README shows it.
#   - examples/tasks-server driven with examples/tasks-client, on SQLite and, when PLUS_TEST_POSTGRES has an address
#     (postgres://...), on PostgreSQL, and the same with PLUS_TEST_MYSQL (mysql://...); the transcripts are compared
#     with examples/samples/expected/tasks-*.out. It also plays a browser and a language model.
#   - tools/desktop-live, examples/stargazer and the templates for the desktop: windows with pages, on a display that nobody sees. Without WebKitGTK or xvfb only
#     what the programs say about that.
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
code=0; "$get" "$base/notes" > /dev/full 2> "$logs/full" || code=$?
[ "$code" = 2 ] && grep -q "cannot write" "$logs/full" || { echo "FAILED http-get-disk-full: exit code $code" >&2; exit 1; }
echo "ok: http-get-disk-full"
# SIGTERM: the request that is on its way is answered, then the program ends with exit code 0.
exec 4<>"/dev/tcp/127.0.0.1/$port"
printf 'POST /notes HTTP/1.1\r\nHost: x\r\nConnection: close\r\nContent-Length: 10\r\n\r\nhalf ' >&4
sleep 0.3; kill "$server"; sleep 0.3
printf 'later' >&4
late="$(timeout 5 cat <&4 || true)"; exec 4>&-
code=0; wait "$server" || code=$?; server=""; rm "$samples/actual-http-server.err"
[[ "$code" = 0 && "$late" == *'"half later"'* ]] \
  || { echo "FAILED http-stop: exit code $code, answer '$late'" >&2; exit 1; }
echo "ok: http-stop"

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
  task export | sed -E 's/,20[0-9-]+T[0-9:.]+Z$/,NOW/'   # when it was made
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
api() { # api METHOD PATH [BODY]: what the client has no command for
  local code=0
  echo "> $*"
  "$get" -X "$1" ${3:+-d "$3" -H 'Content-Type: application/json'} -H "Authorization: Bearer $TASKS_TOKEN" "$TASKS_URL$2" 2>&1 || code=$?
  echo "[exit $code]"
}
others_session() { # one account trying to reach the tasks of another: number 1 is there, 9999 is not
  task list
  task projects
  task export
  task list --project home
  api GET '/tasks?search=milk'
  for id in 1 9999; do
    api GET "/tasks/$id"
    api PATCH "/tasks/$id" '{"title":"mine","done":false}'
    api DELETE "/tasks/$id"
  done
  # In a change, a field that is missing stays; null takes the due time away.
  task add "Mine" --due 2026-02-01 | sed 's/^ *[0-9]*//'
  own="$("$tasks" list | sed 's/^ *\([0-9]*\).*/\1/')"
  api PATCH "/tasks/$own" '{"priority":"high"}' | sed "s/\b$own\b/N/g"
  api PATCH "/tasks/$own" '{"due":null}' | sed "s/\b$own\b/N/g"
  api PATCH "/tasks/$own" '{"title":null}' | sed "s/\b$own\b/N/g"
  task remove "$own" | sed "s/\b$own\b/N/g"
}
model() { # model METHOD [PARAMETERS]: a request of the Model Context Protocol, version 2025-06-18
  api POST /mcp "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"$1\"${2:+,\"params\":$2}}"
}
more_session() { # files, numbers, live events, tools for models, the session of a browser
  local cookie watching
  "$tasks" watch --count 4 > "$logs/watched" 2>&1 & watching=$!
  for _ in $(seq 100); do grep -q watching "$logs/watched" && break; sleep 0.1; done
  task add "Pack" --project trip
  own="$("$tasks" list --project trip | sed 's/^ *\([0-9]*\).*/\1/')"
  head -c 300000 /dev/urandom > "$logs/photo 1.jpg"
  task attach "$own" "$logs/photo 1.jpg"
  task files "$own"
  "$tasks" fetch "$own" "$("$tasks" files "$own" | sed 's/^ *\([0-9]*\).*/\1/')" | cmp - "$logs/photo 1.jpg" && echo "the same file"
  task fetch "$own" 9999
  task attach 1 "$logs/photo 1.jpg"   # a task of somebody else
  model tools/call '{"name":"add_task","arguments":{"title":"Buy maps","project":"trip"}}'
  model tools/call '{"name":"change_task","arguments":{"id":'"$own"',"done":true}}'
  wait "$watching" || echo "watch: exit code $?"
  sed 's/^/watch: /' "$logs/watched"
  model tools/call '{"name":"list_projects"}'
  model tools/call '{"name":"list_tasks","arguments":{"project":"trip","size":1000}}'
  model tools/call '{"name":"read_task","arguments":{"id":1}}'
  TASKS_TOKEN=wrong model tools/call '{"name":"list_projects"}'
  task statistics
  # A browser: the token goes in once, and then there is a cookie. Another site cannot use it to change something.
  cookie="$(curl -sS -D - -o /dev/null -H 'Content-Type: application/json' -d "{\"token\":\"$TASKS_TOKEN\"}" "$TASKS_URL/session" \
            | sed -n 's/^[Ss]et-[Cc]ookie: \([^;]*\).*/\1/p')"
  browser() { echo "> browser $*"; curl -sS -w '[status %{http_code}]\n' -H "Cookie: $cookie" "${@:1:$#-1}" "$TASKS_URL${*: -1}"; }
  browser /projects
  browser -X DELETE -H 'Origin: http://other.example' "/tasks/$own"
  browser -X DELETE -H "Origin: $TASKS_URL" "/tasks/$own"
  browser -X DELETE -H "Origin: $TASKS_URL" /session
  browser /projects
  echo "> the page"; curl -sS --compressed "$TASKS_URL/" | grep -c '<title>'
}
tasks_on() { # tasks_on NAME DATABASE PORT
  local first other pages code
  export TASKS_URL="http://127.0.0.1:$3"
  DATABASE="$2" PORT="$3" "$root/examples/tasks-server/bin/tasks-server" 2> "$logs/$1.err" &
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
  "$tasks" export > "$logs/before"
  TASKS_TOKEN="$other" others_session | sed 's/"created":"[^"]*"/"created":"..."/' > "$samples/actual-$1-others.out"
  diff -u "$samples/expected/tasks-others.out" "$samples/actual-$1-others.out" \
    || { echo "FAILED $1: accounts see each other's tasks" >&2; exit 1; }
  "$tasks" export | cmp - "$logs/before" || { echo "FAILED $1: accounts change each other's tasks" >&2; exit 1; }
  rm "$samples/actual-$1-others.out"
  echo "ok: $1-others"
  TASKS_TOKEN="$("$tasks" register "Fay")" more_session 2>&1 \
    | sed -E -e 's/[0-9a-f]{64}/TOKEN/g; s/[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]*Z/TIME/g
              s#(\\?"id\\?":|added |changed |removed |tasks/|attach |files |fetch |show |^ +)[0-9]+#\1N#g' \
             -e "s#$logs#LOGS#g; s#$TASKS_URL#URL#g" > "$samples/actual-$1-more.out"
  diff -u "$samples/expected/tasks-more.out" "$samples/actual-$1-more.out" \
    || { echo "FAILED $1: files, events, tools or sessions differ" >&2; exit 1; }
  rm "$samples/actual-$1-more.out"
  echo "ok: $1-more"
  # More rows than the server takes at once.
  { echo title,project; seq -f 'row %g,big' 12000; } | TASKS_TOKEN="$("$tasks" register "Eva")" bash -c '"$0" import && "$0" projects' "$tasks" \
    > "$logs/import" 2>&1 || true
  [ "$(cat "$logs/import")" = $'12000 tasks added\nbig: 12000 open, 0 done' ] \
    || { echo "FAILED $1: import of many rows" >&2; cat "$logs/import" >&2; exit 1; }
  echo "ok: $1-import"
  TASKS_TOKEN="$other" bash -c 'seq 240 | xargs -P 16 -I "{}" bash -c '"'"'"$0" add "task {}" --project "p$(({} % 3))"'"'"' "$0"' "$tasks" \
    > "$logs/added" 2>&1 || { echo "FAILED $1: a parallel request failed" >&2; tail "$logs/added" "$logs/$1.err" >&2; exit 1; }
  pages="$(TASKS_TOKEN="$other" "$tasks" list | grep -o 'task [0-9]*' | sort -u | wc -l)"
  [ "$pages $(TASKS_TOKEN="$other" "$tasks" projects | tr '\n' ' ')" = "240 p0: 80 open, 0 done p1: 80 open, 0 done p2: 80 open, 0 done " ] \
    || { echo "FAILED $1: tasks were lost" >&2; exit 1; }
  echo "ok: $1-parallel"
  # Everything is still there after a restart, and no migration is done twice.
  code=0; kill "$server"; wait "$server" || code=$?
  [ "$code" = 0 ] || { echo "FAILED $1: exit code $code after SIGTERM" >&2; cat "$logs/$1.err" >&2; exit 1; }
  DATABASE="$2" PORT="$3" "$root/examples/tasks-server/bin/tasks-server" 2> "$logs/$1.err" &
  server=$!
  for _ in $(seq 100); do "$tasks" show 1 > "$logs/again" 2>/dev/null && break; sleep 0.1; done
  grep -q 'Buy milk' "$logs/again" && ! grep -q migration "$logs/$1.err" \
    || { echo "FAILED $1: not the same after a restart" >&2; cat "$logs/$1.err" >&2; exit 1; }
  echo "ok: $1-restart"
  kill "$server"; wait "$server" 2>/dev/null || true; server=""
}

step "examples: a bill, shared"
bill="$root/examples/split-bill/bin/split-bill"; at="http://127.0.0.1:$port"
DATABASE="$logs/bills.db" PORT="$port" "$bill" 2> "$logs/split-bill.err" & server=$!
for _ in $(seq 100); do curl -sf -o /dev/null "$at/docs" && break; sleep 0.1; done
code=0
said="$(BILLS_URL="$at" "$bill" Dinner 1000 3
        curl -s "$at/bills/1/shares"
        curl -s -w '%{http_code}' -H 'Content-Type: application/json' "$at/bills" -d '{"title":"Dinner","cents":"ten","people":0}'
        curl -s -H 'Content-Type: application/json' "$at/mcp" \
          -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"split_bill","arguments":{"id":1}}}'
        BILLS_URL="$at" "$bill" "" 100 7 2>&1 || echo "[exit $?]"
        "$bill" Dinner 1000 2>&1 || echo "[exit $?]"
        "$bill" --help)"
kill "$server"; wait "$server" || code=$?; server=""
[[ "$code" = 0 && "$said" == 'Dinner: 3.34 + 3.33 + 3.33'$'\n''[334,333,333]'*'"/cents","message":"must be a whole number"'*'"/people","message":"must be at least 1"'*422*'"result":[334,333,333]'*'title must have at least 1 character'*'[exit 64]'*'people is missing'*'usage: split-bill TITLE CENTS PEOPLE'*'[exit 64]'$'\n''usage: split-bill TITLE CENTS PEOPLE' ]] \
  || { echo "FAILED split-bill: exit code $code, answers '$said'" >&2; cat "$logs/split-bill.err" >&2; exit 1; }
echo "ok: split-bill"

step "the template for services"
DATABASE="$logs/notes.db" PORT="$port" "$root/templates/service/bin/plus-service" 2> "$logs/service.err" &
server=$!
for _ in $(seq 100); do curl -sf "http://127.0.0.1:$port/notes" > /dev/null && break; sleep 0.1; done
said="$(curl -s -H 'Content-Type: application/json' -d '{"text":"Buy milk"}' "http://127.0.0.1:$port/notes"
        curl -s -H 'Content-Type: application/json' "http://127.0.0.1:$port/mcp" \
          -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_notes","arguments":{"search":"milk"}}}'
        curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/docs")"
smoke="$("$root/examples/smoke/bin/smoke" "http://127.0.0.1:$port")" || { echo "FAILED smoke: $smoke" >&2; exit 1; }
code=0; kill "$server"; wait "$server" || code=$?; server=""
[[ "$code" = 0 && "$said" == '{"id":1,"text":"Buy milk",'*'"structuredContent":{"items":[{"id":1,"text":"Buy milk",'*200 ]] \
  || { echo "FAILED template service: exit code $code, answers '$said'" >&2; cat "$logs/service.err" >&2; exit 1; }
echo "ok: template-service"
code=0; smoke+="$("$root/examples/smoke/bin/smoke" "http://127.0.0.1:$port")" || code=$?   # nobody is there any more
[[ "$code $smoke" == "1   ok "*"  ok "*"  FAILED "*"does not answer"* ]] || { echo "FAILED smoke: exit code $code, '$smoke'" >&2; exit 1; }
echo "ok: smoke"

step "examples: a task list on databases (tasks-client against tasks-server)"
if [ -e /dev/full ] && "$tasks" --help > /dev/full 2> /dev/null; then echo "FAILED tasks-client: exit code 0 on a full disk" >&2; exit 1; fi
tasks_on tasks-sqlite "$logs/tasks.db" "$((port + 2))"
case "${PLUS_TEST_POSTGRES:-}" in
  postgres://*)
    # A database of its own, made with the tool that comes with PostgreSQL.
    sql() { psql -qX -v ON_ERROR_STOP=1 "$PLUS_TEST_POSTGRES" -c "SET client_min_messages = warning" "$@"; }
    sql -c "DROP SCHEMA IF EXISTS tasks_session CASCADE" -c "CREATE SCHEMA tasks_session"
    tasks_on tasks-postgres "$PLUS_TEST_POSTGRES?Search%20Path=tasks_session" "$((port + 3))"
    sql -c "DROP SCHEMA tasks_session CASCADE" ;;
  *) echo "SKIPPED tasks-postgres: PLUS_TEST_POSTGRES has no postgres:// address" ;;
esac
case "${PLUS_TEST_MYSQL:-}" in
  mysql://*)
    # Only this program has tables with these names in the database of the tests.
    address="${PLUS_TEST_MYSQL#mysql://}"; login="${address%@*}"; place="${address##*@}"; machine="${place%%/*}"
    [[ "$machine" == *:* ]] || machine="$machine:3306"
    mysql_() {
      MYSQL_PWD="$([[ "$login" != *:* ]] || echo "${login#*:}")" mysql --protocol=tcp -h "${machine%:*}" -P "${machine##*:}" \
        -u "${login%%:*}" "${place#*/}" "$@"
    }
    clean() { mysql_ -e "DROP TABLE IF EXISTS plus_migrations, logins, files, tasks, projects, accounts"; }
    clean
    tasks_on tasks-mysql "$PLUS_TEST_MYSQL" "$((port + 4))"
    clean ;;
  *) echo "SKIPPED tasks-mysql: PLUS_TEST_MYSQL has no mysql:// address" ;;
esac

step "examples: windows"
live="$root/tools/desktop-live/bin/desktop-live"; stars="$root/examples/stargazer/bin/stargazer"
export XDG_DATA_HOME="$logs/data"
code=0; said="$(env -u DISPLAY -u WAYLAND_DISPLAY "$stars" 2>&1)" || code=$?
[[ "$code $said" == "1 "*"Stargazer: no "* ]] || { echo "FAILED stargazer without a display: exit code $code, '$said'" >&2; exit 1; }
[ -f "$logs/data/stargazer/observations.db" ] || { echo "FAILED stargazer: its database is not in its folder" >&2; exit 1; }
code=0; said="$(env -u DISPLAY -u WAYLAND_DISPLAY "$root/examples/jars/bin/jars" 2>&1)" || code=$?
[[ "$code $said" == "1 "*"Jars: no "* ]] || { echo "FAILED jars without a display: exit code $code, '$said'" >&2; exit 1; }
for template in desktop desktop-react; do   # they look for their page first
  code=0; said="$(env -u DISPLAY -u WAYLAND_DISPLAY "$root/templates/$template/bin/"* 2>&1)" || code=$?
  [[ "$code $said" == "1 Notes: no "* ]] || { echo "FAILED templates/$template: exit code $code, '$said'" >&2; exit 1; }
done
said="$(env -u DISPLAY -u WAYLAND_DISPLAY "$live" ends nowhere)"
[[ "$(grep -c '^ok ' <<< "$said")" = 2 && "$said" == *$'\nafter Start' ]] || { echo "FAILED closed without a window: '$said'" >&2; exit 1; }
echo "ok: no display"
# A link is opened by the xdg-open of PATH, not by one that somebody has put into the current folder or next to the program.
mkdir -p "$logs/links/path" "$logs/links/here"; cp "$live" "$logs/links/here/live"
printf '#!/bin/sh\necho "$1" > "%s"\n' "$logs/links/opened" > "$logs/links/path/xdg-open"
printf '#!/bin/sh\ntouch "%s"\n' "$logs/links/planted" > "$logs/links/here/xdg-open"
chmod +x "$logs/links/"*/xdg-open
said="$(cd "$logs/links/here" && PATH="$logs/links/path:/usr/bin:/bin" ./live browser)"
for i in $(seq 50); do [ -s "$logs/links/opened" ] && break; sleep 0.1; done
[[ "$said $(cat "$logs/links/opened")" == "opened https://example.com/a?b=c" && ! -e "$logs/links/planted" ]] || { echo "FAILED a link: '$said', $(ls "$logs/links")" >&2; exit 1; }
said="$(cd "$logs/links/here" && PATH="$logs/links" ./live browser)"
[[ "$said" == "not opened" && ! -e "$logs/links/planted" ]] || { echo "FAILED a link without xdg-open: '$said'" >&2; exit 1; }
echo "ok: links"
if [[ "$(ldconfig -p)" == *libwebkit2gtk-4.1.so.0* ]] && command -v xvfb-run > /dev/null; then
  runs=(auto never always)
  # WebGPU, which WebKitGTK does not have.
  if command -v "${PLUS_DESKTOP_CHROMIUM:-google-chrome}" chromium chromium-browser > /dev/null; then
    runs+=(webgpu)
    if [ "$(id -u)" = 0 ]; then export PLUS_DESKTOP_CHROMIUM_FLAGS=--no-sandbox; fi   # Chromium does not start for root otherwise
  else
    echo "SKIPPED windows with WebGPU: they need Chrome or Chromium"
  fi
  # Processes of the web view can say something after the program has ended, so all of them append.
  for gpu in "${runs[@]}"; do   # at the same time
    ( timeout 90 xvfb-run -a "$live" "$gpu" >> "$logs/live-$gpu" 2>&1; echo "ended with $?" >> "$logs/live-$gpu" ) &
  done
  # A whole program with a menu, an icon and notifications; the services for those are there when Python has what they need.
  ( session=(); desktop=true
    for python in python3 /usr/bin/python3 /usr/bin/python3.12; do
      if command -v dbus-run-session > /dev/null && "$python" -c 'import gi.repository.GLib, dbus.mainloop.glib' 2> /dev/null; then
        session=(dbus-run-session --); desktop="$python '$root/tools/desktop-live/desktop.py' & sleep 1"; break
      fi
    done
    code=0
    timeout 90 "${session[@]}" bash -c "$desktop
      xvfb-run -a '$live' whole; code=\$?; kill %1 2> /dev/null; exit \$code" >> "$logs/live-whole" 2>&1 || code=$?
    echo "ended with $code" >> "$logs/live-whole" ) &
  wait
  for gpu in "${runs[@]}" whole; do
    grep -q '^all fine' "$logs/live-$gpu" && grep -q '^ended with 0' "$logs/live-$gpu" && ! grep -q '^FAILED' "$logs/live-$gpu" || { echo "FAILED windows, GPU: $gpu" >&2; cat "$logs/live-$gpu" >&2; exit 1; }
    echo "ok: windows, GPU: $gpu, $(grep -c '^ok ' "$logs/live-$gpu") checks"
  done
  code=0; timeout 90 xvfb-run -a "$root/tools/desktop-live/ends.sh" "$live" > "$logs/ends" 2>&1 || code=$?
  [[ "$code $(grep -c '^ok ' "$logs/ends")" = "0 4" ]] || { echo "FAILED windows that end while a handler runs: exit code $code" >&2; cat "$logs/ends" >&2; exit 1; }
  echo "ok: windows that end while a handler runs"
  # Everything in it is Dafny, also the page. A hand on the keyboard: to the second jar, which has a field for what is taken out of it.
  if command -v xdotool > /dev/null; then
    xvfb-run -a bash -c '"$1" & program=$!
      window="$(timeout 20 xdotool search --sync --onlyvisible --name "^Jars$" | tail -1)"; sleep 2; xdotool windowfocus "$window"
      for key in Tab Tab Tab Tab Return; do xdotool key "$key"; sleep 0.2; done; sleep 0.5
      xdotool type --delay 40 "Bread"; xdotool key Tab; xdotool type --delay 40 "12,50"; xdotool key Return
      for i in $(seq 50); do [ -s "$XDG_DATA_HOME/jars/jars.json" ] && break; sleep 0.1; done; kill $program' _ "$root/examples/jars/bin/jars" > "$logs/jars" 2>&1 || true
    grep -q '"jar":"food","cents":1250,"what":"Bread"' "$logs/data/jars/jars.json" || { echo "FAILED jars: what was typed is not in its file" >&2; cat "$logs/jars" >&2; exit 1; }
    echo "ok: jars, a page in Dafny"
    for template in desktop desktop-react; do
      code=0
      xvfb-run -a bash -c '"$1" & program=$!
        window="$(timeout 20 xdotool search --sync --onlyvisible --name "^Notes$" | tail -1)"; sleep 1; python3 "$2" "$window"
        for i in $(seq 30); do kill -0 $program 2> /dev/null || break; sleep 0.1; done
        kill $program 2> /dev/null; wait $program' _ "$root/templates/$template/bin/"* "$root/tools/desktop-live/close-window.py" > "$logs/template" 2>&1 || code=$?
      [ "$code" = 0 ] || { echo "FAILED templates/$template: exit code $code after its window was closed" >&2; cat "$logs/template" >&2; exit 1; }
    done
    echo "ok: the templates for the desktop end with their window"
  else
    echo "SKIPPED jars, and the end of the templates: xdotool is not here"
  fi
else
  echo "SKIPPED windows: they need libwebkit2gtk-4.1-0 and xvfb"
fi
