#!/usr/bin/env bash
# Tries what dafny-plus makes of a page, in a browser: tools/page-live, and with clicks and keys tools/page-events.
#   scripts/page-live.sh [WORK]    WORK: a folder to keep, for looking at what went wrong
# The page has thousands of odd values in its looks, each followed by a rule that has to count, and it goes through 400 random trees, and after each step looks at what the document has. Then it prints nearly everything that Dafny can
# say, as short names, as long names, and in .NET: three times the same. Needs Chrome or Chromium, named in CHROME or found.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v "${LEM_DAFNY:-dafny}" >/dev/null || source "$env_file"
work="${1:-}"; [ -n "$work" ] || { work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT; }
mkdir -p "$work"; work="$(cd "$work" && pwd)"
chrome="${CHROME:-}"
for name in google-chrome chromium chromium-browser chrome /opt/pw-browsers/chromium; do
  [ -n "$chrome" ] || ! command -v "$name" > /dev/null || chrome="$name"
done
[ -n "$chrome" ] || { echo "error: no Chrome; name one in CHROME" >&2; exit 1; }

"${LEM_DAFNY:-dafny}" build --no-verify --allow-warnings --standard-libraries --unicode-char --output "$work/print" "$root"/tools/page-live/check/Print.dfy \
  "$root"/tools/page-live/src/Values.dfy "$root"/packages/plus-core/src/*.dfy > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
dotnet "$work/print.dll" > "$work/expected"
[ -s "$work/expected" ] || { echo "error: .NET printed nothing" >&2; exit 1; }
for kind in short plain; do
  options=(); [ $kind = short ] || options=(--plain)
  "$root/scripts/dafny-plus.sh" build "${options[@]}" -o "$work/$kind" "$root/tools/page-live" -- --no-verify > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
  # Chrome for Testing has experiments that people do not have; one of them reads broken CSS in another way.
  timeout 120 "$chrome" --headless --no-sandbox --disable-gpu --disable-field-trial-config --user-data-dir="$work/chrome" --virtual-time-budget=60000 --dump-dom "file://$work/$kind/index.html" \
    > "$work/$kind.html" 2> "$work/$kind.log" || { cat "$work/$kind.log" >&2; exit 1; }
  python3 -I - "$work/$kind.html" "$work/$kind.values" <<'PYTHON'
import html, re, sys
page = open(sys.argv[1], encoding="utf-8").read()
def inside(tag, name):
    found = re.search(f'<{tag} id="{name}">(.*?)</{tag}>', page, re.S)
    return html.unescape(found.group(1)) if found else "(not there)"
open(sys.argv[2], "w", encoding="utf-8").write(inside("pre", "values") + "\n")
end = inside("p", "end")
if not inside("pre", "css").endswith(" looks"): sys.exit(f"FAILED page-live: {inside('pre', 'css')}")
if end != "all fine": sys.exit(f"FAILED page-live: {end}: {inside('ul', 'problems')[:2000]}")
PYTHON
  diff "$work/expected" "$work/$kind.values" > "$work/$kind.diff" || { echo "FAILED page-live: .NET (<) and the browser (>) differ, $kind" >&2; cut -c1-400 "$work/$kind.diff" | head -40 >&2; exit 1; }
done
"$root/scripts/dafny-plus.sh" build -o "$work/events" "$root/tools/page-events" -- --no-verify > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
timeout 120 python3 -I "$root/tools/page-events/check.py" "$chrome" "$work/events/index.html"
# The same as people do it, with Playwright: our tests, and those of the template. It comes from npm, and uses the Chrome that is there.
if command -v npm > /dev/null; then
  mkdir -p "$work/site/e2e"
  "$root/scripts/dafny-plus.sh" build -o "$work/site/bin" "$root/templates/page" -- --no-verify > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
  cp "$root"/templates/page/e2e/* "$root"/tools/page-events/e2e/* "$work/site/e2e/"
  (cd "$work/site/e2e" && npm install --no-audit --no-fund > "$work/log" 2>&1 &&
    CHROME="$(command -v "$chrome")" PAGE="$work/events/index.html" timeout 300 npx playwright test --trace off --reporter=line > "$work/log" 2>&1) || { cat "$work/log" >&2; exit 1; }
  echo "ok: with Playwright, $(grep -o '[0-9]* passed' "$work/log")"
elif [ -n "${CI:-}" ]; then echo "error: no npm for Playwright" >&2; exit 1
else echo "skipped: Playwright needs npm"; fi
echo "ok: 400 trees, $(grep -o '[0-9]* looks</pre>' "$work/plain.html" | cut -d' ' -f1) values of CSS, and $(wc -l < "$work/expected") lines as in .NET"
