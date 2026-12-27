---
id: DOC-006
title: Libraries for the stock compiler, on C# and Native AOT
summary: Why dafny-plus is a set of libraries and not a changed Dafny, why C# and not Rust, and why programs are compiled with .NET Native AOT
type: decision
status: current
updated: 2026-12-27
verified: 2026-12-27 b0ad005
covers: [scripts/dafny-native.sh, scripts/setup.sh]
related: [DOC-004]
supersedes:
superseded_by:
---

# Libraries for the stock compiler, on C# and Native AOT

Dafny can compile to several languages, and its own library had no standard input, HTTP or databases on any of them. Decided on 2026-12-26.

## Choice

- **Libraries only.** The Dafny compiler and its library stay as they are, at version 4.11.0.
- **C# first.** It is the best supported backend, and .NET already has files, TLS, an HTTP server and database drivers. Each feature is
  a few lines of C#.
- **Native AOT** makes one executable that needs no .NET, which was the main reason to want Rust.

## Rejected

- **The Rust backend.** At the time, the compiler crashed when translating its standard library to Rust, and appending to a sequence in a loop overflowed the
  stack. The details are in [PLAN.md, section 6](../../PLAN.md#6-optional-later-track--rust-backend).
- **A changed Dafny.** Everybody would have to install it, and it would have to follow every release.

## Consequences

- A library built with one Dafny version does not load in another, so a release belongs to one version.
- Speed is a matter of how the code is written. In a loop, appending to a sequence and cutting slices are slow; the skill [dafny-proofs](../../.claude/skills/dafny-proofs/SKILL.md) says what to do instead.
