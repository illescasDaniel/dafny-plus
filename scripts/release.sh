#!/usr/bin/env bash
# Prepares a release: checks everything from nothing, and packs what would be published. Publishes nothing.
#
# Usage: scripts/release.sh [--packed-only]
#   --packed-only   leaves out the long check (about half an hour); for trying this script
#
# Leaves in dist/ (git-ignored):
#   packages/   for each package the archive of its sources and its .doo for the Dafny of this machine
#   templates/  the templates, packed, and next to each a folder that depends on versions and not on paths: from there
#               it can be published
#   SHA256SUMS
# docs/releasing.md says what comes before and after.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
full=yes
case "${1:-}" in "") ;; --packed-only) full="" ;; *) sed -n '4,5p' "$0"; exit 2 ;; esac
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || source "$env_file"
step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }

[ -z "$(git -C "$root" status --porcelain)" ] || { echo "error: there are changes that are not committed" >&2; exit 1; }
if [ -n "$full" ]; then "$root/scripts/check.sh" --full; fi

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
git -C "$root" archive HEAD packages templates | tar -x -C "$work"   # exactly what is committed
rm -rf "$root/dist"; mkdir -p "$root/dist/packages" "$root/dist/templates"

step "packages: lem pack"
(cd "$work/packages" && lem pack) 2>&1 | quiet
for folder in "$work"/packages/*/; do
  [ -f "$folder/lemmata.toml" ] || continue
  found=("$folder"*.doo "$folder".lem-publish/*)
  for file in "${found[@]}"; do if [ -f "$file" ]; then cp "$file" "$root/dist/packages/"; fi; done
done

for folder in "$work"/templates/*/; do
  name="$(basename "$folder")"
  step "template $name: lem pack"
  (cd "$folder" && lem lock && lem pack) 2>&1 | quiet
  cp "$folder"/.lem-publish/*.zip "$root/dist/templates/"
  # The same with versions. This can be locked only when the packages are in the registry.
  mkdir "$root/dist/templates/$name"
  git -C "$root" archive "HEAD:templates/$name" | tar -x -C "$root/dist/templates/$name"
  while read -r package; do
    version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$root/packages/$package/lemmata.toml" | head -1)"
    sed -i "s|^$package = { path = .*|$package = \"^$version\"|" "$root/dist/templates/$name/lemmata.toml"
  done < <(sed -n 's/^\([a-z-]*\) = { path = .*/\1/p' "$root/templates/$name/lemmata.toml")
done

step "dist"
"${LEM_DAFNY:-dafny}" --version | sed 's/^/built with Dafny /'
cd "$root/dist"
find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
ls -lR packages templates | grep -E 'zip|doo|tar|:$'
echo; echo "Ready. Nothing was published: see docs/releasing.md."
