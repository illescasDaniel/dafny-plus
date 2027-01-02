#!/usr/bin/env bash
# Finds proofs that pass only sometimes: it proves files several times, each time with other random numbers for the solver.
#   scripts/flaky.sh [-n TIMES] [PACKAGE|FILE.dfy ...]     without a name: all packages. TIMES is 5
# Prints the proofs that failed at least once, and those that needed more than a third of the time limit; exit code 1 when one failed.
# It takes about TIMES times as long as proving them, so this is for before a release, not for each commit.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v dafny >/dev/null || source "$env_file"
times=5; limit=30   # seconds: what `lem build` allows
if [ "${1:-}" = -n ]; then times="$2"; shift 2; fi
[ $# -gt 0 ] || set -- packages/*/
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
for what in "$@"; do
  if [ -d "$what" ]; then files=("${what%/}"/src/*.dfy); else files=("$what"); fi
  libraries=()
  for file in packages/*/src/*.dfy; do [[ " ${files[*]} " == *" $file "* ]] || libraries+=(--library "$file"); done
  echo "== $what" >&2
  # It stops with an error when a proof fails, which is what the table says as well.
  dafny measure-complexity --mutations "$times" --verification-time-limit "$limit" --cores "${CORES:-2}" --standard-libraries \
    --allow-warnings --allow-external-contracts --log-format "csv;LogFileName=$work/$(basename "$what").csv" \
    "${files[@]}" "${libraries[@]}" > "$work/log" 2>&1 || true
  # Without this line, it did not get to the end.
  grep -q "The total consumed resources are" "$work/log" && [ -f "$work/$(basename "$what").csv" ] && ! grep -q "resolution/type errors\|parse errors" "$work/log" \
    || { grep -v "was passed to --library" "$work/log" >&2; exit 2; }
done
python3 - "$limit" "$work"/*.csv <<'P'
import collections, csv, sys
limit, runs = int(sys.argv[1]), collections.defaultdict(list)
for name in sys.argv[2:]:
    for row in csv.reader(open(name)):
        if len(row) < 5 or row[0].startswith("TestResult."): continue
        h, m, s = row[2].split(":")
        runs[row[0]].append((row[1] == "Passed", int(h) * 3600 + int(m) * 60 + float(s)))
failed = {n: r for n, r in runs.items() if not all(ok for ok, _ in r)}
slow = {n: r for n, r in runs.items() if n not in failed and max(t for _, t in r) > limit / 3}
for title, found in (("failed", failed), ("slow", slow)):
    for n, r in sorted(found.items(), key=lambda x: -max(t for _, t in x[1])):
        print(f"{title}: {n}: {sum(not ok for ok, _ in r)} of {len(r)} times, {min(t for _, t in r):.1f} to {max(t for _, t in r):.1f} s")
print(f"{len(runs)} proofs, {len(failed)} failed at least once, {len(slow)} are slow")
sys.exit(1 if failed else 0)
P
