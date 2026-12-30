---
id: DOC-008
title: Our own JSON, UTF-8 and number parsers
summary: Why plus-core does not use Std.JSON, what that gained in speed (0.5 s instead of 8.4 s), how loops are proved equal to definitions, how bytes are read without their text, and the limits against hostile input
type: decision
status: current
updated: 2026-12-30
verified: 2026-12-30 5dc0557
covers: [packages/plus-core/src/Json.dfy, packages/plus-core/src/JsonBytes.dfy, packages/plus-core/src/Utf8.dfy, packages/plus-core/src/Parse.dfy, packages/plus-core/src/Schema.dfy]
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

## From bytes to values

The body of a request is bytes. Decoding them, parsing the text and reading the tree with a schema took 1.4 to 1.7 ms for 50 KB (1000 objects
of a number, a text and a decimal), a quarter of it in the garbage collector: the text of 50 KB is two arrays of 200 KB, and .NET collects whenever arrays of that size are made.

- **`JsonBytes.Parse` and `Schema.OfBytes` are defined as that old way,** `Utf8.Decode` and then `Json.Parse` or `Schema.OfText`. So every value, every
  error and its place stay what they were, and nothing had to be specified again. Their loops read the bytes.
- **The text is never made, but the proofs are about it.** `Utf8.Aligned(bytes, i, text, k)` says that byte `i` is where character `k` begins. Each loop of
  `JsonBytes` returns what the function of `Json` with its name returns for the text, so the lemmas of `Json` are used and not proved again.
- **Every schema has a scanner:** a function from a place in the bytes to the value there, proved to be `read` of the JSON at that place
  (`Schema.Faithful`). An object reads its fields in the order of its schema, in one pass (`Schema.Walks`), and passes over fields that the schema
  does not know.
- **What a loop does not read is read the old way** (`ScanTree`, and `SlowTree` for JSON with an error): fields in another order, values of schemas
  without a scanner. So a loop needs no proof that it reads everything, only that what it reads is right, and an error is never a guess.

The same 50 KB now take 0.5 to 0.6 ms as a typed value: 2.6 to 2.8 times as fast, and 2.7 times with a text outside ASCII in every object. As a tree
(`JsonBytes.Parse`) they take 0.7 to 0.8 ms, where decoding and parsing took 0.9 to 1.0 ms. With one more field in every object, which the schema does
not know, it is 0.8 ms where it was 1.9 ms; with the fields of every object in another order it is what it was, or up to a tenth more. (Natively,
each way in its own process, in turns; medians of 27 rounds; on a machine that was busy with other work, so the times move, and the ratios less.)
What a value costs beyond its JSON is unchanged: an object with a time in it spends more in `Date.ParseUnix` than in reading its bytes.

Tried and dropped: finding first where the value of each field begins, and then reading the fields in the order of the schema. It reads objects with
fields in any order without their tree, but every byte two or three times: 1.1 ms. And a proof that the loops read all JSON, in place of reading the
rest the old way: much more to prove, for the same speed.

## Rejected

- **`Std.JSON`** is right, but too slow for a filter or a server.
- **.NET's JSON through an extern** would be faster still, but then "reads back what it writes" would be trusted and not proved.

## Consequences

- The definitions are easy to read and the `by method` loops are fast, but the proof that they agree is work: most of the package.
- Appending to a sequence for each element was the common cause of slowness. `wc` went from 17.7 s to 1.3 s for 10.8 MB without it, and later to
  0.3 s with buffers and positions of 32 bits, and to [0.12 s](../benchmarks.md) with what `dafny-plus build` does.
- That is as long as the `wc` of the system takes, which is C but does not check the text. A program in C# needs less than half of it.
