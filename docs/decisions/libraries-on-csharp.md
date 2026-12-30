---
id: DOC-006
title: Libraries for the stock compiler, on C# and Native AOT
summary: Why dafny-plus is a set of libraries and not a changed Dafny, why C# and not Rust, and why programs are compiled with .NET Native AOT
type: decision
status: current
updated: 2026-12-28
verified: 2026-12-30 5dc0557
covers: [tools/dafny-plus, scripts/setup.sh]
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
- **Another language for what has to be fast,** such as Rust or C behind an extern. Looked at on 2026-12-28: the time went into how Dafny's C# handles sequences,
  into copies between them and .NET, and into the layers around SQLite. All of that could be repaired in C#, which is as fast there, and every program would
  have needed a second toolchain and a second set of trusted code.
- **A changed Dafny.** Everybody would have to install it, and it would have to follow every release.

## Consequences

- A library built with one Dafny version does not load in another, so a release belongs to one version.
- Dafny's runtime is part of the C# file that it writes. So `dafny-plus build` can put a faster class for sequences there without a changed Dafny; it has to be looked at
  again for each new Dafny version.
- Speed is a matter of how the code is written. In a loop, appending to a sequence and cutting slices are slow; the skill [dafny-proofs](../../.claude/skills/dafny-proofs/SKILL.md) says what to do instead.
