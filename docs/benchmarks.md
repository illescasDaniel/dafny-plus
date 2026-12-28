---
id: DOC-003
title: Benchmarks
summary: Measured times, memory and requests per second of the example programs, next to C#, Go, Node and Python; times of single functions; and which numbers can be compared
type: reference
status: current
updated: 2026-12-28
verified: 2026-12-27 5ced7f4
covers: [scripts/bench.py, benchmarks/**]
related: []
supersedes:
superseded_by:
---

# Benchmarks

`scripts/bench.py` measures the example programs, `benchmarks/compare.py` the same programs in other languages, and
`benchmarks/functions` every function on growing input. One section for each release or large change, the newest first. Only numbers from the same machine can be compared, and only an idle machine gives numbers worth comparing: these
programs share theirs with the load generator.

For orientation: the `wc` of GNU takes 0.13 s for a similar file, and decodes nothing. What makes Dafny code slow, and what
to do about it, is in the skill [dafny-proofs](../.claude/skills/dafny-proofs/SKILL.md).

## 2026-12-28: after the work on speed

**In a shared cloud container, with nothing else running.** The numbers of the same program differ by some 10 % from run to run, and those of servers by up to 25 %.

2026-12-28, commit dd6d30e, 4 cores (Intel(R) Xeon(R) Processor @ 2.80GHz), load before: 0.1

| Program | Fastest | Slowest | Memory |
|---|---|---|---|
| `wc` of nothing (start and end) | 3 ms | 5 ms | 20 MB |
| `wc`, 10 MB of text | 292 ms | 349 ms | 118 MB |
| `jsonl-filter`, 100,000 lines, 8 MB | 288 ms | 298 ms | 21 MB |
| `csv2json`, 100,000 rows, 4 MB | 292 ms | 300 ms | 52 MB |
| `sha256`, 100 MB | 275 ms | 286 ms | 20 MB |

| Server, 64 connections, `wrk` on the same machine | Requests/s | 99% within |
|---|---|---|
| `http-notes`: read a note | 107,479 | 2.47ms |
| `tasks-server`, SQLite: one task, with the check of the token | 13,130 | 11.68ms |
| `tasks-server`, SQLite: a page of 20 of 1000 tasks | 3,447 | 36.62ms |
| `tasks-server`, SQLite: one task, as a tool of `/mcp` | 11,365 | 12.81ms |
| `tasks-server`, SQLite: add a task (one transaction each) | 3,713 | 27.77ms |

Before the work, at commit 2c4fa92 in the same container, `wc` took 2071 ms and 314 MB, `jsonl-filter` 1136 ms, `csv2json` 1767 ms and 139 MB; `tasks-server`
answered 3,831 requests for one task each second, 813 for a page, and added 888 tasks, the slowest 1 % in more than 1.5 s. Part of the difference is the container: the
Node programs, which did not change, were 1.2 times as fast the second time, and the Python service 1.3 to 1.5 times.

### Next to other languages

The same four jobs, each written the way people write that language: [what they do, and what is not even about it](../benchmarks/README.md).

2026-12-28, commit dd6d30e, 4 cores (Intel(R) Xeon(R) Processor @ 2.80GHz), load before: 1.3

| Program | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| words of 10 MB of text | 286 ms, 118 MB | 63 ms, 39 MB | 514 ms, 108 MB | 356 ms, 221 MB | 166 ms, 135 MB |
| filter 100,000 lines of JSON, 8 MB | 280 ms, 24 MB | 105 ms, 29 MB | 288 ms, 31 MB | 144 ms, 55 MB | 241 ms, 31 MB |
| CSV to JSON, 100,000 rows, 4 MB | 292 ms, 52 MB | 92 ms, 41 MB | 149 ms, 36 MB | 295 ms, 102 MB | 431 ms, 38 MB |

| 64 connections, 99% within | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| one note | 35,015/s, 5.68ms | 84,384/s, 4.11ms | 49,444/s, 12.07ms | 58,670/s, 10.79ms | 11,704/s, 12.90ms |
| 20 notes | 9,365/s, 17.90ms | 52,425/s, 4.41ms | 18,613/s, 21.39ms | 26,954/s, 8.28ms | 6,515/s, 55.33ms |
| add a note | 5,911/s, 21.44ms | 22,293/s, 7.29ms | 15,103/s, 42.98ms | 15,539/s, 27.72ms | 9,109/s, 18.35ms |

- **Programs** are in the range of Go, Node and Python: each of these is faster at one or two of the three jobs. C# is 2.7 to 4.5 times as fast as
  Dafny: it works on bytes and changes its data, while Dafny works on sequences of characters that never change.
- **The service** reads 1.4 to 3 times as fast as FastAPI, and is slower than Go, Fastify and C#. **In adding it is the slowest of the five.** It
  writes a line to its log for each request and checks more, which the others do not; how much that costs is not measured.

### Functions

`benchmarks/functions`, on its largest input. The time is for one unit; the median of three runs, with the old code (2c4fa92) and the new one in turns, both with `DOTNET_gcConcurrent=0`.

| Function | For each | Before | After | Times as fast |
|---|---|---|---|---|
| `Utf8.Encode` | character | 29.4 ns | 7.6 ns | 3.9 |
| `Utf8.Decode` | character | 28.6 ns | 7.4 ns | 3.9 |
| `Text.Split` | character | 46.0 ns | 17.4 ns | 2.6 |
| `Csv.Parse`, 5 columns | field | 298 ns | 227 ns | 1.3 |
| `Csv.Parse`, one row | field | 349 ns | 131 ns | 2.7 |
| `Csv.Write`, 5 columns | field | 322 ns | 187 ns | 1.7 |
| `Json.Parse`, objects | value | 6,289 ns | 3,138 ns | 2.0 |
| `Json.Parse`, numbers | value | 1,659 ns | 144 ns | 11.5 |
| `Json.Parse`, one string | character | 9.6 ns | 10.2 ns | 0.9 |
| `Json.Parse`, texts with line breaks | value | 928 ns | 333 ns | 2.8 |
| `Json.Write`, objects | value | 28,376 ns | 1,689 ns | 16.8 |
| `Json.Write`, numbers | value | 2,512 ns | 72.2 ns | 34.8 |
| `Json.Write`, one string | character | 10.1 ns | 11.7 ns | 0.9 |
| `Schema.OfText`, items | value | 33,145 ns | 7,329 ns | 4.5 |
| `Schema.ToText`, items | value | 61,158 ns | 4,270 ns | 14.3 |
| `Rows.Read`, items | value | 28,086 ns | 8,025 ns | 3.5 |
| `Url.PercentDecode` | character | 145 ns | 23.8 ns | 6.1 |
| `Hex.OfBytes` | byte | 148 ns | 10.4 ns | 14.2 |
| `Date.FormatUnix` | time | 14,574 ns | 962 ns | 15.1 |
| `Sort.Sorted`, texts | text | 3,644 ns | 2,598 ns | 1.4 |
| `Format.Nat`, one long number | digit | 696 ns | 719 ns | 1.0 |
| `Router.Dispatch`, the last route | route | 1,122 ns | 635 ns | 1.8 |
| `Tables.SelectStatement`, as text | query | 17,828 ns | 9,124 ns | 2.0 |
| `Db.ReadRows` | row | 1,469 ns | 1,528 ns | 1.0 |

Of the 65 cases, no time grows with the square of the input any more, except that of a number with thousands of digits (`Format.Nat`, `Parse.Nat`). JSON with one long
text is a little slower than it was.

### Garbage collection beside the program

.NET can collect garbage while the program runs. `dafny-plus build` turns that on for servers only. Measured by hand, twice each:

| | On | Off |
|---|---|---|
| `http-notes` with 200 MB in memory, one request in ten adds a note | 85,373 and 88,992/s, 99 % within 12 and 5 ms | 88,630 and 91,411/s, 22 and 37 ms |
| service, pages of 100 notes | 1,377 and 1,357/s, 130 and 112 ms | 1,428 and 1,476/s, 104 and 72 ms |
| `Json.Parse` of 4,000 objects, one thread | 7.1 and 6.5 µs for each | 2.8 and 3.0 µs |

## Before the first release

**In a shared cloud container, right after other work, once.** Orders of magnitude, no reference for later releases.

2026-12-27, commit 77aa206, 4 cores (Intel(R) Xeon(R) Processor @ 2.10GHz), load before: 6.0

| Program | Fastest | Slowest | Memory |
|---|---|---|---|
| `wc` of nothing (start and end) | 3 ms | 3 ms | 20 MB |
| `wc`, 10 MB of text | 1392 ms | 1595 ms | 314 MB |
| `jsonl-filter`, 100,000 lines, 8 MB | 869 ms | 1275 ms | 135 MB |
| `csv2json`, 100,000 rows, 4 MB | 1468 ms | 1610 ms | 246 MB |
| `sha256`, 100 MB | 72 ms | 148 ms | 20 MB |

| Server, 64 connections, `wrk` on the same machine | Requests/s | 99% within |
|---|---|---|
| `http-notes`: read a note | 78,094 | 2.33ms |
| `tasks-server`, SQLite: one task, with the check of the token | 8,779 | 51.31ms |
| `tasks-server`, SQLite: a page of 20 of 1000 tasks | 1,597 | 287.17ms |
| `tasks-server`, SQLite: one task, as a tool of `/mcp` | 5,273 | 107.34ms |
| `tasks-server`, SQLite: add a task (one transaction each) | 1,055 | 1.35s |
