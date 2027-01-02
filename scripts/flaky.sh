#!/usr/bin/env bash
# Finds proofs that pass only sometimes: `dafny-plus verify --seeds` for packages, which proves everything several times, each time with other random numbers for the solver.
#   scripts/flaky.sh [-n TIMES] [PACKAGE|FILE.dfy ...]     without a name: all packages. TIMES is 5
# Prints the proofs that failed at least once, and those that needed more than a third of the time limit of `lem build`.
# Exit code: 1 when one failed, 2 when something could not be proved at all, as with a type that is wrong.
# It takes about TIMES times as long as proving them, so this is for before a release, not for each commit.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
times=5; worst=0
if [ "${1:-}" = -n ]; then times="$2"; shift 2; fi
[ $# -gt 0 ] || set -- packages/*/
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
for what in "$@"; do
  [ -e "$what" ] || { echo "error: there is no $what" >&2; exit 2; }
  if [ -d "$what" ]; then src="$(realpath "$what")/src"; file=(); else src="$(dirname "$(realpath "$what")")"; file=("src/$(basename "$what")"); fi
  # The packages find each other through their workspace, which only lem reads. So this is a project with the same files, that names all other packages.
  rm -rf "$work/project"; mkdir "$work/project"; ln -s "$src" "$work/project/src"
  { printf '[package]\nname = "flaky"\n[options]\nstandard-libraries = true\nunicode-char = true\n[dependencies]\n'
    for package in "$root"/packages/*/; do [ "${package}src" = "$src" ] || echo "$(basename "$package") = { path = \"${package%/}\" }"; done; } > "$work/project/lemmata.toml"
  echo "== $what" >&2
  code=0; (cd "$work/project" && "$root/scripts/dafny-plus.sh" verify --seeds "$times" ${file[@]+"${file[@]}"} -- "--cores:${CORES:-2}") || code=$?
  [ "$code" -le "$worst" ] || worst="$code"
done
exit "$worst"
