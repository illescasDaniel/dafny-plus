#!/usr/bin/env bash
# Packs tools/derive as a .NET tool: one small file, for every system with .NET 8 or later. Uploads nothing.
#   scripts/pack-tool.sh FOLDER          writes FOLDER/dafny-plus-derive.VERSION.nupkg
#   scripts/pack-tool.sh --try FOLDER    also installs it from there into a new project, and uses it
# Projects then have `dotnet derive src`, without a checkout of this repository: see docs/releasing.md.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
try=""; [ "${1:-}" != --try ] || { try=yes; shift; }
[ $# = 1 ] || { sed -n '3,4p' "$0" >&2; exit 2; }
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v lem >/dev/null || source "$env_file"
mkdir -p "$1"; out="$(cd "$1" && pwd)"
version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$root/tools/derive/lemmata.toml")"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT

# Proved by scripts/check.sh proofs, from the same sources.
"${LEM_DAFNY:-dafny}" translate cs --include-runtime --no-verify --allow-warnings --standard-libraries --unicode-char \
  --output "$work/derive" "$root"/packages/plus-{core,sys}/src/*.dfy "$root"/tools/derive/src/*.dfy > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
cp "$root"/packages/plus-sys/src/*{Externs,Interop}.cs "$root/tools/README.md" "$work/"
cat > "$work/derive.csproj" <<CSPROJ
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net8.0</TargetFramework>
    <RollForward>Major</RollForward>
    <AssemblyName>derive</AssemblyName>
    <Nullable>disable</Nullable>
    <TreatWarningsAsErrors>false</TreatWarningsAsErrors>
    <InvariantGlobalization>true</InvariantGlobalization>
    <DebugType>none</DebugType>
    <PackAsTool>true</PackAsTool>
    <ToolCommandName>derive</ToolCommandName>
    <PackageId>dafny-plus-derive</PackageId>
    <Version>$version</Version>
    <Authors>dafny-plus</Authors>
    <Description>Writes the JSON schemas and database tables of annotated Dafny datatypes, for the Plus.* packages.</Description>
    <PackageLicenseExpression>MIT</PackageLicenseExpression>
    <PackageProjectUrl>https://github.com/illescasDaniel/dafny-plus</PackageProjectUrl>
    <PackageReadmeFile>README.md</PackageReadmeFile>
  </PropertyGroup>
  <ItemGroup><None Include="README.md" Pack="true" PackagePath="/" /></ItemGroup>
</Project>
CSPROJ
echo '<Project />' | tee "$work/Directory.Build.props" > "$work/Directory.Build.targets"
unset DirectoryBuildPropsPath
dotnet pack "$work/derive.csproj" -c Release -o "$out" --nologo -v quiet > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
echo "$out/dafny-plus-derive.$version.nupkg"

if [ -n "$try" ]; then
  made="$work/a project"; mkdir -p "$made/src"; cp "$root/templates/service/src/Model.dfy" "$made/src/"
  # Not the caches of this machine: they may have another build of this version.
  export NUGET_PACKAGES="$work/nuget" DOTNET_CLI_HOME="$work/home" DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
  cd "$made"
  printf '<configuration><packageSources><clear /><add key="here" value="%s" /></packageSources></configuration>\n' "$out" > nuget.config
  { dotnet new tool-manifest && dotnet tool install dafny-plus-derive --version "$version"; } > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
  dotnet derive src
  cmp src/Model.derived.dfy "$root/templates/service/src/Model.derived.dfy" && dotnet derive --check src
  echo "ok: installed, and it writes the same"
fi
