---
id: DOC-003
title: Benchmarks
summary: Measured times, memory and requests per second of the example programs, next to C#, Go, Node and Python; windows next to Wails, Tauri, Electron and pywebview; pages next to React, Svelte, Vue, Preact and Solid; regular expressions, TOML, YAML, XML, HTML and Markdown next to other libraries; mail, tokens and jobs, and Redis, MongoDB and S3, next to Node and Python; times of single functions; and which numbers can be compared
type: reference
status: current
updated: 2027-01-01
verified: 2027-01-01 12793ae
covers: [scripts/bench.py, benchmarks/**]
related: []
supersedes:
superseded_by:
---

# Benchmarks

`scripts/bench.py` measures the example programs, `benchmarks/compare.py` the same programs in other languages, and
`benchmarks/functions` every function on growing input, `benchmarks/desktop` windows, `benchmarks/web` pages, and
`benchmarks/formats` regular expressions, TOML, YAML, XML, HTML and Markdown, `benchmarks/services` mail, tokens and jobs, and `benchmarks/connectors` Redis, MongoDB and S3. One section for each release or large change, the newest first. Only numbers from the same machine can be compared, and only an idle machine gives numbers worth comparing: these
programs share theirs with the load generator.

For orientation: the `wc` of GNU takes 0.13 s for a similar file, and decodes nothing. What makes Dafny code slow, and what
to do about it, is in the skill [dafny-proofs](../.claude/skills/dafny-proofs/SKILL.md).

## Redis, MongoDB and S3

2026-12-31, `benchmarks/connectors/compare.py` (about two minutes): the best of three, with the servers on the same machine: Redis 7.0, MongoDB 8.0 as a replica set of one, and MinIO.

| ms, Redis | 5,000 SET and GET, one after the other | 40,000 of each by 16 at once | 100,000 SET in one journey |
|---|---|---|---|
| plus-redis | 555 | 906 | 80 |
| Node, ioredis | 410 | 503 | 336 |
| Python, redis-py | 647 | 11,818 | 588 |

Nearly all of the time for one call is the way to the server and back. With many at once Node is faster, since it has one thread and sends the commands of all in one piece; here each caller has a connection, and nobody waits for
the large answer of another. The usual library of .NET took 113 µs for each call, one after the other; this takes 55.

| ms, MongoDB | 100,000 documents in | all of them out | 5,000 by their id |
|---|---|---|---|
| plus-mongo | 722 | 389 | 1,101 |
| Node, mongodb | 466 | 322 | 1,198 |
| Python, PyMongo | 458 | 116 | 751 |

This is the driver for .NET, which alone takes 530 to 820 ms for the first number and nearly all of the last one. Node and Python make their objects as the document says; here each is read with the schema of the program, and what does not fit is an error. The part of PyMongo that does this
is C.

| ms, S3 | 300 PUT and GET of 10 kB | 1,600 of each by 16 at once | a file of 100 MB there | and back |
|---|---|---|---|---|
| plus-s3 | 973 | 1,218 | 379 | 120 |
| Node, @aws-sdk/client-s3 | 1,412 | 2,065 | 279 | 239 |
| Python, boto3 | 1,653 | 6,619 | 158 | 198 |

A large file goes there in one piece, and is read once more before that: its hash is part of what is signed, so the service refuses a file that changed on its way. boto3 sends it in parts, ten at a time.

`Parallel.Map` with work that keeps four cores busy takes about a third of the time.

## Mail, tokens and jobs

2026-12-31, `benchmarks/services/compare.py` (about two minutes): the best of three, on the machine of the other sections, with all servers on it.

| µs for one token | HS256 check | sign | ES256 check | sign | RS256 (3072 bits) check | sign |
|---|---|---|---|---|---|---|
| plus-crypto | 10.1 | 4.9 | 69.3 | 83.6 | 48.6 | 790 |
| Node, jsonwebtoken | 4.7 | 3.6 | 67.1 | 27.0 | 41.0 | 743 |
| Python, PyJWT | 27.3 | 12.8 | 82.6 | 28.5 | 67.3 | 755 |

Most of the time for keys with two halves is OpenSSL, in all three. Signing with ES256 takes three times as long here because `Sign` also looks whether the public half accepts what it made, which its contract says.
The key is read once and kept: before that, a check took 184 µs with ES256 and 140 with RS256.

| ms, to a server that keeps nothing | 500 messages | one with 10 MB |
|---|---|---|
| plus-mail | 177 | 457 |
| Node, nodemailer | 674 | 45 |
| Python, smtplib | 1,253 | 325 |

A message has a text, HTML and a file of 1 kB, and all go over one connection. For the large file every line is a value of Dafny, of which it is proved that a server takes it; Node encodes the bytes in one go.

### Jobs

| Jobs in a second that do nothing | 1 at once | 4 | 16 |
|---|---|---|---|
| plus-db, SQLite | 108,695 | 120,481 | 79,365 |
| plus-db, PostgreSQL | 43,383 | 45,662 | 38,535 |
| graphile-worker, PostgreSQL | 2,451 | 5,103 | 6,043 |
| pg-boss, PostgreSQL, batches of 1, 100, 500 | 472 | 17,607 | 28,091 |
| plus-db, MySQL | 22,222 | 24,242 | 24,420 |

One thread takes jobs from the database and writes down what became of them, as many at a time as are done in 20 ms. The first design asked the database twice for each job, as many do, and did 450 in a second on PostgreSQL. Only jobs that are quick gain from
this: one that sends a mail takes as long as the mail. The price is that a program that is killed has begun more jobs, which are done again.

## Regular expressions and formats

2026-12-31, `benchmarks/formats/compare.py` (about a minute): the fastest of seven times in one process, on the machine of the other sections. Everyone finds
the same matches.

| ms for 4.2 MB | Found | plus-regex | Go | .NET, linear | .NET | Node | Python |
|---|---|---|---|---|---|---|---|
| `\w+` | 841,573 | 392 | 256 | 254 | 246 | 42.8 | 130 |
| `(\w+)@([\w.]+)` | 14,590 | 89.1 | 134 | 45.1 | 240 | 37.9 | 152 |
| `\d{4}-\d\d-\d\d` | 14,641 | 33.2 | 75.8 | 3.7 | 3.1 | 3.3 | 61.1 |
| `Holmes\|Watson` | 66,663 | 43.7 | 136 | 17.7 | 14.6 | 7.0 | 16.9 |
| `(?i)holmes` | 33,394 | 32.6 | 75.6 | 27.5 | 21.4 | 4.8 | 19.1 |
| `\b(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b` | 14,657 | 31.3 | 84.6 | 23.1 | 19.8 | 2.5 | 55.5 |
| `[a-z]+ing\b` | 66,717 | 93.0 | 125 | 46.3 | 81.8 | 28.1 | 80.2 |
| `(?m)^.*dog.*$` | 24,134 | 26.7 | 162 | 37.3 | 32.9 | 8.5 | 19.0 |
| `[^@]+@[^@]+` | 7,295 | 26.8 | 121 | 24.4 | 2.0 | 2.2 | 2.3 |
| `zzz` | 0 | 17.0 | 0.7 | 0.7 | 0.9 | 1.1 | 1.8 |

| ms | Size | plus-formats | Node | Python | .NET | Go |
|---|---|---|---|---|---|---|
| read TOML | 1.5 MB | 164 | 45.7 | 293 | - | - |
| read TOML, tables of one table | 1.4 MB | 157 | 32.2 | 215 | - | - |
| read YAML | 1.8 MB | 155 | 92.7 | 675 | - | - |
| read XML | 2.9 MB | 51.2 | 142 | 44.4 | 39.4 | 70.3 |
| write XML | 2.9 MB | 55.3 | 77.7 | 72.1 | 14.7 | - |
| Markdown to HTML | 0.1 MB | 8.5 | 7.6 | - | - | - |
| Markdown, one page | 6 KB | 0.3 | 0.4 | - | - | - |

| ms for a page of 1.1 MB | plus-formats | Node | Python |
|---|---|---|---|
| read it | 47.6 | 44.9 (parse5) | 21.1 (lxml) |
| find with a selector | 10.9 | 8.4 (cheerio) | 5.1 (lxml) |
| make it safe | 206 | 85.0 (sanitize-html), 546 (DOMPurify with jsdom) | 38.4 (nh3) |

Node is js-yaml, smol-toml, fast-xml-parser and marked; Python is tomllib, PyYAML with its part in C, ElementTree and re; .NET is XDocument and Regex, with and without `NonBacktracking`, compiled ahead of time as our programs; Go is regexp and
encoding/xml.

- **Regular expressions are 1.3 to 6 times faster than those of Go** in eight of ten patterns, and that is the library with the same promise. The two exceptions: `\w+` finds 841,573 words, and the time is for collecting the garbage of as many
  matches; `zzz` is nowhere, and the others look for such a word with instructions for many characters at once.
- **Against Python it depends on the pattern**, between twice as fast and twelve times slower. Node is always faster, and .NET mostly, up to ten times and more where they find a place to begin with those instructions.
- **One search takes time in proportion to the text, for every pattern.** Finding all matches can take the square, in Go and .NET as well: a search that comes to the end of the text without a match, from each place.
- **XML is read more than twice as fast as in Node**, a little faster than in Go, and like in Python; .NET is faster, and writes it in a quarter of the time. `Write` also looks whether all names and characters are possible. **Markdown is as fast as marked.**
- **HTML is read about as fast as by parse5**, which follows the same standard; lxml is C, more than twice as fast, and has its own rules for what is wrong in a page. Finding takes a little longer than with cheerio.
- **Making HTML safe takes more than twice as long as with sanitize-html, and less than half as long as with DOMPurify.** Half of the time is for reading the result again, on which the [proof](../packages/plus-formats/src/SafeHtml.md#proved) stands. The four do not allow the same elements, so what they write differs a little. nh3 is Rust.
- **TOML takes four to five times as long as in Node, YAML less than twice, and both less than in Python:** YAML a quarter of its time. Half of it is garbage collection. A usual file with settings has a thousandth of this size, and takes some tenths of a millisecond.

## Logs and archives

2026-12-31, `benchmarks/programs/compare.py` (half a minute): the fastest of three, the log to `/dev/null`, the files on a local disk. Go is `log/slog` and `archive/zip`, Python `logging` and `zipfile`.

| ms | plus-sys | Go | Python | `zip`, `unzip` |
|---|---|---|---|---|
| 300,000 lines of a log | 1,118 | 327 | 2,453 | - |
| the same as JSON | 1,053 | 297 | 2,864 | - |
| zip 2000 files, 40 MB | 1,080 | 435 | 1,284 | 1,304 |
| unzip them | 360 | 303 | 148 | 273 |

- **A line of the log takes 3.5 µs**, less than half of the time of Python and three times that of Go. A service that writes one for each of 10,000 requests in a second needs 4 % of a processor for it.
- **Archives are made a little faster than by `zip`.** Go packs with less effort: its file is 8 % larger. Unpacking also compares the checksum, looks at each name and sets the time of each file.

## Web pages

2026-12-30, the table of js-framework-benchmark, the same page in each framework: [how, and what the values mean](../benchmarks/web/README.md). Made with `dafny-plus build`, in the same container as below.

2026-12-30, commit ba21fbf, 4 cores (Intel(R) Xeon(R) Processor @ 2.10GHz), Chromium 159.0.8154.112, headless, no GPU. The median of 10 samples; 0 of 110 rounds of an operation with others on the machine.

| ms, and script alone | Vanilla JS | plus-ui | React | Svelte | Vue | Preact | Solid |
|---|---|---|---|---|---|---|---|
| Create 1,000 rows | 52.8 (3.9) | 59.1 (10.3) | 69.2 (20.3) | 59.6 (10.5) | 68.0 (17.2) | 70.3 (16.3) | 58.7 (8.6) |
| Replace all 1,000 rows | 56.6 (7.8) | 65.4 (14.9) | 79.1 (27.7) | 67.4 (16.7) | 71.1 (19.7) | 75.5 (21.1) | 65.7 (14.4) |
| Update every 10th of 1,000 rows, 4x slower | 41.5 (1.3) | 51.5 (10.1) | 49.4 (9.3) | 47.3 (5.5) | 45.1 (5.7) | 62.7 (19.1) | 43.7 (3.6) |
| Select a row, 4x slower | 13.0 (0.8) | 18.3 (4.0) | 17.0 (5.9) | 17.6 (6.9) | 16.5 (4.5) | 33.8 (20.8) | 19.1 (2.8) |
| Swap rows 2 and 999, 4x slower | 45.4 (0.7) | 52.2 (8.1) | 283.6 (51.5) | 51.6 (5.0) | 52.2 (4.9) | 69.5 (18.5) | 45.6 (2.3) |
| Remove a row, 2x slower | 34.4 (0.6) | 36.1 (2.2) | 40.4 (4.9) | 37.4 (2.6) | 44.1 (8.3) | 46.3 (9.5) | 37.7 (1.6) |
| Create 10,000 rows | 602.8 (40.9) | 668.8 (83.0) | 789.7 (221.8) | 675.7 (91.8) | 671.7 (117.6) | 689.1 (132.2) | 625.4 (63.6) |
| Append 1,000 rows to 1,000 | 61.2 (3.8) | 71.5 (10.3) | 82.9 (20.9) | 74.1 (11.0) | 73.0 (14.4) | 84.3 (22.2) | 69.3 (9.3) |
| Clear 1,000 rows, 4x slower | 26.5 (20.6) | 27.5 (21.9) | 42.5 (36.6) | 32.5 (27.0) | 39.0 (32.9) | 32.7 (27.0) | 30.3 (24.9) |
| **Geometric mean, Vanilla JS = 1** | 1.00 | 1.14 | 1.39 | 1.16 | 1.23 | 1.37 | 1.11 |
| The same without the waits | 1.00 | 1.15 | 1.41 | 1.18 | 1.25 | 1.41 | 1.11 |
| Of script alone | 1.00 | 2.94 | 5.53 | 2.96 | 4.08 | 5.78 | 2.15 |

| | Version | JavaScript | gzip | brotli | Start with 1,000 rows, 4x slower | Heap, empty | with 1,000 rows | after 5 times create and clear |
|---|---|---|---|---|---|---|---|---|
| Vanilla JS | - | 2.0 KB | 1.1 KB | 0.9 KB | 345 ms | 0.70 MB | 0.95 MB | 0.75 MB |
| plus-ui | 0.2.0 | 60.9 KB | 17.8 KB | 15.9 KB | 398 ms | 0.88 MB | 2.61 MB | 1.27 MB |
| React | 19.3.1 | 220.7 KB | 68.4 KB | 58.9 KB | 425 ms | 1.21 MB | 3.48 MB | 2.05 MB |
| Svelte | 5.63.1 | 41.0 KB | 16.3 KB | 14.8 KB | 385 ms | 0.86 MB | 2.29 MB | 1.25 MB |
| Vue | 3.5.48 | 66.3 KB | 25.4 KB | 23.3 KB | 421 ms | 0.97 MB | 3.03 MB | 1.28 MB |
| Preact | 11.3.0 | 15.2 KB | 6.4 KB | 5.8 KB | 415 ms | 0.79 MB | 2.42 MB | 0.96 MB |
| Solid | 2.0.6 | 60.5 KB | 23.3 KB | 21.3 KB | 414 ms | 0.87 MB | 2.02 MB | 1.29 MB |

- **In the middle of all operations plus-ui is second of six:** Solid is 3% faster, Svelte 2% slower, Vue 8%, Preact 20%, React 22%. Two or three percent are less than what two runs differ by, so say: about as fast as Svelte.
- **Where it is ahead of all five:** replacing all rows, removing one, and removing all.
- **Where it is behind: few changes in a long list.** Updating every 10th row takes 10 ms of script on a processor made 4 times slower, 5.5 in Svelte and 3.6 in Solid. These two change single places; plus-ui makes the view again and compares it, and that is
  what is proved. `Cached` keeps rows that did not change.
- **What is sent** is 17.8 KB compressed: a little more than Svelte, a quarter of React. For a larger page the share of the framework gets smaller in all of them; that was not measured.
- Before the last changes it was 1.21, with Svelte at 1.12, on the same day. What helped is in [the plan](../PLAN.md), phase 12.

## 2027-01-01: 0.3.0, next to 0.2.0

Both versions built and measured on one machine with 4 cores (Intel Xeon, 2.30 GHz), twice each and in turns; the better of both runs. Nothing is slower by more than the runs differ among themselves.

| Program | 0.2.0 | 0.3.0 | Memory, both |
|---|---|---|---|
| `wc` of nothing (start and end) | 2 ms | 2 ms | 20 MB |
| `wc`, 10 MB of text | 81 ms | 84 ms | 20 MB |
| `jsonl-filter`, 100,000 lines, 8 MB | 159 ms | 165 ms | 208 MB |
| `csv2json`, 100,000 rows, 4 MB | 166 ms | 172 ms | 256 MB |
| `sha256`, 100 MB | 72 ms | 73 ms | 20 MB |

| Server, 64 connections, `wrk` on the same machine | 0.2.0, requests/s | 0.3.0, requests/s |
|---|---|---|
| `http-notes`: read a note | 171,557 | 170,472 |
| `tasks-server`, SQLite: one task, with the check of the token | 34,889 | 35,189 |
| `tasks-server`, SQLite: a page of 20 of 1000 tasks | 8,514 | 8,694 |
| `tasks-server`, SQLite: one task, as a tool of `/mcp` | 28,468 | 29,136 |
| `tasks-server`, SQLite: add a task (one transaction each) | 11,158 | 13,511 |

The memory of `jsonl-filter` and `csv2json` is that of the machine: .NET cleans up after as many bytes as fit into the cache of the processor, and this one reports 504 MB. With
`DOTNET_GCgen0size=1000000` (a hexadecimal number) `jsonl-filter` needs 21 MB here, and no more time.

## 2026-12-30: windows, next to other frameworks

The same page in a window of each framework: [how, and what is the same](../benchmarks/desktop/README.md). In the same container as below, on Linux, without a GPU.

2026-12-30, commit 957227a, 4 cores (Intel(R) Xeon(R) Processor @ 2.10GHz), WebKitGTK 2.52.6, no GPU. The median of 7 starts, 0 of them with others on the machine.

| | Shipped | Page and first answer | Processor until then | Memory |
|---|---|---|---|---|
| plus-desktop | 5.2 MB, one executable | 250 ms | 280 ms | 189 MB |
| Wails 2 | 9.2 MB, one executable | 270 ms | 310 ms | 195 MB |
| Wails 3 | 10.4 MB, one executable | 443 ms | 560 ms | 374 MB |
| Tauri 2 | 4.7 MB, one executable | 799 ms | 390 ms | 285 MB |
| Electron | 285.8 MB, a folder with Chromium and Node | 214 ms | 400 ms | 277 MB |
| pywebview | 2.0 MB, the program and its packages, without Python and PyGObject | 511 ms | 610 ms | 313 MB |

| | One small call | 99% within | Small calls, 32 at a time | 10 MB from the program | 1 MB to the program | JSON of 1000 objects |
|---|---|---|---|---|---|---|
| plus-desktop, `fetch` | 533 µs | 1,286 µs | 9,950/s | 158 MB/s | 333 MB/s | 378/s |
| Wails 2, `fetch` | 575 µs | 1,301 µs | 8,621/s | 165 MB/s | 301 MB/s | 429/s |
| Wails 3, `fetch` | 1,153 µs | 1,997 µs | 3,367/s | 158 MB/s | 207 MB/s | 289/s |
| Tauri 2, `fetch` | 266 µs | 952 µs | 14,706/s | 147 MB/s | 355 MB/s | 658/s |
| Electron, `fetch` | 954 µs | 1,964 µs | 2,651/s | 240 MB/s | 137 MB/s | 487/s |
| pywebview, `fetch` | 2,014 µs | 2,743 µs | 1,040/s | 199 MB/s | 161 MB/s | 281/s |
| plus-desktop, its own calls | 255 µs | 995 µs | 27,027/s | 162 MB/s | 347 MB/s | 411/s |
| Wails 2, its own calls | 392 µs | 1,010 µs | 13,605/s | 91 MB/s | 73 MB/s | 423/s |
| Wails 3, its own calls | 1,528 µs | 2,453 µs | 2,548/s | 83 MB/s | 37 MB/s | 189/s |
| Tauri 2, its own calls | 522 µs | 1,226 µs | 8,811/s | 150 MB/s | 360 MB/s | 392/s |
| Electron, its own calls | 128 µs | 677 µs | 47,962/s | 529 MB/s | 317 MB/s | 488/s |
| pywebview, its own calls | 1,266 µs | 1,998 µs | 2,016/s | 44 MB/s | 89 MB/s | 334/s |

- **Start:** first of those that use the web view of the system, with the least memory. Electron is faster by 36 ms, with 286 MB on the disk and more memory. Nearly all of our 250 ms is WebKitGTK.
- **Calls of our own** are faster than those of all others but Electron, one at a time and many at once. Electron passes objects between two of its own processes, without JSON.
- **`fetch`:** Tauri answers a small request in half the time, on the thread of its window. Ours changes to another thread and back, so that a slow function does not stop the window.
- **JSON is where we are behind:** 378 requests a second with 1,000 objects through `fetch`, against 429 in Wails 2, 487 in Electron and 658 in Tauri. Reading them takes 0.5 ms of 2.6; it is written in Dafny, with proofs.
- Two runs on the same day differed by up to a quarter in single small calls.

## 2026-12-29: the first release

In the same container as the measurements below, once, with nothing else running. Nothing is more than a fifth slower than before.

2026-12-29, commit 6f0a7d1, 4 cores (Intel(R) Xeon(R) Processor @ 2.80GHz), load before: 1.1

| Program | Fastest | Slowest | Memory |
|---|---|---|---|
| `wc` of nothing (start and end) | 3 ms | 3 ms | 20 MB |
| `wc`, 10 MB of text | 117 ms | 124 ms | 20 MB |
| `jsonl-filter`, 100,000 lines, 8 MB | 178 ms | 183 ms | 21 MB |
| `csv2json`, 100,000 rows, 4 MB | 185 ms | 188 ms | 59 MB |
| `sha256`, 100 MB | 273 ms | 277 ms | 20 MB |

| Server, 64 connections, `wrk` on the same machine | Requests/s | 99% within |
|---|---|---|
| `http-notes`: read a note | 139,420 | 2.16ms |
| `tasks-server`, SQLite: one task, with the check of the token | 23,508 | 7.01ms |
| `tasks-server`, SQLite: a page of 20 of 1000 tasks | 6,057 | 23.27ms |
| `tasks-server`, SQLite: one task, as a tool of `/mcp` | 19,431 | 9.28ms |
| `tasks-server`, SQLite: add a task (one transaction each) | 8,227 | 15.56ms |

`sha256` is slower than [at the very first](#before-the-first-release) only because this processor has no instructions for SHA; that one ran on another.

## 2026-12-29: long lists, and guards for transactions

One program, one connection, one thing at a time, in the same container; the fastest of three rounds, before (commit fbb43f6) and after in turns.

| | SQLite | PostgreSQL | MySQL |
|---|---|---|---|
| add a row, a transaction each: before, after | 50, 49 µs | 399, 359 µs | 880, 946 µs |
| read a row in a transaction: before, after | 14, 15 µs | 309, 264 µs | 285, 338 µs |
| `Continued`, the first 20 of 1,000,000 rows | 0.07 ms | 0.30 ms | 0.21 ms |
| `Continued`, 20 rows behind the first 500,000 | 0.08 ms | 0.33 ms | 0.99 ms |
| `Offset(500_000).Limit(20)` | 5.8 ms | 74 ms | 71 ms |

To know that nothing else has ended a transaction costs 50 µs in MySQL, for a savepoint, and nothing elsewhere. PostgreSQL is faster because `BEGIN` goes along with the first statement. The rows have two columns here, and both are in the
index: with rows that have more, `Offset` took 21, 1400 and 4000 ms ([decision](decisions/databases.md#how-a-place-in-a-list-becomes-sql)).

## 2026-12-29: after the tests from the outside

What the repairs of [phase 8](../PLAN.md#phase-8--tested-from-the-outside-before-the-first-release-added-on-the-owners-request-2026-12-28) cost. Before is commit 35dc5e5, measured in turns with the new code
in the same shared container; the rounds differ by 2 % for programs, 5 % for reading and 15 % for adding. 4 cores (Intel(R) Xeon(R) Processor @ 2.80GHz)

| | Before | Now |
|---|---|---|
| words of 10 MB of text | 140 ms, 80 MB | 115 ms, 20 MB |
| filter 100,000 lines of JSON | 172 ms | 174 ms |
| CSV to JSON, 100,000 rows | 177 ms | 179 ms |
| `http-notes`: read a note | 137,717/s | 142,711/s |
| `tasks-server`, SQLite: one task, with the check of the token | 24,725/s | 24,931/s |
| `tasks-server`, SQLite: a page of 20 of 1000 tasks | 6,218/s | 6,292/s |
| `tasks-server`, SQLite: one task, as a tool of `/mcp` | 20,990/s | 21,049/s |
| `tasks-server`, SQLite: add a task (one transaction each) | 7,899/s | 7,282/s |

So nothing for programs and services, and `wc` needs the same memory for any size of file. (20 MB is the least that `scripts/bench.py` sees; alone, `wc` has 13.) Of the 64 functions, two changed:
finding the last of many routes takes a seventh of the time, and `Text.Replace` takes 9.5 ns for a character where it took 7, since it no longer needs 65 bytes of memory for each byte of a text
with many matches.

It was not like that at first: two repairs that read well made services 17 % slower, with a buffer of 16 KB for the body of each request, also of those that have none, and one of 64 KB for each line of the log.
No test sees that, so measure after repairs as well.

### Next to other languages, again

| Program | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| words of 10 MB of text | 115 ms, 20 MB | 61 ms, 38 MB | 588 ms, 107 MB | 338 ms, 222 MB | 161 ms, 135 MB |
| filter 100,000 lines of JSON, 8 MB | 173 ms, 24 MB | 104 ms, 28 MB | 278 ms, 31 MB | 137 ms, 54 MB | 240 ms, 31 MB |
| CSV to JSON, 100,000 rows, 4 MB | 179 ms, 59 MB | 88 ms, 40 MB | 145 ms, 36 MB | 279 ms, 102 MB | 428 ms, 38 MB |

| 64 connections, 99% within | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| one note | 59,354/s, 4.36ms | 89,995/s, 4.23ms | 63,032/s, 11.17ms | 95,309/s, 7.20ms | 12,773/s, 18.67ms |
| 20 notes | 27,951/s, 6.26ms | 58,237/s, 4.05ms | 27,195/s, 13.51ms | 38,642/s, 5.90ms | 8,730/s, 34.73ms |
| add a note | 20,559/s, 9.76ms | 24,358/s, 6.66ms | 20,536/s, 31.43ms | 17,955/s, 25.64ms | 10,749/s, 15.23ms |

The services of the others are up to 36 % faster than the day before, and nothing about them has changed: the container has other neighbours. So take a difference below a third for a tie.
Node reads 1.4 to 1.6 times as fast as ours, C# 1.5 to 2.1 times; Go is as fast.

## 2026-12-28: twice as fast?

**In a shared cloud container, with nothing else running.** The goal was twice the speed. Before is commit cd1120e and now is d98191a, measured in turns within half an hour;
the two rounds differ by 2 % for programs and 7 % for servers. What was done is in [PLAN.md](../PLAN.md#phase-7--speed-added-on-the-owners-request-2026-12-28).

4 cores (Intel(R) Xeon(R) Processor @ 2.80GHz)

| Program | Before | Now | Times as fast | Memory now |
|---|---|---|---|---|
| words of 10 MB of text | 284 ms | 140 ms | **2.0** | 80 MB, was 118 |
| filter 100,000 lines of JSON | 282 ms | 175 ms | **1.6** | 24 MB |
| CSV to JSON, 100,000 rows | 289 ms | 181 ms | **1.6** | 59 MB, was 52 |

| Service with SQLite, 64 connections | Before | Now | Times as many |
|---|---|---|---|
| one note | 39,868/s | 56,078/s | **1.4** |
| 20 notes | 10,407/s | 27,363/s | **2.6** |
| add a note | 6,526/s | 19,542/s | **3.0** |

| Other servers | Before | Now | Times as many |
|---|---|---|---|
| `http-notes`: read a note | 113,228/s | 135,406/s | 1.2 |
| `tasks-server`, SQLite: one task, with the check of the token | 12,513/s | 21,923/s | 1.8 |
| `tasks-server`, SQLite: a page of 20 of 1000 tasks | 3,476/s | 5,699/s | 1.6 |
| `tasks-server`, SQLite: one task, as a tool of `/mcp` | 11,229/s | 19,451/s | 1.7 |
| `tasks-server`, SQLite: add a task (one transaction each) | 4,034/s | 7,777/s | 1.9 |

So the goal is reached for lists, for adding and for text, and not for the other programs and for single rows. The 64 functions of `benchmarks/functions` are 1.6 times as fast on average
(the geometric mean); the most is 3.8 times for `Utf8.Encode`, and numbers of thousands of digits gained nothing. A service needs about 95 MB, twice as much as before:
[how to have less](../tools/README.md#what-build-does-for-speed).

### Next to other languages

The same four jobs, each written the way people write that language: [what they do, and what is not even about it](../benchmarks/README.md).

2026-12-28, commit d98191a, 4 cores (Intel(R) Xeon(R) Processor @ 2.80GHz), load before: 1.3

| Program | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| words of 10 MB of text | 141 ms, 80 MB | 62 ms, 40 MB | 427 ms, 108 MB | 353 ms, 219 MB | 163 ms, 135 MB |
| filter 100,000 lines of JSON, 8 MB | 175 ms, 24 MB | 105 ms, 30 MB | 283 ms, 31 MB | 147 ms, 53 MB | 240 ms, 31 MB |
| CSV to JSON, 100,000 rows, 4 MB | 181 ms, 59 MB | 93 ms, 42 MB | 149 ms, 36 MB | 292 ms, 101 MB | 423 ms, 38 MB |

| 64 connections, 99% within | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| one note | 56,078/s, 4.26ms | 82,633/s, 4.24ms | 50,314/s, 14.47ms | 69,825/s, 8.49ms | 10,507/s, 23.70ms |
| 20 notes | 26,315/s, 6.84ms | 51,003/s, 4.26ms | 21,668/s, 19.71ms | 29,833/s, 7.78ms | 9,626/s, 29.63ms |
| add a note | 19,372/s, 11.51ms | 20,341/s, 7.18ms | 17,504/s, 36.17ms | 15,452/s, 24.58ms | 9,532/s, 19.64ms |

- **Programs**: C# is 1.7 to 2.3 times as fast. Go and Node are each faster at one of the three jobs, Python at none.
- **The service** reads 0.8 to 0.9 times as fast as Fastify, a little faster than Go, and C# 1.5 to 1.9 times as fast. Adding is about as fast as C#, but not for the same reason: here
  the ones that have to wait share a transaction, and the others write each note alone.

## 2026-12-28: after the first work on speed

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

### Other languages then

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

Three cases came after this table and are not in it: `Schema.OfBytes`, `JsonBytes.Parse` and, to compare with, `Schema.OfText of Utf8.Decode`. What
reading JSON from bytes gains was measured with another body: see the [decision](decisions/own-json.md#from-bytes-to-values).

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
