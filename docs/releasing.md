---
id: DOC-002
title: Releasing
summary: Steps for a release to the Lemmata registry: which Dafny version, version numbers, scripts/release.sh, the packages and the dafny-plus tool, publishing by hand, and what was never tried
type: runbook
status: current
updated: 2026-12-29
verified: 2026-12-29 1afbc70
covers: [scripts/release.sh, scripts/flaky.sh, scripts/pack-tool.sh, packages/lem-workspace.toml]
related: [DOC-003, DOC-006, DOC-013]
supersedes:
superseded_by:
---

# Releasing

Nothing has been published so far. Publishing needs an account in the Lemmata registry and cannot be undone, so a person
does that, not a script.

## Which Dafny

A `.doo` file loads only in the Dafny that made it, so **a release belongs to one Dafny version**. For consumers with
another version, `lem` falls back to the sources, and proves them again.

- `[toolchain] dafny` in every `lemmata.toml` says which versions are supported, `DAFNY_VERSION` in `scripts/setup.sh`
  which one is used here and in CI.
- For a new Dafny version: change both, run `scripts/check.sh --full`, look at the notes on externs in PLAN.md
  section 2.5, and release a new version of every package, even when no source changed.

## Versions

One number for all packages; they are tested only together. `lem publish` compares with the version before and decides
whether a change breaks consumers: it proves that the old contracts still follow. A weaker `ensures` or a stronger
`requires` is a breaking change, and so is a new constructor in an exported datatype.

## Steps

1. Everything is on `main` and CI is green, also the weekly full run (start it by hand: *Actions → Full check*).
2. No proof passes only by luck, or it fails for the first person who installs the package. This proves everything five times, each time with other random numbers:
   ```bash
   scripts/flaky.sh
   ```
3. `CHANGELOG.md`: give *Unreleased* its version and date.
4. Measure on an idle machine and add a section to [benchmarks.md](benchmarks.md): `scripts/bench.py`. More than a fifth slower
   than the release before, on the same machine, needs an explanation.
5. ```bash
   scripts/release.sh
   ```
   checks everything from nothing and leaves in `dist/` what will be published.
6. Look at the list of files in `dist/packages/*.zip`: sources, `.md` and `*Externs.cs`, no tests and nothing built.
7. Sign in and publish, packages first (in the order of their dependencies, `lem` does that), then the templates, from
   `dist/templates/program` and `dist/templates/service`:
   ```bash
   lem login && cd packages && lem publish
   ```
8. The [dafny-plus](../tools/README.md) tool goes to [NuGet](https://www.nuget.org), with an account there and a key that may only push `dafny-plus`. A version cannot be
   replaced later, only hidden:
   ```bash
   dotnet nuget push dist/tools/dafny-plus.*.nupkg --source https://api.nuget.org/v3/index.json --api-key KEY
   ```
9. Try it as a stranger would, without this checkout: `lem new plus-service`, `lem build`, `lem test`. Then in the same project:
   ```bash
   dotnet tool restore && dotnet dafny-plus verify && dotnet dafny-plus build
   ```
10. ```bash
   git tag v0.1.0 && git push origin v0.1.0
   ```

Its version is in `tools/dafny-plus/lemmata.toml`: the same as that of the packages, because it writes calls of them. The templates in `dist/` name it in `.config/dotnet-tools.json`.

Not tried so far: steps 7 to 9, whether the name `dafny-plus` is free on NuGet, whether `lem` publishes the folder `.config` of a template, the name `plus-*` in the registry, and `lem publish` with Dafny 4.11 (`lem` 0.1.29 bundles 4.10).
