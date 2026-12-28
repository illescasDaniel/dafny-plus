#!/usr/bin/env bash
# Quick rounds while you change a lem project: half a minute instead of the minutes that `lem build` and `lem test` need,
# because the packages it depends on are not proved again. Before you are done, run `lem build` and `lem test` all the same.
#
# Usage, in the folder of the project:
#   quick.sh verify [FILE.dfy ...]   proves these files (default: all of src/); a file of tests/ too
#                                    says so when a derived file is not up to date (scripts/derive.sh)
#   quick.sh test [FILE.dfy ...]     runs the {:test} methods of these files (default: all of tests/), without any proof
# CORES=2 says how many processors to use.
set -euo pipefail

usage() { sed -n '5,9p' "$0"; exit 2; }
[ $# -ge 1 ] || usage
what="$1"; shift
[ -f lemmata.toml ] || { echo "error: there is no lemmata.toml here" >&2; exit 1; }
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v "${LEM_DAFNY:-dafny}" >/dev/null || source "$env_file"

# The sources of the packages: those with a path, and those that lem put into deps/.
packages=()
while read -r path; do packages+=("$path/src"); done < <(sed -n 's/^[a-z0-9-]* *= *{.*path *= *"\([^"]*\)".*/\1/p' lemmata.toml)
for folder in deps/*/src; do if [ -d "$folder" ]; then packages+=("$folder"); fi; done
mine=(); while read -r file; do mine+=("$file"); done < <(find "$PWD/src" -name '*.dfy' | sort)
theirs=(); externs=()
while read -r file; do theirs+=("$(realpath "$file")"); done < <([ ${#packages[@]} -eq 0 ] || find "${packages[@]}" -name '*.dfy' | sort)
while read -r file; do
  # An X.cs beside an X.dfy was left there by `lem test`.
  if [ ! -f "${file%.cs}.dfy" ]; then externs+=("$(realpath "$file")"); fi
done < <(find ${packages[@]+"${packages[@]}"} src -name '*.cs' -not -path '*/obj/*' -not -path '*/bin/*' | sort)
options=(--standard-libraries --allow-warnings --cores "${CORES:-2}")
quiet() { grep -v -E 'passed to --library|warning CS[0-9]+' || true; }

case "$what" in
  verify)
    if [ -d src ] && { grep -q -r --include='*.dfy' '{:\(json\|table\)\b' src || [ -n "$(find src -name '*.derived.dfy')" ]; }; then
      derive="$(dirname "$(realpath "$0")")/derive.sh"
      "$derive" --check src || { echo "to write them: $derive src" >&2; exit 1; }
    fi
    files=(); for file; do files+=("$(realpath "$file")"); done
    [ ${#files[@]} -gt 0 ] || files=("${mine[@]}")
    libraries=()
    for file in ${theirs[@]+"${theirs[@]}"} "${mine[@]}"; do
      [[ " ${files[*]} " == *" $file "* ]] || libraries+=(--library "$file")
    done
    "${LEM_DAFNY:-dafny}" verify "${options[@]}" --verification-time-limit "${SECONDS_EACH:-60}" \
      ${libraries[@]+"${libraries[@]}"} "${files[@]}" 2>&1 | quiet ;;
  test)
    files=(); for file; do files+=("$(realpath "$file")"); done
    if [ ${#files[@]} -eq 0 ]; then while read -r file; do files+=("$file"); done < <(find "$PWD/tests" -name '*.dfy' | sort); fi
    # The program has a Main, and so has the one that runs the tests.
    sources=(); for file in "${mine[@]}"; do grep -q -E '^ *method (\{[^}]*\} *)?Main *\(' "$file" || sources+=("$file"); done
    work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
    if [ -f Directory.Build.props ]; then export DirectoryBuildPropsPath="$PWD/Directory.Build.props"; fi
    "${LEM_DAFNY:-dafny}" test --no-verify "${options[@]}" --output "$work/tests" \
      ${theirs[@]+"${theirs[@]}"} ${sources[@]+"${sources[@]}"} "${files[@]}" ${externs[@]+"${externs[@]}"} 2>&1 | quiet ;;
  *) usage ;;
esac
