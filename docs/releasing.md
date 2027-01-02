---
id: DOC-002
title: Releasing
summary: Steps for a release on GitHub and to the Lemmata registry: which Dafny version, version numbers, scripts/release.sh, the packages and the dafny-plus tool, publishing by hand, and what was never tried
type: runbook
status: current
updated: 2027-01-02
verified: 2027-01-01 a387738
covers: [scripts/release.sh, scripts/flaky.sh, scripts/pack-tool.sh, scripts/pack-linux.sh, .github/workflows/release.yml, packages/lem-workspace.toml]
related: [DOC-003, DOC-006, DOC-013]
supersedes:
superseded_by:
---

# Releasing

[Releases on GitHub](https://github.com/illescasDaniel/dafny-plus/releases) have two files: an archive with the packages, the templates and the built tool, and the tool for .NET. Nothing is in a
registry so far. That needs an account in the Lemmata registry and cannot be undone, so a person does it, not a script.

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
   It is `dafny-plus verify --seeds 5` for each package, and gives the solver only the files that a package needs. `lem build` gives it whole packages, so try a repaired proof with that too. Each run needs up to 4 GB: two at a time in 16 GB, not four.
3. Each `.md` of a package that changed gets a second reader, who did not write it: every sentence that promises something is held against an `ensures` or a test. Where there is neither, the sentence goes or the test comes. Whoever writes both believes their own summary.
4. When plus-desktop or `Plus.Process` changed: try a program with them as a stranger would (skill [blackbox-qa](../.claude/skills/blackbox-qa/SKILL.md)), with another program that is slow, with a slow network, and with a window that is closed while
   both go on. What that finds becomes a test.
5. `CHANGELOG.md`: give *Unreleased* its version and date.
6. Measure on an idle machine and add a section to [benchmarks.md](benchmarks.md): `scripts/bench.py`. More than a fifth slower
   than the release before, on the same machine, needs an explanation.
7. ```bash
   scripts/release.sh
   ```
   checks everything from nothing and leaves in `dist/` what will be published.
8. Look at the list of files in `dist/packages/*.zip`: sources, `.md` and `*Externs.cs`, no tests and nothing built.
9. *Actions → Release → Run workflow*, on `main`. It waits for the checks of the commit, so do not merge anything else before it is done. Then it packs the same files again, tries both in a new project, and makes the release and its tag `v` and the version.
   It refuses a version that is already there, one without a section in `CHANGELOG.md`, and a commit with a check that failed. The text is `.github/release-notes.md`.
10. Sign in and publish, packages first (in the order of their dependencies, `lem` does that), then the templates, from
    each folder of `dist/templates`:
    ```bash
    lem login && cd packages && lem publish
    ```
11. The [dafny-plus](../tools/README.md) tool goes to [NuGet](https://www.nuget.org), with an account there and a key that may only push `dafny-plus`. A version cannot be
    replaced later, only hidden:
    ```bash
    dotnet nuget push dist/tools/dafny-plus.*.nupkg --source https://api.nuget.org/v3/index.json --api-key KEY
    ```
12. Try it as a stranger would, without this checkout: `lem new plus-service`, `lem build`, `lem test`. Then in the same project:
    ```bash
    dotnet tool restore && dotnet dafny-plus verify && dotnet dafny-plus build
    ```

The version of the tool is in `tools/dafny-plus/lemmata.toml`: the same as that of the packages, because it writes calls of them. The templates in `dist/` name it in `.config/dotnet-tools.json`.

`lem login` needs GitHub's device sign-in, which the network of a cloud session refuses: do that on your own computer.

Not tried so far: steps 10 to 12, whether the name `dafny-plus` is free on NuGet, whether `lem` publishes the folder `.config` of a template, the name `plus-*` in the registry, and `lem publish` with Dafny 4.11 (`lem` 0.1.29 bundles 4.10).
