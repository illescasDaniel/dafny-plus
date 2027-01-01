#!/usr/bin/env bash
# A new project from a template of this checkout.
#
# Usage: scripts/new-project.sh program|service|page|desktop|desktop-react FOLDER [NAME]
#   program         a command-line program
#   service         a REST service with a database and tools for language models
#   page            a web page, all of it in Dafny
#   desktop         a program with a window, and its page in TypeScript
#   desktop-react   the same with a page in React
#   FOLDER          must not exist, or be empty
#   NAME            of the package and the executable: a-z, 0-9 and '-' (default: the name of the folder)
#
# The project uses the packages of this checkout, by path. Once they are in the registry, `lem new` does the same without one.
# The skills for coding agents that are about Dafny (.claude/skills/dafny-*) are copied too; NO_SKILLS=1 leaves them out.
set -euo pipefail

usage() { sed -n '4,11p' "$0"; exit 2; }
[ $# -ge 2 ] && [ $# -le 3 ] || usage
root="$(cd "$(dirname "$0")/.." && pwd)"
template="$root/templates/$1"
[[ "$1" != */* && -f "$template/lemmata.toml" ]] || usage
name="${3:-$(basename "$2" | tr 'A-Z_. ' 'a-z---')}"
[[ "$name" =~ ^[a-z][a-z0-9-]*$ ]] || { echo "error: not a name for a package: $name" >&2; exit 2; }
if [ -e "$2" ] && { [ ! -d "$2" ] || [ -n "$(ls -A "$2")" ]; }; then echo "error: $2 is not an empty folder" >&2; exit 1; fi

mkdir -p "$2"; folder="$(cd "$2" && pwd)"
case "$folder/" in "$template"/*) echo "error: $2 is inside the template" >&2; exit 1 ;; esac
# Only what belongs to the template, not what a build left there.
(cd "$template" && tar -c --exclude=./deps --exclude=./bin --exclude=./.dafny-native --exclude=./dfyconfig.toml \
  --exclude=./lemmata.lock --exclude=./web/node_modules --exclude=./web/dist .) | tar -x -C "$folder"
back="$(realpath --relative-to="$folder" "$root")"
if [[ "$back" == *[\"\\\&\|]* ]]; then echo "error: the path $back has characters that do not fit in lemmata.toml" >&2; exit 1; fi
sed -i -e "s|^name = .*|name = \"$name\"|" -e '/^description = /d' -e '/^license = /d' -e '/^repository = /d' -e '/^template = /d' -e "s|\"\.\./\.\./|\"$back/|" "$folder/lemmata.toml"
own="$(sed -n 's/^name = "\(.*\)"/\1/p' "$template/lemmata.toml")"
sed -i -e "s|$own|$name|g" -e "s|\.\./\.\./|$back/|g" "$folder/README.md"
if [ -z "${NO_SKILLS:-}" ] && [ -d "$root/.claude/skills" ]; then
  mkdir -p "$folder/.claude/skills"; cp -r "$root"/.claude/skills/dafny-* "$folder/.claude/skills/"
fi

echo "$folder: a new ${1}, $name. Next:"
case "$1" in
  page|desktop*) echo "  cd $(printf %q "$2") && $(printf %q "$root/scripts/dafny-plus.sh") dev"; echo "See README.md there." ;;
  *) echo "  cd $(printf %q "$2") && $(printf %q "$root/scripts/dafny-plus.sh") build"
     echo "See README.md there. While you change it, \"verify\" and \"test\" instead of \"build\"." ;;
esac
