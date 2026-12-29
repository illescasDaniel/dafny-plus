---
id: DOC-008
title: Our own JSON, UTF-8 and number parsers
summary: Why plus-core does not use Std.JSON, what that gained in speed (0.5 s instead of 8.4 s), how loops are proved equal to definitions, and the limits against hostile input
type: decision
status: current
updated: 2026-12-29
verified: 2026-12-29 1afbc70
covers: [packages/plus-core/src/Json.dfy, packages/plus-core/src/Utf8.dfy, packages/plus-core/src/Parse.dfy, packages/plus-core/src/Schema.dfy]
related: [DOC-005]
supersedes:
superseded_by:
---

# Our own JSON, UTF-8 and number parsers

Dafny comes with `Std.JSON`. In `examples/jsonl-filter`, with 100,000 lines and some 6 MB, it took 8.4 s, of which 7.3 s went into turning its parse
tree into values.

## Choice

- **A parser over positions in the text,** with loops that are proved equal to the short recursive definitions. The same work takes 0.5 s.
- **Exact numbers:** `Number(mantissa, exponent)`, never floating point, so that nothing changes when it is written and read.
- **Limits:** 512 levels, 1000 digits. A short text such as `1e1000000000` must not become a number of hundreds of megabytes.
- **`Plus.Schema` on top:** one value that reads, checks, writes and documents a datatype.

## Rejected

- **`Std.JSON`** is right, but too slow for a filter or a server.
- **.NET's JSON through an extern** would be faster still, but then "reads back what it writes" would be trusted and not proved.

## Consequences

- The definitions are easy to read and the `by method` loops are fast, but the proof that they agree is work: most of the package.
- Appending to a sequence for each element was the common cause of slowness. `wc` went from 17.7 s to 1.3 s for 10.8 MB without it, and later to
  0.3 s with buffers and positions of 32 bits, and to [0.12 s](../benchmarks.md) with what `dafny-plus build` does.
- That is as long as the `wc` of the system takes, which is C but does not check the text. A program in C# needs less than half of it.
