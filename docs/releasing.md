---
id: DOC-002
title: Releasing
summary: Steps for a release to the Lemmata registry: which Dafny version, version numbers, scripts/release.sh, publishing by hand, and what was never tried
type: runbook
status: current
updated: 2026-12-27
verified: 2026-12-27 5ced7f4
covers: [scripts/release.sh, packages/lem-workspace.toml]
related: [DOC-003, DOC-006]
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
2. `CHANGELOG.md`: give *Unreleased* its version and date.
3. Measure on an idle machine and add a section to [benchmarks.md](benchmarks.md): `scripts/bench.py`. More than a fifth slower
   than the release before, on the same machine, needs an explanation.
4. ```bash
   scripts/release.sh
   ```
   checks everything from nothing and leaves in `dist/` what will be published.
5. Look at the list of files in `dist/packages/*.zip`: sources, `.md` and `*Externs.cs`, no tests and nothing built.
6. Sign in and publish, packages first (in the order of their dependencies, `lem` does that), then the templates, from
   `dist/templates/program` and `dist/templates/service`:
   ```bash
   lem login && cd packages && lem publish
   ```
7. Try it as a stranger would, without this checkout: `lem new plus-service`, `lem build`, `lem test`.
8. ```bash
   git tag v0.1.0 && git push origin v0.1.0
   ```

Not tried so far: steps 6 and 7, the name `plus-*` in the registry, and `lem publish` with Dafny 4.11 (`lem` 0.1.29 bundles 4.10).
