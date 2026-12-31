#!/usr/bin/env bash
# Prepares a release: checks everything from nothing, and packs what would be published. Publishes nothing.
#
# Usage: scripts/release.sh [--packed-only]
# The long check needs PLUS_TEST_POSTGRES, PLUS_TEST_MYSQL, PLUS_TEST_REDIS, PLUS_TEST_MONGO and PLUS_TEST_S3, see scripts/check.sh.
#   --packed-only   leaves out the long check (about half an hour); for trying this script
#
# Leaves in dist/ (git-ignored):
#   packages/   for each package the archive of its sources and its .doo for the Dafny of this machine
#   templates/  the templates, depending on versions and not on paths: from there they can be published
#   tools/      dafny-plus as a .NET tool, for NuGet
#   github/     the same tool, and everything for a new project in one archive, for a release on GitHub
#   SHA256SUMS
# docs/releasing.md says what comes before and after.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
full=yes
case "${1:-}" in "") ;; --packed-only) full="" ;; *) sed -n '4,6p' "$0"; exit 2 ;; esac
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || source "$env_file"
step() { echo; echo "=== $*"; }
quiet() { grep -v -E "passed to --library|warning CS[0-9]+" || true; }

[ -z "$(git -C "$root" status --porcelain)" ] || { echo "error: there are changes that are not committed" >&2; exit 1; }
# A release is checked with every database: without a server, check.sh says so and fails.
if [ -n "$full" ]; then PLUS_REQUIRE_POSTGRES=1 PLUS_REQUIRE_MYSQL=1 PLUS_REQUIRE_CONNECTORS=1 "$root/scripts/check.sh" --full; fi

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
git -C "$root" archive HEAD packages | tar -x -C "$work"   # exactly what is committed
rm -rf "$root/dist"; mkdir -p "$root/dist/packages" "$root/dist/templates"

step "packages: lem pack"
(cd "$work/packages" && lem pack --jobs 2) 2>&1 | quiet
for folder in "$work"/packages/*/; do
  [ -f "$folder/lemmata.toml" ] || continue
  for kind in zip doo; do   # lem puts some next to lemmata.toml and some in .lem-publish
    file="$(find "$folder" "$folder/.lem-publish" -maxdepth 1 -name "*.$kind" 2>/dev/null | head -1)"
    [ -n "$file" ] || { echo "error: lem pack left no .$kind for $(basename "$folder")" >&2; exit 1; }
    cp "$file" "$root/dist/packages/"
  done
done

# The templates with versions instead of paths. They can be locked and published only when the packages are in the registry;
# `lem pack` refuses them with paths. scripts/check.sh has proved, built and tried them with paths.
tool_version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$root/tools/dafny-plus/lemmata.toml")"
for folder in "$root"/templates/*/; do
  name="$(basename "$folder")"
  mkdir "$root/dist/templates/$name"
  git -C "$root" archive "HEAD:templates/$name" | tar -x -C "$root/dist/templates/$name"
  while read -r package; do
    version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$root/packages/$package/lemmata.toml" | head -1)"
    sed -i "s|^$package = { path = .*|$package = \"^$version\"|" "$root/dist/templates/$name/lemmata.toml"
  done < <(sed -n 's/^\([a-z-]*\) = { path = .*/\1/p' "$root/templates/$name/lemmata.toml")
  # The tool from NuGet instead of the script of this checkout, and links that work outside of it.
  mkdir "$root/dist/templates/$name/.config"
  printf '{ "version": 1, "isRoot": true, "tools": { "dafny-plus": { "version": "%s", "commands": ["dafny-plus"] } } }\n' "$tool_version" \
    > "$root/dist/templates/$name/.config/dotnet-tools.json"
  sed -i -e 's|\.\./\.\./scripts/dafny-plus\.sh|dotnet dafny-plus|g' -e 's|(\.\./\.\./|(https://github.com/illescasDaniel/dafny-plus/blob/main/|g' \
    "$root/dist/templates/$name/README.md"
done

step "dafny-plus: a .NET tool"
"$root/scripts/pack-tool.sh" --try "$root/dist/tools"

step "for GitHub: everything in one archive"
"$root/scripts/pack-linux.sh" "$root/dist/github"
cp "$root"/dist/tools/*.nupkg "$root/dist/github/"
(cd "$root/dist/github" && sha256sum -- *.tar.gz *.nupkg > SHA256SUMS)

step "dist"
"${LEM_DAFNY:-dafny}" --version | sed 's/^/built with Dafny /'
cd "$root/dist"
find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
ls -lR packages templates tools github | grep -E 'zip|doo|tar|nupkg|:$'
echo; echo "Ready. Nothing was published: see docs/releasing.md."
