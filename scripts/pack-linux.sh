#!/usr/bin/env bash
# Packs what a project needs into one archive, for a release on GitHub: use it without the registry and without git.
#   scripts/pack-linux.sh FOLDER            writes FOLDER/dafny-plus-VERSION-linux-x64.tar.gz, from what is committed
#   scripts/pack-linux.sh --try FOLDER      also unpacks it, and makes, tests, builds and starts a project with it
# It has the packages without their tests, the templates, the documents, the scripts for a new project, and tools/dafny-plus already
# built. It is laid out as a checkout, so all of these work as they are. Uploads nothing.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
try=""; if [ "${1:-}" = --try ]; then try=yes; shift; fi
[ $# = 1 ] || { sed -n '3,4p' "$0" >&2; exit 2; }
mkdir -p "$1"; out="$(cd "$1" && pwd)"; commit=HEAD
version="$(git -C "$root" show "$commit:tools/dafny-plus/lemmata.toml" | sed -n 's/^version *= *"\(.*\)"/\1/p')"
name="dafny-plus-$version-linux-x64"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT

git -C "$root" archive --prefix="$name/" "$commit" LICENSE CHANGELOG.md packages templates docs .claude/skills/dafny-{plus,proofs,externs} \
  scripts/{setup,new-project,dafny-plus,pack-tool}.sh tools/README.md tools/dafny-plus | tar -x -C "$work"
made="$work/$name"
rm -rf "$made"/packages/*/tests "$made/tools/dafny-plus/tests"
"$made/scripts/dafny-plus.sh" > "$work/log" 2>&1 || true   # builds itself, then says how it is used
[ -s "$made/tools/dafny-plus/bin/key" ] || { cat "$work/log" >&2; exit 1; }
rm -f "$made/tools/dafny-plus/bin/lock"

cat > "$made/README.md" <<README
# dafny-plus $version

Verified packages for everyday programs in Dafny, and what is needed to start a project with them. What they are:
[the repository](https://github.com/illescasDaniel/dafny-plus/tree/v$version). Keep this folder: projects use the packages in it by path.

Needs Linux x64 with \`curl\`, \`unzip\`, clang or gcc, and the zlib headers. The first script puts the .NET SDK, Dafny and \`lem\` into
\`~/.cache/dafny-plus/tools\`, and changes nothing else.

\`\`\`bash
scripts/setup.sh && source ~/.cache/dafny-plus/tools/env.sh
\`\`\`

\`\`\`bash
scripts/new-project.sh service ~/notes      # or: program, page, desktop, desktop-react
\`\`\`

The README of the new project goes on from there, and so does [getting started](docs/getting-started.md).
Links to \`examples/\` and \`PLAN.md\` only work in the repository.
README
tar -C "$work" --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(git -C "$root" log -1 --format=%ct "$commit")" -cf - "$name" | gzip -9n > "$out/$name.tar.gz"
echo "$out/$name.tar.gz"

if [ -n "$try" ]; then
  mkdir "$work/try"; tar -xzf "$out/$name.tar.gz" -C "$work/try"; cd "$work/try"
  "$name/scripts/new-project.sh" program sums > /dev/null; cd sums
  for command in "verify" "test" "build -- --no-verify"; do
    # shellcheck disable=SC2086
    "../$name/scripts/dafny-plus.sh" $command > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
    if grep -q "building dafny-plus" "$work/log"; then echo "error: the tool in the archive was built again" >&2; exit 1; fi
  done
  [ "$(printf '1\n41\n' | bin/sums)" = 42 ] || { echo "error: a program built from the archive gives a wrong sum" >&2; exit 1; }
  echo "ok: unpacked, and a project proved, tested, built and started"
fi
