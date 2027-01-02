#!/usr/bin/env bash
# What still runs when a window ends: this starts `desktop-live ends HOW`, and looks at when the program ends, at its exit code and at what it said.
#   tools/desktop-live/ends.sh PROGRAM
# Needs a display. That the web view ends by itself is tried on Linux only.
set -euo pipefail

live="$1"; said="$(mktemp)"; program=""; child=""
if [ "$(uname)" = Linux ]; then isLinux=true most=3; else isLinux=false most=10; fi   # seconds: WebView2 takes a while to let go of its folder
trap 'kill $program $child 2> /dev/null || true; rm -f "$said"' EXIT

fail() { echo "FAILED $*" >&2; cat "$said" >&2; exit 1; }
has_ended() { ! kill -0 "$1" 2> /dev/null; }
# within SECONDS COMMAND ...: whether the command succeeds in that time.
within() {
  local tries=$(($1 * 10)); shift
  for ((i = 0; i < tries; i++)); do if "$@"; then return 0; fi; sleep 0.1; done
  return 1
}

try() { # try CODE HOW [left]: ends with CODE, a few seconds after the end of its window at the latest
  local code=0 want="$1"; shift
  : > "$said"   # not by the line below, which goes on before that is done
  "$live" ends "$@" >> "$said" 2>&1 & program=$!
  within 30 grep -q '^working' "$said" || fail "ends $*: its handler does not run"
  child="$(sed -n 's/^child //p' "$said")"
  [ "${2:-}" != left ] || pkill -KILL -P "$program" WebKitWebProces || fail "ends $*: there is no web process"   # a name has 15 letters here
  within "$most" has_ended "$program" || fail "ends $*: the program goes on"
  wait "$program" || code=$?; program=""
  [ "$code" = "$want" ] || fail "ends $*: exit code $code"
}
# The web view has its own words there too.
says() { [ "$(grep '^the handler\|^after\|^Ends: ' "$said" | tr -d '\r')" = "$1" ] || fail "$2: it says something else"; }

try 0 sleeps
says "" "a handler that sleeps"
# It was not told to end: nobody but a handler that looks at `closed` can know what to do with it.
if $isLinux && has_ended "$child"; then fail "a handler that sleeps: what it started ended too"; fi
kill "$child" 2> /dev/null || true
echo "ok the program ends though a handler sleeps"

try 0 watches
says $'the handler saw it\nafter Start' "a handler that watches"
if $isLinux; then within 1 has_ended "$child" || fail "a handler that watches: what it started goes on"; fi
echo "ok a handler sees that the window is closed, and Start returns as soon as it has ended"

try 0 waits
says $'the handler ended\nafter Start' "a handler without limits"
echo "ok Start waits for a handler"

if $isLinux; then
  try 1 watches left
  says $'the handler saw it\nEnds: the web view ended unexpectedly' "a web view that ends, and a handler that watches"
  try 1 sleeps left
  says "Ends: the web view ended unexpectedly" "a web view that ends, and a handler that sleeps"
  kill "$child" 2> /dev/null || true
  echo "ok the web view ends by itself"
fi
