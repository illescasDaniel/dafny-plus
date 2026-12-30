#!/usr/bin/env bash
# Packs tools/dafny-plus as a .NET tool: one small file, for every system with .NET 8 or later. Uploads nothing.
#   scripts/pack-tool.sh FOLDER             writes FOLDER/dafny-plus.VERSION.nupkg
#   scripts/pack-tool.sh --try FOLDER       also installs it from there into a new project, and uses it
#   scripts/pack-tool.sh --program FOLDER   writes no package, but the program: FOLDER/dafny-plus.dll, for scripts/dafny-plus.sh
# Projects then have `dotnet dafny-plus build`, without a checkout of this repository: see docs/releasing.md.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mode=""; case "${1:-}" in --try|--program) mode="$1"; shift ;; esac
[ $# = 1 ] || { sed -n '3,5p' "$0" >&2; exit 2; }
env_file="${DAFNY_PLUS_TOOLS:-$HOME/.cache/dafny-plus/tools}/env.sh"
# shellcheck disable=SC1090
command -v "${LEM_DAFNY:-dafny}" >/dev/null || source "$env_file"
mkdir -p "$1"; out="$(cd "$1" && pwd)"
version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$root/tools/dafny-plus/lemmata.toml")"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT

# Proved by scripts/check.sh proofs, from the same sources.
"${LEM_DAFNY:-dafny}" translate cs --include-runtime --no-verify --allow-warnings --standard-libraries --unicode-char \
  --output "$work/dafny-plus" "$root"/packages/plus-{core,sys}/src/*.dfy "$root"/tools/dafny-plus/src/*.dfy > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
cp "$root"/packages/plus-sys/src/*{Externs,Interop}.cs "$root"/tools/dafny-plus/src/*Externs.cs "$root/tools/README.md" "$root/tools/dafny-plus/runtime/Sequences.cs" "$work/"
cat > "$work/dafny-plus.csproj" <<CSPROJ
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net8.0</TargetFramework>
    <RollForward>Major</RollForward>
    <AssemblyName>dafny-plus</AssemblyName>
    <Nullable>disable</Nullable>
    <TreatWarningsAsErrors>false</TreatWarningsAsErrors>
    <InvariantGlobalization>true</InvariantGlobalization>
    <TieredPGO>false</TieredPGO>
    <DebugType>none</DebugType>
    <PackAsTool>true</PackAsTool>
    <ToolCommandName>dafny-plus</ToolCommandName>
    <PackageId>dafny-plus</PackageId>
    <Version>$version</Version>
    <Authors>dafny-plus</Authors>
    <Description>For Dafny projects that use the Plus.* packages: writes JSON schemas and database tables from datatypes, proves, tests, and builds one native executable.</Description>
    <PackageLicenseExpression>MIT</PackageLicenseExpression>
    <PackageProjectUrl>https://github.com/illescasDaniel/dafny-plus</PackageProjectUrl>
    <PackageReadmeFile>README.md</PackageReadmeFile>
  </PropertyGroup>
  <ItemGroup>
    <None Include="README.md" Pack="true" PackagePath="/" />
    <Compile Remove="Sequences.cs" />
    <None Include="Sequences.cs" CopyToPublishDirectory="PreserveNewest" />
  </ItemGroup>
</Project>
CSPROJ
echo '<Project />' | tee "$work/Directory.Build.props" > "$work/Directory.Build.targets"
unset DirectoryBuildPropsPath
if [ "$mode" = --program ]; then
  dotnet publish "$work/dafny-plus.csproj" -c Release -o "$out" --nologo -v quiet > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
  exit
fi
dotnet pack "$work/dafny-plus.csproj" -c Release -o "$out" --nologo -v quiet > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
echo "$out/dafny-plus.$version.nupkg"

if [ -n "$mode" ]; then
  made="$work/a project"; "$root/scripts/new-project.sh" program "$made" sums > /dev/null
  cp "$root/templates/service/src/Model.dfy" "$work/"
  (
    # Not the caches of this machine: they may have another build of this version.
    export NUGET_PACKAGES="$work/nuget" DOTNET_CLI_HOME="$work/home" DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
    cd "$made"
    printf '<configuration><packageSources><clear /><add key="here" value="%s" /></packageSources></configuration>\n' "$out" > nuget.config
    { dotnet new tool-manifest && dotnet tool install dafny-plus --version "$version"; } > "$work/log" 2>&1 || { cat "$work/log" >&2; exit 1; }
    dotnet dafny-plus derive "$work"/Model.dfy
    cmp "$work/Model.derived.dfy" "$root/templates/service/src/Model.derived.dfy"
    dotnet dafny-plus test | grep PASSED
  )
  echo "ok: installed, derives the same, and tests a project"
fi
