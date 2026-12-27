#!/usr/bin/env bash
# Compile a Dafny program to a single native executable (C# backend + .NET Native AOT).
#
# Usage: scripts/dafny-native.sh [-o OUT_DIR] [-r RID] MAIN.dfy [MORE.dfy ...] [EXTERN.cs ...] [-- DAFNY_OPTIONS...]
#        scripts/dafny-native.sh [-o OUT_DIR] [-r RID] LEM_PROJECT_DIR [-- DAFNY_OPTIONS...]
#   MAIN.dfy     entry file, names the executable; MORE.dfy are compiled with it
#   LEM_PROJECT_DIR  a folder with a lemmata.toml (see "lem projects" below)
#   -o OUT_DIR   where the executable goes (default: ./bin, for a lem project: its bin/)
#   -r RID       .NET runtime identifier (default: this machine, e.g. linux-x64)
#   EXTERN.cs    C# files implementing {:extern} declarations
#   DAFNY_OPTIONS  passed to `dafny translate`, e.g. --standard-libraries --library plus.doo --no-verify
#
# lem projects: the executable is named after the package. The script runs `lem lock` (when there
# is no lemmata.lock) and `lem restore --source`, then compiles, from source and in one go:
#   - the project's src/**/*.dfy,
#   - every dependency: the `includes` lem writes to dfyconfig.toml (path dependencies) and
#     deps/*/src/**/*.dfy (registry dependencies),
#   - the extern .cs files next to those .dfy files (a X.cs beside a X.dfy is skipped: that is
#     build output `lem test`/`lem run` leave behind),
#   with the [options] of dfyconfig.toml and the Dafny of LEM_DAFNY (else the one on PATH), so the program is checked
#   by the same Dafny as `lem build`. Set DAFNY=/path/to/dafny to use another one.
#
# When an extern uses Microsoft.AspNetCore, the ASP.NET Core framework is referenced (a larger executable).
# Externs name the NuGet packages and static libraries they need in comment lines, see below.
#
# Needs: dafny (or lem), the .NET SDK, and a C toolchain (clang or gcc, zlib headers) for the AOT linker.
set -euo pipefail

usage() { sed -n '2,25p' "$0"; exit 2; }

out_dir=""; rid=""
while getopts "o:r:h" opt; do
  case "$opt" in
    o) out_dir="$OPTARG" ;;
    r) rid="$OPTARG" ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))

main=""; project=""; sources=(); externs=(); dafny_opts=(); user_opts=()
while [ $# -gt 0 ]; do
  case "$1" in
    --) shift; user_opts=("$@"); break ;;
    *.dfy) [ -n "$main" ] || main="$1"; sources+=("$(realpath "$1")") ;;
    *.cs) externs+=("$(realpath "$1")") ;;
    *) if [ -f "$1/lemmata.toml" ] && [ -z "$project" ]; then project="$(realpath "$1")"
       else echo "error: unexpected argument '$1'" >&2; exit 2; fi ;;
  esac
  shift
done
dafny="${DAFNY:-${LEM_DAFNY:-dafny}}"

if [ -n "$project" ]; then
  [ -z "$main" ] || { echo "error: give either a lem project folder or .dfy files, not both" >&2; exit 2; }
  command -v lem >/dev/null || { echo "error: lem is not on PATH (run scripts/setup.sh)" >&2; exit 1; }
  name="$(sed -n 's/^name *= *"\(.*\)" *$/\1/p' "$project/lemmata.toml" | head -1)"
  [ -n "$name" ] || { echo "error: no package name in $project/lemmata.toml" >&2; exit 1; }
  work="$project/.dafny-native"
  [ -n "$out_dir" ] || out_dir="$project/bin"

  echo "== lem restore --source" >&2
  (cd "$project" && { [ -f lemmata.lock ] || lem lock >&2; } && lem restore --source >&2)

  # Source folders: the project's own, path dependencies (dfyconfig.toml includes), registry ones (deps/).
  source_dirs=("$project/src")
  while IFS= read -r glob; do
    [ -n "$glob" ] && source_dirs+=("$(realpath "$project/${glob%%/\*\**}")")
  done < <(sed -n 's/^includes *= *\[\(.*\)\] *$/\1/p' "$project/dfyconfig.toml" | grep -o '"[^"]*"' | tr -d '"')
  for d in "$project"/deps/*/src; do [ -d "$d" ] && source_dirs+=("$(realpath "$d")"); done

  while IFS= read -r f; do
    case "$f" in
      *.dfy) sources+=("$f") ;;
      *.cs) [ -f "${f%.cs}.dfy" ] || externs+=("$f") ;;
    esac
  done < <(for d in "${source_dirs[@]}"; do
             find "$d" \( -name obj -o -name bin \) -prune -o -type f \( -name '*.dfy' -o -name '*.cs' \) -print
           done | sort -u)
  [ ${#sources[@]} -gt 0 ] || { echo "error: no .dfy files under $project/src" >&2; exit 1; }

  # [options] of dfyconfig.toml: booleans only (the `library` list does not apply to a source build).
  while IFS= read -r line; do
    case "$line" in
      *=*true*) dafny_opts+=("--$(echo "${line%%=*}" | tr -d ' ')") ;;
      *=*false*) dafny_opts+=("--$(echo "${line%%=*}" | tr -d ' '):false") ;;
    esac
  done < <(sed -n '/^\[options\]/,/^\[/p' "$project/dfyconfig.toml" | grep -E '^[a-z-]+ *= *(true|false) *$' || true)
else
  [ -n "$main" ] || usage
  name="$(basename "$main" .dfy)"
  work="$(dirname "$(realpath "$main")")/.dafny-native/$name"   # on disk, next to the source
  [ -n "$out_dir" ] || out_dir="bin"
fi
dafny_opts+=("${user_opts[@]}")

# The native build of .NET fails in a folder with a space in its path ("Platform linker not found").
if [[ "$work" == *[[:space:]]* ]]; then
  work="${XDG_CACHE_HOME:-$HOME/.cache}/dafny-plus/native/$(printf %s "$work" | sha256sum | cut -c1-16)"
fi
mkdir -p "$work/gen" "$out_dir"
rm -f "$work"/gen/*.cs
out_dir="$(realpath "$out_dir")"
export TMPDIR="$work/tmp"; mkdir -p "$TMPDIR"

echo "== dafny translate" >&2
"$dafny" translate cs --include-runtime --output "$work/gen/$name" "${sources[@]}" "${dafny_opts[@]}"

includes="gen/*.cs"
for e in "${externs[@]}"; do includes="$includes;$e"; done
# Externs over ASP.NET Core (plus-http-server) need its framework reference.
framework=""
if [ ${#externs[@]} -gt 0 ] && grep -q 'Microsoft\.AspNetCore\.' "${externs[@]}"; then
  framework='<FrameworkReference Include="Microsoft.AspNetCore.App" />'
fi
# Comment lines in extern files say what else they need:
#   // nuget: PACKAGE VERSION                    the latest, when several files name the same package
#   // static: LIBRARY = FILE.a [-lOTHER ...]    P/Invoke library linked into the executable when this machine
#                                                 has FILE.a; otherwise the shared library of the NuGet package
#                                                 is put next to the executable
references=""; bundled=()
if [ ${#externs[@]} -gt 0 ]; then
  while read -r package version; do
    references="$references<PackageReference Include=\"$package\" Version=\"$version\" />"
  done < <(sed -n 's#^// nuget: *##p' "${externs[@]}" | sort -V | awk '{ latest[$1] = $2 } END { for (p in latest) print p, latest[p] }' | sort)
  while read -r library _ archive others; do
    file="$(${CC:-cc} -print-file-name="$archive")"
    if [ -f "$file" ]; then
      references="$references<DirectPInvoke Include=\"$library\" /><NativeLibrary Include=\"$file\" />"
      for other in $others; do references="$references<LinkerArg Include=\"$other\" />"; done
      bundled+=("$library")
    else
      echo "note: no $archive on this machine: lib$library.so goes next to the executable, which needs it" >&2
    fi
  done < <(sed -n 's#^// static: *##p' "${externs[@]}" | sort -u)
fi
tfm="net$(dotnet --version | cut -d. -f1).0"
cat > "$work/$name.csproj" <<CSPROJ
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>$tfm</TargetFramework>
    <AssemblyName>$name</AssemblyName>
    <Nullable>disable</Nullable>
    <TreatWarningsAsErrors>false</TreatWarningsAsErrors>
    <NoWarn>CS0164;CS0219;CS1717;CS0162;CS0168;CS8981;CS0105;CS0649;CS0618;CS1718</NoWarn>
    <PublishAot>true</PublishAot>
    <InvariantGlobalization>true</InvariantGlobalization>
    <DebugType>none</DebugType>
    <StripSymbols>true</StripSymbols>
    <EnableDefaultCompileItems>false</EnableDefaultCompileItems>
  </PropertyGroup>
  <ItemGroup><Compile Include="$includes" />$framework$references</ItemGroup>
</Project>
CSPROJ

# Keep MSBuild from importing the user's Directory.Build.props/.targets (it takes the nearest one):
# those are for the C# projects of `lem test` and `lem run`.
unset DirectoryBuildPropsPath
echo '<Project />' > "$work/Directory.Build.props"
echo '<Project />' > "$work/Directory.Build.targets"

echo "== dotnet publish (Native AOT)" >&2
rid_args=(); [ -z "$rid" ] || rid_args=(-r "$rid")
dotnet publish "$work/$name.csproj" -c Release "${rid_args[@]}" -o "$out_dir" --nologo -v quiet
for library in "${bundled[@]}"; do rm -f "$out_dir/lib$library.so"; done   # linked in, not needed
echo "$out_dir/$name"
