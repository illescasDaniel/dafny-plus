---
id: DOC-003
title: Benchmarks
summary: Measured times, memory and requests per second of the example programs, how scripts/bench.py measures them, and which numbers can be compared
type: reference
status: current
updated: 2026-12-27
verified: 2026-12-27 b0ad005
covers: [scripts/bench.py]
related: []
supersedes:
superseded_by:
---

# Benchmarks

`scripts/bench.py` measures the example programs and prints the tables below. One section for each release, the newest
first. Only numbers from the same machine can be compared, and only an idle machine gives numbers worth comparing: these
programs share theirs with the load generator.

For orientation: the `wc` of GNU takes 0.13 s for a similar file, and decodes nothing. What makes Dafny code slow, and what
to do about it, is in the skill [dafny-proofs](../.claude/skills/dafny-proofs/SKILL.md).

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
