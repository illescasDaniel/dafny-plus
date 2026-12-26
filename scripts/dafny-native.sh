#!/usr/bin/env bash
# Compile a Dafny program to a single native executable (C# backend + .NET Native AOT).
#
# Usage: scripts/dafny-native.sh [-o OUT_DIR] [-r RID] MAIN.dfy [MORE.dfy ...] [EXTERN.cs ...] [-- DAFNY_OPTIONS...]
#   MAIN.dfy     entry file, names the executable; MORE.dfy are compiled with it
#   -o OUT_DIR   where the executable goes (default: ./bin)
#   -r RID       .NET runtime identifier (default: this machine, e.g. linux-x64)
#   EXTERN.cs    C# files implementing {:extern} declarations
#   DAFNY_OPTIONS  passed to `dafny translate`, e.g. --standard-libraries --library plus.doo --no-verify
#
# Needs: dafny, the .NET SDK, and a C toolchain (clang or gcc) for the AOT linker.
set -euo pipefail

out_dir="bin"; rid=""
while getopts "o:r:h" opt; do
  case "$opt" in
    o) out_dir="$OPTARG" ;;
    r) rid="$OPTARG" ;;
    *) sed -n '2,11p' "$0"; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

main=""; sources=(); externs=(); dafny_opts=()
while [ $# -gt 0 ]; do
  case "$1" in
    --) shift; dafny_opts=("$@"); break ;;
    *.dfy) [ -n "$main" ] || main="$1"; sources+=("$1") ;;
    *.cs) externs+=("$(realpath "$1")") ;;
    *) echo "error: unexpected argument '$1'" >&2; exit 2 ;;
  esac
  shift
done
[ -n "$main" ] || { sed -n '2,11p' "$0"; exit 2; }

name="$(basename "$main" .dfy)"
work="$(dirname "$(realpath "$main")")/.dafny-native/$name"   # on disk, next to the source
mkdir -p "$work/gen" "$out_dir"
out_dir="$(realpath "$out_dir")"
export TMPDIR="$work/tmp"; mkdir -p "$TMPDIR"

echo "== dafny translate" >&2
dafny translate cs --include-runtime --output "$work/gen/$name" "${sources[@]}" "${dafny_opts[@]}"

includes="gen/*.cs"
for e in "${externs[@]}"; do includes="$includes;$e"; done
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
  <ItemGroup><Compile Include="$includes" /></ItemGroup>
</Project>
CSPROJ

echo "== dotnet publish (Native AOT)" >&2
rid_args=(); [ -z "$rid" ] || rid_args=(-r "$rid")
dotnet publish "$work/$name.csproj" -c Release "${rid_args[@]}" -o "$out_dir" --nologo -v quiet
echo "$out_dir/$name"
