# dafny-plus — plan

Goal: make Dafny usable for everyday programs — stdin, files, time, HTTP/HTTPS, typed JSON — and a
functional/immutable way to define API backends.

**Direction (decided 2026-12-26): a separate library, C# first.** No changes to the Dafny compiler or its bundled
standard libraries. Programs ship as native binaries through .NET Native AOT. The Rust backend is an optional later
track (section 6).

Status: all phases are done, except for publishing. Sixteen packages under `packages/` verify and their tests pass, and
eleven example programs build into native executables, among them a task list: a REST service on SQLite, PostgreSQL or MySQL
with files, live events, a page for browsers and tools for language models, and its command-line client. JSON, CSV, URLs,
numbers, times, cookies, forms and rows of tables are proved to survive writing and reading back. Releases are on GitHub, and nothing is in a registry: that
needs an account and the owner's word (section 5). [README.md](README.md) is the way in for users; this file is for those
who work on the libraries. Section 2.5 has what behaved differently from the earlier notes.

**Check everything with one command: `scripts/check.sh`**. Its five parts (`packages`, `proofs`, `tests`, `programs`,
`sessions`) do not need each other, and CI runs them side by side. What was proved or built before is not done again:
about 10 minutes from nothing on 4 cores, 2 when nothing changed. CI takes 5 minutes when everything changed and 2 to 3
when nothing did. `scripts/check.sh --full` does everything as a user of the packages would, with `lem build` and `lem
test` in every package and example: half an hour, because lem proves path dependencies again for every consumer. CI does
that once a week.

- **Dafny 4.11.0** (the owner's decision, 2026-12-27) and .NET SDK 8.0.428. The packages were first built on 4.10.0, the
  version that `lem` bundles; `scripts/setup.sh` makes `lem` use 4.11.0 through `LEM_DAFNY`. Without that script:
  `lem toolchain install 4.11.0`, and `LEM_DAFNY` or `DAFNY` for `scripts/dafny-plus.sh`.
- Upstream checkout for reference: `sources/dafny` (fork `illescasDaniel/dafny`, 4.11.1, git-ignored here).

**Setting up a machine** (Linux x64, for example a cloud session): `scripts/setup.sh` installs the .NET SDK 8,
Dafny 4.11.0 and `lem` 0.1.29 into `~/.cache/dafny-plus/tools` (nothing system-wide), then
`source ~/.cache/dafny-plus/tools/env.sh`. Tested from scratch on the owner's machine and in a cloud session
(section 2.5), including Native AOT builds with only those tools. Native AOT also needs clang or gcc and zlib
headers, which the script does not install; it reports whether they are there.

## 1. Why C# first

- .NET already has everything we are missing: console, files, clocks, `HttpClient`, an HTTP server, TLS. Each
  feature is a thin extern over an existing API, with no compiler work.
- C# is Dafny's best-supported backend; the bundled standard library (Wrappers, Collections, JSON, FileIO,
  DateTime, Concurrent…) works on it today.
- The Rust backend needs compiler and runtime fixes before any library work pays off (section 6).
- Native AOT removes the main reason to want Rust: a single small binary with no .NET install (section 2.1).

## 2. What we verified

### 2.1 Native AOT works with Dafny output

`dafny translate cs --include-runtime` + a 15-line project file with `<PublishAot>true</PublishAot>`
(`experiments/aot/aot.csproj`), then `dotnet publish -c Release -r linux-x64`:

- Publishes in about 6 s with **no AOT or trimming warnings**, including a program that uses `Std.JSON` and a
  custom extern.
- Result: one **1.6–1.8 MB** executable, linked only against libc/libm, ~2 ms startup.
- Timings for `experiments/bench/bench.dfy` (**machine was busy rendering video — rough numbers, redo on an idle
  machine**):

| Workload | C# (JIT, `dotnet bench.dll`) | C# Native AOT | Rust `--release` |
|---|---|---|---|
| `int` loop, 20M | 1.9 s | 1.3 s | 2.8 s |
| native `i64` loop, 200M | 1.4 s | 1.2 s | 15.8 s |
| `s := s + [i]`, 200k | 0.09 s | 0.05 s | stack overflow |
| `m := m[i := v]`, 300k | 0.33 s | 0.29 s | killed at 300 s |
| persistent tree inserts, 100k | 0.15 s | 0.09 s | 0.09 s |

Not checked yet: AOT with an HTTP server, cross-compilation, binary size with ASP.NET.

**How to build a single executable: `scripts/dafny-plus.sh build`** (until phase 6 a shell script, `scripts/dafny-native.sh`, which older parts of this plan name).

```bash
# plain program → ./bin/hello
scripts/dafny-plus.sh build hello.dfy

# with more Dafny files, C# externs and Dafny options (everything after -- goes to `dafny translate`)
scripts/dafny-plus.sh build -o out app.dfy lib/IO.dfy lib/IOExterns.cs -- --standard-libraries
```

- Steps it runs: `dafny verify` for the files of the project, and not for those of packages (with `--all` everything) → `dafny translate cs --include-runtime` → writes a project
  file with `PublishAot` → `dotnet publish -c Release`. With `-- --no-verify` nothing is proved.
- Output: one executable named after the first `.dfy` file, in `./bin` or the `-o` folder. Intermediate files go
  to a folder of their own in `.dafny-native/` next to the source (git-ignored), which is removed after a good build.
- `-r RID` picks another platform (for example `linux-arm64`); untested, and Native AOT generally cannot
  cross-compile between operating systems.
- Needs `dafny`, the .NET SDK and a C toolchain (clang or gcc) for the linker.
- **lem projects: `scripts/dafny-plus.sh build examples/wc`** (a folder with a `lemmata.toml`). It compiles the project's `src/`, that of every package with a path
  in `lemmata.toml`, and `deps/*/src` after `lem restore --source` when there are packages from the registry, with the extern `.cs` files next to them and
  the `[options]` of `lemmata.toml`. `LEM_DAFNY` or `DAFNY` name another Dafny. The executable is named after the package and goes to the project's `bin/`. Tested with path
  dependencies; the `deps/*/src` branch for registry dependencies was exercised on 2026-12-31 with `aoc-helpers`.

### 2.2 A separate library works (`experiments/lib/`)

- `dafny build --target lib` on the library project produces `plus.doo`: pre-verified, 1 KB, can depend on the
  bundled standard library (`standard-libraries = true`) and reuse `Std.Wrappers.Option/Result`.
- A consumer runs with stock Dafny:
  `dafny run --standard-libraries app.dfy --library plus.doo --input IOExterns.cs` → reads stdin through our
  extern, serializes with `Std.JSON`, prints `{"n":1,"line":"hola"}`. The same program publishes with Native AOT.

Constraints found:

| Constraint | Consequence |
|---|---|
| `--library` is used for verification only; the library's Dafny code is **not compiled** into the consumer | Extern-only modules work with just `.doo` + `.cs`. Modules with Dafny bodies need their code compiled too |
| Passing the library's `.dfy` sources with `--input` works (verified and compiled together) | Simplest route, but the consumer re-verifies the library on every build |
| Translating the library separately and adding its `.cs` to the same build fails (duplicate preamble types) | Not usable as is |
| A prebuilt library DLL passed to `dafny run` fails on runtime assembly references | Needs our own project file, as the AOT route already has |
| A `.doo` only loads in the exact Dafny version that built it (`DooFile.cs:159`) | One library build per Dafny release |
| A `.doo` records its verification options; consumers must use compatible ones | Pick strict options up front, like the bundled library does |
| Our modules cannot live under `Std` | Own namespace (working name `Plus`) |

### 2.3 Lemmata — an existing Dafny package manager

<https://lemmata.sh> (CLI `lem`, by GitHub user `hath995`; read on 2026-12-26, not installed or tried).

- Registry of verified Dafny packages: 85 published, 79 of them in one namespace (`linden`, a verified regex
  engine). Others include `dafny-algebra`, `dafnycheck` (property testing), `console-colors`, `aoc-helpers`.
  **Nothing for stdin, files, time or HTTP** — our library would fill a gap there.
- It already solves most of our packaging constraints from 2.2:
  - Packages ship a verified `.doo`; `lem restore` falls back to source when the `.doo` was built by a different
    Dafny version.
  - `lem` bundles its own pinned Dafny and Z3; `[toolchain] dafny = "4.10.x"` in `lemmata.toml` pins the version.
  - `[options]` travel with the `.doo` and are enforced on consumers.
  - Extern libraries declare `targets` (`cs`, `java`, `go`, `py`, `js` — **no Rust**) and their extern sources ship
    and compile with the consumer.
  - Workflow: `lem init`, `lem add <pkg>`, `lem build`, `lem run`, `lem test`, `lem publish`; project templates
    via `lem new`.
- Unknown: Linux install (docs show Homebrew and Scoop only), whether `lem run` can produce a Native AOT binary,
  how NuGet dependencies of externs are handled, how well it works with `--standard-libraries`.

Consequence: publish our library **as Lemmata packages** instead of inventing packaging.
`scripts/dafny-native.sh` stays as the AOT step.

**Spike result (2026-12-26, `lem` 0.1.29, in git-ignored `work/`): it works.**

- Install on Linux without Homebrew: `gh release download v0.1.29 -R hath995/lemmata-releases -p
  'lem-0.1.29-linux-x64.tar.gz*'`, check the `.sha256`, untar (166 MB download, 379 MB extracted). It bundles
  **Dafny 4.10.0**; 4.11.0 is offered by `lem toolchain list` and `$LEM_DAFNY` overrides it (neither tried).
- Library `plus-io` (`src/IO.dfy` + `src/IOExterns.cs`, `targets = ["cs"]`, `standard-libraries = true` under
  `[options]`): `lem lock && lem build && lem pack` produce the archive and the `.doo`.
- Consumer with `lem add --path ../plus-io`: `lem build` and `lem run` work, and **library Dafny code and the
  extern are compiled into the consumer** (also checked with a registry `.doo` package, `console-colors`).
- Native binary: `lem` has no translate/AOT command. `scripts/dafny-native.sh` with the consumer and library
  sources plus the extern gives a 1.7 MB executable with the same output.
- **AOT from a `.doo` dependency fails** (the library's code is left out of the C#). Working route:
  `lem restore --source`, then pass `deps/**/*.dfy` to the script.

Found along the way:

| Finding | Consequence |
|---|---|
| `Std.Unicode…FromUTF8Checked` returns `Option` in 4.10 and `Result` in 4.11 | Bundled-library APIs shift between versions: pick one Dafny version to target, wrap unstable calls |
| A 4.10 `.doo` does not load in 4.11 | Publish per toolchain, or rely on lem's source fallback |
| `lem build` needs `lem lock` first, even with no dependencies | Document in the template |
| `lem run` leaves `.cs`/`.dll`/`obj` in `src/` | Git-ignore them |
| `import X` of a top-level library module named like the import clashes | Keep our modules nested under one root module |
| Package names are `[a-z][a-z0-9-]*`, with optional dotted namespace | See naming in section 3 |

Not verified: our library consumed as a published package. `lem` running Dafny 4.11 works (2026-12-27). `lem test` is covered in section 2.5.

### 2.4 Gaps in the bundled standard library (what we add)

| Area | Bundled today (C#) | We add |
|---|---|---|
| Console | `print` only | stdin lines/bytes, stderr, flush |
| Files | whole-file read/write | streaming, directories, paths |
| Process | `Main(args)` | env vars, exit codes, subprocess |
| Time | DateTime, Duration | clock, monotonic time, sleep |
| Data | JSON values, parser combinators | typed JSON encode/decode, URL, CSV |
| Collections | immutable + DynamicArray | mutable hash map/set, sorting, formatting |
| Network | nothing | HTTP/HTTPS client, HTTP server, router |
| Other | Statistics, Concurrent | random, hashing, UUID, logging |

### 2.5 Building the first packages (cloud session, 2026-12-26)

Environment: Linux x64 cloud container, `lem` 0.1.29 with its bundled Dafny 4.10.0, .NET SDK 8.0.428.

**Toolchain.** `scripts/setup.sh` ran unchanged: 20 s, all three downloads allowed by the network policy, `unzip`,
clang, gcc and `zlib.h` already in the image. `lem doctor`: bundled Dafny 4.10.0, registry reachable, not logged in.
Native AOT publish works there (about 25 s per program including verification; 2.0 MB and 2.3 MB executables
linked against libc/libm only).

**What differs from sections 2.3 and 3.**

| Finding | Consequence |
|---|---|
| `lem test` works: it runs the `{:test}` methods of `[test.source]`, prints `PASSED`/`FAILED` per method and exits 1 on a failure | Used as the test command; no fallback needed |
| `lem test`/`lem run` output of the program and of standard error is interleaved out of order (it goes through `dafny test`) | Cosmetic; the native executables keep the order |
| `lem help test` says build output goes to a temp dir, but `X.cs`, `X.csproj`, `X.dll`, `obj/` still appear in a `src/` folder: the one of the *path dependency* (`plus-core/src/Path.cs` after `lem test` in `plus-sys`) | Git-ignored by a whitelist per `src/`. They did not break later builds. `git clean -fdX packages examples` removes them; `lem pack` is said to refuse them |
| A `lem-workspace.toml` only finds members that are direct subfolders: `members = ["packages/*"]` from the repo root fails with `member 'a': a/lemmata.toml not found` | The workspace file is `packages/lem-workspace.toml` |
| `[workspace.options]` is not applied by `lem test` inside a member (`module Std does not exist`); not checked for `lem run` and a member's own `lem build` | Each `lemmata.toml` repeats `standard-libraries` and `unicode-char` |
| **Nested path dependencies are refused** (`'plus-sys' itself declares a path dependency on 'plus-core'`), in `lem lock` of any consumer | `plus-sys` declares `plus-core = "^0.1.0"`; inside the workspace lem resolves that to the sibling folder. This is also the form `lem publish` needs. A consumer outside the workspace (the examples) lists **both** packages as path dependencies |
| The lock of a workspace sibling stores an absolute path | `lemmata.lock` is git-ignored for now; `lem lock` recreates it (and `lem build` needs it, as noted in 2.3) |
| Inside the root module a sibling is imported as `import Text`; `import Plus.Text` there is a module cycle error. Consumers outside `Plus` write `import Plus.Text` | Rule added to 3.2 |
| Dafny warns on every extern with a postcondition or a subset-type result unless it carries `{:axiom}` | The trusted contracts carry `{:axiom}` (list below) |
| Dafny's C# backend erases a datatype with one constructor and one field to that field (`datatype Error = IoError(message: string)` became a plain string, and the extern no longer compiled) | Datatypes that externs construct have two or more constructors; others (`Clock.Instant`) are built in Dafny from primitive extern results |
| In C#, inside `namespace Plus`, the names `Console`, `Path`, `Text`, `Files` mean the namespaces of our modules | Extern files always write `System.Console`, `System.IO.Path`, ... in full |
| `:-` on a `Std.Wrappers.Outcome` only propagates into methods that return an `Outcome` | Effects without a value return `Result<(), Error>`, not `Outcome<Error>` (tried first, then replaced) |
| A local `var` inside a `by method` body that calls the recursive specification function is compiled and run (stack overflow on a 10 MB input, found with the `wc` example) | Such variables are `ghost var`; each package has a long-input test |
| .NET drops writes to a closed standard output pipe silently (`program \| head -1`) | `Console.Write` cannot report it; documented in `Console.md` |
| `Std.Unicode` conversions differ between 4.10 and 4.11 (2.3) and are partial | `plus-core` has its own verified `Plus.Utf8` (not in the original module list) |

**Dafny 4.10 vs 4.11.** No source difference was needed: all package and example sources verify with both
(98 obligations on 4.11), the tests of both packages pass under `dafny test` 4.11, and `wc` builds natively with
`DAFNY=<4.11> scripts/dafny-native.sh`. Later everything moved to 4.11 (section 5). A 4.10 `.doo` does not load in 4.11 (known
from 2.3).

**Trusted base.** No `assume` anywhere. `{:axiom}` appears only on bodyless externs, for these contracts:

| Extern | Contract taken on trust |
|---|---|
| `Console.ReadLine`, `Files.Reader.ReadLine` | a returned line contains no `'\n'` |
| `Console.ReadBytes(maxCount)` | at most `maxCount` bytes are returned |
| `Env.Exit` | `ensures false`: the call never returns |
| `Clock.MonotonicNanoseconds` | the result is a `nat` |
| `Shared.Create`, `Shared.Cell.Read`, `Shared.Cell.Update` | the value of a cell always follows the predicate it was made with, which `Update` requires of every step |
| `Hash.Sha256`, `Hash.HmacSha256` | the digest has 32 bytes (and, being functions: equal inputs, equal digests) |
| `Http.WebSocket.NewRooms` | the object is new, so nothing else refers to it |

Every other extern is trusted only to return a value of its declared type and not to throw. The other externs of
`plus-http`, `plus-http-server` and the databases have no postconditions. What the server is trusted
for beyond that is its concurrency (`Machine` in `ServerExterns.cs`, 30 lines; `packages/plus-http-server/src/Server.md`).

**Measurements and profile** (native executables, one run each, shared cloud machine, not a benchmark):

| Program | Input | First version | Now | Where the time went |
|---|---|---|---|---|
| `wc` | 10.8 MB, 400k lines | 17.7 s | 1.3 s | `Utf8.Decode` 5.8 s, `Utf8.Encode` 4.4 s, `Text.NonEmpty` 2.2 s, `Text.SplitBy` 1.4 s: each appended to a sequence once per element. Loops over `int` indices were never the problem (`Text.Count`: 0.1 s) |
| `jsonl-filter` (over `Std.JSON`; now 0.5 s, see Phase 2 below) | 6 MB, 100k lines | 10.3 s | 8.4 s | 7.3 s inside the bundled `Std.JSON` conversion from parse tree to values (`API.Deserialize`); its grammar-only parse (`ZeroCopy.API.Deserialize`) takes 0.5 s, reading and encoding 0.4 s. Not ours to fix here: input for the design of `Plus.Json` |

What made `wc` 13 times faster, as rules for later modules:

- **Do not append to a sequence once per element** (`acc := acc + [x]`): about 0.5 µs each and a deep tree for the
  garbage collector. In a `by method` body, fill a `new T[n]` and return `a[..k]`.
- **Keep array proofs stable**: mirror the filled part in a ghost sequence (`|done| == k && forall j | 0 <= j < k
  :: a[j] == done[j]`) instead of `a[..k] == ...` in the invariant, and move each step into a small lemma. The
  first array version of `SplitBy` verified in one run and timed out in the next.
- **Measure stability** before trusting a proof: `dafny measure-complexity --mutations 8 --verification-time-limit 30
  FILE.dfy`. After the rewrite every proof in `plus-core` passes 6 to 10 random seeds; the costliest
  (`Utf8.DecodeFromEncode`) uses under 20M resource units.
- Avoid building an `Option` or tuple per element on the common path (`Utf8.Decode` handles ASCII bytes inline).

Still slower than C: the system `wc` needs 0.13 s for the same file.

**HTTP (2026-12-27).** `plus-http` was first built on `HttpListener` and `HttpClient`; both work under Native AOT with
the stock project file of `scripts/dafny-native.sh` (no ASP.NET reference). The server then moved to Kestrel, see the
second table. Findings of the first version:

| Topic | Finding |
|---|---|
| Binary size | `http-notes` (server) 7.5 MB, `http-get` (client, with TLS) 8.0 MB; `wc` is 2.0 MB |
| Throughput | `http-notes` on loopback, one core: 2000 `GET`s on one connection in 0.34 s; 8 clients x 250 requests in 0.13 s. Measured on a busy shared machine, once: an order of magnitude, not a benchmark |
| HTTPS client | works: a public site answered 200 through this session's proxy and CA bundle (`HTTPS_PROXY`, `SSL_CERT_FILE` are honoured by .NET); an expired certificate gives `TlsFailed` |
| HTTPS server | not available: `HttpListener` has no TLS on Linux. Reason for the move to Kestrel |
| `HttpListener` errors | the managed implementation reports "address in use" in two ways: a `SocketException` when another process holds the port, and error code 400 with a message when the same process does. The second could only be told apart by its message text |
| Path normalization | `HttpListenerRequest.RawUrl` keeps the path as sent, so a malformed escape reaches the router and becomes a 400 there. Clients normalize first: `curl` needs `--path-as-is`, and .NET's `HttpClient` rewrites a stray `%` to `%25` |
| Extern classes | `Listener` and `Exchange` are Dafny `class {:extern}` declarations completed by a C# `partial class` in the namespace Dafny generates (`Plus.Http.Server`), as for `Files.Reader` |
| Generic externs | avoided in the first version: the generic loop (`ServeWith<State>`) is written in Dafny over monomorphic externs (`Accept`, `Respond`), so no C# code depends on how Dafny passes type parameters |
| Same-thread tests | a server and a client in one `{:test}` method would deadlock (both block), so the round trip is tested with two native executables in `scripts/check.sh`; `lem test` covers the failure paths |
| More reserved words | `set`, `invariant`, `unchanged` cannot be parameter or variable names (as `opened` before) |
| Constructor clashes | with `import opened Message`, a constructor named like one of ours (`Other`) is ambiguous; the method type uses `Custom(name)` instead |

**HTTPS and concurrency (2026-12-27).** The server is now `packages/plus-http-server`, on Kestrel:

| Topic | Finding |
|---|---|
| Native AOT | works with `<FrameworkReference Include="Microsoft.AspNetCore.App" />`, which `scripts/dafny-native.sh` adds when an extern mentions `Microsoft.AspNetCore`. `http-notes` grows from 7.5 to 11.7 MB |
| `lem test`, `lem run` | the C# project Dafny generates lacks that reference and cannot be configured, but MSBuild reads a `Directory.Build.props` from the project's folder upwards. One is needed per server project, hence the **separate package**: programs that only use the client are not affected |
| Where that C# project lands | `lem run`: the program's `src/`. `lem test` with path dependencies: the `src/` of a dependency, so `packages/` has the file as well |
| TLS | PEM files; HTTP/2 is negotiated. Intermediates must be passed separately (`ServerCertificateChain`): `CreateFromPemFile` reads only the first certificate |
| Signals | the .NET host catches SIGINT and SIGTERM by default and the process would not end; replaced by a lifetime that does nothing |
| Concurrency | pure handlers run in parallel on a snapshot of the state; a request that changes it is committed under a lock and run again if the snapshot is stale. Equivalent to `Router.Run` on some order. Sound because `->` functions cannot touch the heap; Dafny's C# runtime allows concurrent reads of its lazily concatenated sequences |
| Generic externs | work: `RunOn<State>` is a plain C# generic method; no type descriptor is passed for a type parameter without characteristics |
| Extern results | an extern returning a non-null class directly needs `{:axiom}`; wrapping it in a `Result` does not |
| Same-thread tests | with the server in the background (`Start`), client and server run in one `{:test}` method |
| Load, 4 cores shared with the load generator, 5 s each, 100 connections | one note, `GET`: 94,000 requests/s (99% under 2.7 ms); over HTTPS 71,000 with HTTP/1.1 and 97,000 with HTTP/2; `PUT`, where every request changes the state: 66,000 (99% under 25 ms). 47 MB resident before, 188 MB after. One run: an order of magnitude, not a benchmark |

Proof effort for the router and the example stays small: the costliest proof (`Url.DecodeEncodeBytes`) varies
between 0.3M and 5M resource units over 6 seeds, everything in `plus-http` and `examples/http-notes` stays under 1M.

**Phase 2, data (2026-12-27).**

| Topic | Finding |
|---|---|
| Own JSON parser | `Plus.Json` does not use `Std.JSON`: a parser over positions in the text (`Text.SkipWhile`) with loops proved equal to the recursive definitions. `jsonl-filter` on 100,000 lines, 5.6 MB: **0.53 s** instead of 8.4 s with `Std.JSON` (three runs, shared machine; the input is generated the same way, not the same file) |
| Quadratic code in an example | `http-notes` built its JSON by hand, character by character: a 200 KB note took about 32 s. With `Plus.Json`: 0.19 s. 1 MiB of control characters, the worst case: 1.7 s |
| Hostile input | JSON nesting is limited to 512 levels, `AsInt` refuses exponents beyond 1000 (`1e1000000000`), numbers in JSON have at most 1000 digits, and the machine integers of `Plus.Parse` refuse a number that is too long without computing it. The tests include a million `[` and a million digits |
| Loops in mutually recursive functions | in a `by method` body the invariant cannot mention the function with its own arguments ("decreases clause might not decrease") when the function calls others that call it back. Remedy: a helper for "what remains after this step" (`ItemsAfter`), and a ghost variable for the result |
| Proofs about mutually recursive functions | the solver unfolds them all and gets lost. Remedy: one small lemma per step (`ArrayAt`, `ItemsFromStep`), and `opaque` where the definition does not matter |
| Nonlinear arithmetic and bit vectors | keep each in a function or lemma of its own, away from sequences: `Std.Arithmetic` lemmas for division; `Random.Number` and `Hash.AddDifference` for bit vectors |
| Dafny printer | a `match` in parentheses inside a `case` loses its parentheses in the `.doo`, and the package does not resolve in its consumers (`member OutOfRange does not exist in type Kind`). Name the inner `match` as a function |
| .NET `Process` | `FileName` is never null, the search for a program includes the working directory, and a blocked `Read` of its output cannot be interrupted, not even by `Dispose`. So `ProcessExterns.cs` looks up the program itself and reads with `ReadAsync` and a cancellation token |
| Slices | `s[i..]` copies in the C# backend, so one slice per step makes a loop quadratic just like recursion on `s[1..]`. In a loop over positions, keep slices that only the proof needs `ghost` |
| Literals in tests | the verifier tries to evaluate `ParseUrl("http://...")` and times out after a few of them. In a table that a loop goes through it does not try |
| OpenSSL | .NET takes random bytes and SHA-256 from `libssl` on Linux, so programs that use `Plus.Random` or `Plus.Hash` need it installed. Not tried on a machine without it |
| `lem` and path dependencies | `lem build` and `lem test` prove the sources of path dependencies again each time, without a cache: about 80 s per consumer now that `plus-core` has some 440 obligations. Consumers of a published package would use its `.doo` |
| Stability | `measure-complexity` with 3 to 9 seeds and a limit of 12 s per batch. Seven proofs that had passed once failed for some seed and were split |
| Second review (another model, 2026-12-27) | read the Phase 2 modules and ran them on hostile input. Each finding was checked before fixing it. **Wrong or too slow:** `Plus.Url` decoded by recursion on slices: 160 KB of query took 14 s and 80,000 characters overflowed the stack (now 1 MB in 0.18 s). `Process.Run` with a timeout reported `Timeout` for a program that had ended but left another one holding its output, and leaked two threads and their pipes (now `Output`, and no leak over 40 calls). A number of a million digits took 43 s to write. `Json.Depth` was quadratic (replaced by the ghost predicate `Fits`). `Text.Find` copied at every comparison. **Too lenient:** `ParseUrl` read `http://[::1]80/` as port 80, and accepted `%zz` and a second `#`. **Added:** `ParseUrl` is proved to return only `Valid()` URLs; `Url.FormatPath`, `Parse.Decimal`, `Json.AsDecimal`, `Json.Simplest` (numbers equal by value, used by `jsonl-filter`), `Json.AsObject`, `Describe` for the errors of every module of Phase 2, the limits of each module in its `.md`; `Csv.Read` is now `Csv.Parse`, like `Json.Parse` |
| The same review, not done | `Text.Find` in linear time: the worst case needs a hostile search text as well as a hostile text, and .NET has it too; it is documented. `Url.ParseUrl` keeps its name, next to `ParseQuery` and `FormatUrl`. `Seq.Reverse`, `Min` and `Max` are in `Std.Collections`. Partial output after a timeout, terminal pass-through in `Plus.Process`, CSV rows as records, and a hexadecimal shortcut in `Plus.Hash`: convenient, but nothing needs them yet |

**Handlers in parallel, REST and databases** (2026-12-27)

| Topic | Finding |
|---|---|
| Safety of parallel handlers | a trait method without `modifies` can only change objects made during the call: Dafny does the work of a race detector. Constructor facts about fields are lost in such a method; a subset type for the field keeps them |
| Traits | need `{:termination false}` to be implemented in another module. An extern class that extends a trait: its C# half must name the interface itself |
| Warnings | `lem build` fails on any warning (an unnecessary `(==)`, unusual indentation), `dafny verify` does not |
| Names in C# | a member called `Plus` hides the root namespace in the generated code. `Text` clashes as well when a module with a constructor of that name is opened |
| Equality of functions | the solver does not see that two equal lambdas are equal. Named functions, or `Column.Is` without arguments, work |
| Database libraries | `Microsoft.Data.Sqlite` and Npgsql (`NpgsqlSlimDataSourceBuilder`) work with Native AOT. SQLite can be linked statically. An extern file names its NuGet packages in a comment, `// nuget: Npgsql 8.0.6`, that `scripts/dafny-native.sh` reads |
| SQL | the same query on two databases: PostgreSQL gets text parameters without a type, so that they fit any column; `IS NOT TRUE` removes the third truth value; `STRICT` tables make SQLite check types |
| `lem` | a dependency of an example that is an example itself must name its own dependencies by version (nested paths are refused, as above) |
| Size and speed | `tasks-server` with both databases, HTTP and TLS: 21 MB, one file. 40 clients, 2000 transactions that share rows: 1.2 s on PostgreSQL, 4.1 s on SQLite, none failed. One run on a shared machine |
| Compiled quantifiers and slices | `exists x <- xs` inside a loop, and recursion on `xs[1..]` without a `by method` loop, take quadratic time (slices copy). Fine for ten endpoints, not for data from outside |
| `decreases` in traits | Dafny has no order on values of a type parameter. A trait predicate over one needs `decreases action`, so that an implementation for a concrete type fits, and a class that is itself generic cannot implement it: so `RestServer` has one datatype for both kinds of service, not an adapter class |
| Fast CI | `lem test` per package compiled `plus-core` eight times. All tests are now compiled as one program, proofs of tests and examples are cached by a hash of their sources, and caches are also saved when a job fails |
| Third review (another model, 2026-12-27) | two reviewers read and ran the REST and database packages and the example. Their findings were checked before fixing them. **Wrong:** a forgotten transaction, or a `COMMIT` that failed, emptied a database in memory. `ServeHandler` could return while handlers still ran, which its proof of safety rules out. SQLite's 5 seconds of waiting were tried again five times. A left join was ordered differently on the two databases. `AddColumnStatement` made SQL that SQLite refuses. `PATCH` with `null` could not remove a value. A failed handler was not logged, and the infinite time of PostgreSQL was read as a date. **Too slow on large input:** `LikeText`, `OneOf`, the status and the list of problems of a request, the project list of the example, and its import, which overflowed the stack. **Weak:** the token was checked after the body was read; the scripts hid errors of `psql`. **Added:** `UserService`, `Editable`, a clean end after SIGTERM, migrations that are compared by their SQL, tests for all of these |
| The same review, not done | `Answers` stays documentation: checking it would need the statuses in the type of a service. CSV export does not escape formulas for spreadsheets, as that would change data that is imported again. A `500` has no CORS headers. The CI actions are named by tag, not by commit |

**Streams, more databases, tools for models, release** (2026-12-27)

| Topic | Finding |
|---|---|
| Fixed proofs | proofs over large tables of endpoints time out from about 16 endpoints on: one lemma for each part of the table, with `hide` for the others |
| Model Context Protocol | the beta 2.0.0b2 of the Python client wants `serverInfo` where the final specification does not have it, and falls back to an older version; 2.4.1 is right. An answer that is no object has to be wrapped for the older versions |
| Tools and safety | a tool call goes through `App.Enter`, as a request does. FastAPI's documentation says that there, dependencies of the router do not run for tools; here there is nothing to forget |
| MySQL | deadlocks are found at once; PostgreSQL waits for a second first. Two transactions that change the same rows in opposite order therefore wait long there, whatever the pause between attempts |
| Names | `Plus.Rest` and `Plus.Tables` both have `Ints`, `Created` and others: a module opens one of them |
| Native AOT | the build fails in a folder with a space in its path, with "Platform linker not found": `dafny-native.sh` builds elsewhere then |
| A new error constructor | adding `TooLarge` to `Client.Error` broke `http-get`, as it should. It was noticed only in CI, because only some parts of `check.sh` had been run |
| Fourth review (another model, 2026-12-27) | three reviewers read and ran the databases, HTTP, and REST with MCP, scripts, documents and skills. Their findings were checked before fixing them. **Wrong:** a tool call worked through its arguments before it looked at the token, in quadratic time, and a long list overflowed the stack and ended the server. A name twice in the arguments was taken silently. A page of another site could send a form to endpoints without a token. A tool that promises JSON but gets none now fails instead of leaving it out. Groups kept orders that some databases refuse; `COMMIT` by hand went unnoticed; an endless WebSocket goodbye could be lost at the end. `SendFile` called a `HEAD` request a failure, and Brotli ignored bytes after its end. **Too slow on large input:** cookies, forms, events, `Accept-Encoding`, sessions in memory. **Scripts:** `bench.py` without `wrk`, a MySQL address without a port, a release checked without databases |
| The same review, not done | `Running.Finish` still waits for a handler however long it takes: otherwise one could run after the database is closed. A second signal ends the process. JSON-RPC batches are refused, as only the version 2025-03-26 has them. The default of a `QueryOr` is not in the schema of a tool, as a reader can only read |
| A proof that needed luck, `ChildrenDifference` in `Plus.UiChanges` (2026-12-31) | it passed everywhere, and then ran out of time in CI after a merge. With other random numbers one of its 214 parts needed 11 million steps, and the others less than one. What the changes so far have done is now one opaque predicate, `Reached`, with a lemma for each step: 2 million at most, in three tries |
| Trial of the skills | an agent that knew nothing else wrote a service for lending books, and its proofs passed the first time. What had cost it time: no quick way to test, which `scripts/quick.sh` is now; ids beyond 64 bits, which gave a 503 (`Rest.Ids`); which lemma a rule of a body needs; and changing a row only if it is still as expected |

**Functions first: plans and `plus-web`** (2026-12-27)

| Topic | Finding |
|---|---|
| Codatatypes in C# | `x.Ask?` and `match` test the class of the object, and a lazy value has another one: always false. With one constructor there is nothing to test. Plans ended early because of it; only running them showed it, as the proofs are about the right meaning |
| Effects as values | lambdas cannot call methods, so a plan holds questions and functions of their replies. `Then` over 100,000 items needs no more stack, because loops ask for nothing once per item |
| `INSERT ... RETURNING` | gives rows and changes something: a statement with rows is not one that only reads. `Rows(..., changing := true)` says so |
| Types instead of proofs | what services relied on was "there is a user" and "not zero". `Me` and `Positive` say both with types, and the lemmas of `tasks-server` about its endpoints (some 60 lines) were not needed any more |
| Host names | the check of the host did not cover streams and WebSockets, so a page elsewhere could have read the news of a server without users. `Middleware.CheckedLive` closes that |


## 3. Design

1. **Functional core, imperative shell.** Library logic is pure Dafny over immutable datatypes. Effects go through
   few extern methods with honest contracts: `Result` everywhere, no exceptions crossing into Dafny.
2. **Small trusted base.** Each extern is a few lines of C# with a documented contract and a test.
3. **Target-neutral API.** Nothing in the Dafny-facing API mentions .NET, so another backend later means one more
   set of extern files.
4. **Endpoints are data:**

   ```dafny
   datatype Request  = Request(verb: Method, path: seq<string>, query: map<string,string>,
                               headers: map<string,string>, body: bytes)
   datatype Response = Response(status: nat, headers: map<string,string>, body: bytes)
   type Handler<Ctx> = (Ctx, Request) -> Response              // pure, total
   datatype Route<Ctx> = Route(verb: Method, pattern: Pattern, handler: Handler<Ctx>)

   const api := [ Route(GET,  P("/users/{id}"), GetUser),
                  Route(POST, P("/users"),      CreateUser) ]

   method Main() { Http.Serve(Config(port := 8080), api, initialCtx); }   // the only effect
   ```

   Routing, parsing, JSON coding and handlers are verified ("router is total", "status is in the declared set",
   "decode(encode(x)) == x"). The C# shell only moves bytes. `experiments/extern/stdin.dfy` already shows the
   shape with stdin in place of sockets.

### 3.1 Packages and modules (proposal)

Twenty-one Lemmata packages, so a command-line tool does not pull in HTTP, nor an HTTP client ASP.NET Core or a database. All Dafny modules sit under one root
module, `Plus`.

**`plus-core`** — pure Dafny, no externs, works on every backend

| Module | Contents |
|---|---|
| `Plus.Text` | **Done:** split (by character or predicate), join, words, trim, pad, repeat, find, replace, lines, count, index-of, starts/ends-with, ASCII case conversion |
| `Plus.Utf8` | **Done (added in Phase 1):** `Encode`, strict `Decode`, round-trip lemma |
| `Plus.Format` | **Done:** numbers to text with radix, fixed width and decimals; `{name}` templates. `Parse` reads back what it writes (proved). Padding is in `Plus.Text` |
| `Plus.Parse` | **Done:** `Nat`, `Int`, `Bool`, `Decimal` for amounts, radix 2 to 36, ranges and machine integers; errors say where parsing failed |
| `Plus.Sort` | **Done:** stable merge sort (`Sorted` with an order; `OnKey` and `Descending` instead of a `SortBy`), binary search (`Find`, `LowerBound`), `Distinct`, `Groups`, `Where`; all with correctness lemmas |
| `Plus.Url` | **Done:** percent-encoding, path segments, query strings, whole URLs, and where links lead (`Resolve`, and `Link` for pages of others); round-trip lemmas for each |
| `Plus.Json` | **Done:** `Parse`, `Write`, decoders with error paths, `Codec` for user datatypes. Proved: `Parse(Write(v)) == Success(v)` and `Decode(Encode(x)) == Success(x)` up to 512 levels and 1000 digits. Own parser instead of `Std.JSON` (section 2.5). Not done: indented output |
| `Plus.Csv` | **Done:** `Parse` and `Write` (RFC 4180) with any separator; `Parse(Write(rows)) == Success(rows)` |
| `Plus.Hex` | **Done** (planned as part of `Plus.Hash`; pure, so here): `OfBytes`, `ToBytes`, round-trip lemma |
| `Plus.Path` | join, parent, file name, extension. **Done**, plus stem and components |
| `Plus.Schema` | **Done (added in Phase 5):** typed JSON with rules, optional and default fields, all problems with their place, JSON Schema |
| `Plus.Toml` | **Done (Phase 15):** TOML 1.1 as `Json` or by a schema, and written |
| `Plus.Glob`, `Plus.Zone`, `Plus.Tar`, `Plus.Cache` | **Done (Phase 16):** patterns for paths; what clocks show in a time zone; archives in memory; the values that were used lately |
| `Plus.Date` | **Done (added in Phase 5):** calendar in UTC, RFC 3339 text; days, milliseconds and text convert back and forth (proved) |

**`plus-regex`** — pure Dafny (depends on `plus-core`). **Done (Phase 15)**

| Module | Contents |
|---|---|
| `Plus.Regex` | patterns: find, all, whole text, replace, split, groups. In parts: what a pattern means (`RegexRules`), its text (`RegexParser`), one step for all ways at once (`RegexSteps`), the table (`RegexTable`), the loop (`RegexScan`, `RegexRead`) |

**`plus-formats`** — pure Dafny (depends on `plus-core`). **Done (Phase 15)**

| Module | Contents |
|---|---|
| `Plus.Yaml` | YAML 1.2 as `Json` or by a schema, and written |
| `Plus.Xml` | XML 1.0 as a tree, read and written; also HTML, written only |
| `Plus.Markdown` | CommonMark with tables, as values and as safe HTML |
| `Plus.Dom` | HTML as browsers read it, CSS selectors, the text and the tables of a page. In parts: characters by name (`HtmlCharacters`), names of elements (`HtmlNames`), tags and texts (`HtmlTokens`), the tree (`HtmlTree`), `Selectors`, `HtmlWrite` |
| `Plus.SafeHtml` | HTML of others, with only what is allowed |

**`plus-crypto`** — depends on `plus-sys` and `plus-core`. **Done (Phase 17)**

| Module | Contents |
|---|---|
| `Plus.Passwords`, `Plus.Sealed`, `Plus.Signatures`, `Plus.Jwt`, `Plus.Codes` | password hashes; encryption; ES256 and RS256; tokens; codes of authenticator apps |
| `Plus.Crypto` | the functions of .NET below them |

**`plus-mail`** — depends on `plus-sys` and `plus-core`, no C#. **Done (Phase 17)**

| Module | Contents |
|---|---|
| `Plus.Mail`, `Plus.Quoted`, `Plus.Smtp` | messages as values and as lines; text as plain characters; sending |

**`plus-sys`** — thin C# externs (depends on `plus-core`)

| Module | Contents |
|---|---|
| `Plus.Console` | `ReadLine`, `ReadAll`, `ReadBytes`, `Write`, `WriteError`, `Flush`. **Done**, plus `ReadAllBytes`, `WriteBytes`, `WriteLine`, `WriteErrorLine` |
| `Plus.Env` | `Get`, `All`, `Args`, `Exit(code)`, `CurrentDirectory`. **Done** |
| `Plus.Files` | `ReadText`, `WriteText`, `Append`, streaming line reader/writer, `Exists`, `Delete`, `List`, `CreateDirectory`. **Done**, plus `ReadBytes`, `WriteBytes`, `IsDirectory`; streaming is `OpenRead`/`OpenWrite`/`OpenAppend` returning extern classes `Reader`/`Writer` |
| `Plus.Clock` | `Now`, `Monotonic`, `Sleep`. **Done** |
| `Plus.Random` | **Done:** `Bytes`, `Below`, `Uuid` from the operating system; a seeded pure `Generator`; `Shuffle`, proved to keep the elements. The UUID is here and not in `Plus.Hash` because it is random |
| `Plus.Process` | **Done:** `Run` with input, working directory, environment and timeout; output, error output and exit code. Not done: streaming |
| `Plus.Hash` | **Done:** SHA-256 of bytes and of files, HMAC-SHA-256, comparison of secrets |
| `Plus.Compress` | **Done (added in Phase 5):** gzip, zlib and Brotli, with a limit for what comes out |
| `Plus.Settings`, `Plus.Log`, `Plus.Terminal`, `Plus.Archive`, `Plus.Zones`, `Plus.Caches`, `Plus.Retry` | **Done (Phase 16):** what programs for the command line, and services, are made of |
| `Plus.Tcp` | **Done (Phase 17):** connections as bytes, with TLS |
| `Plus.Parallel` | **Done (Phase 18):** a function on all cores; tasks with effects, many at once or one beside the rest |
| `Plus.Shared` | **Done (added in Phase 3):** a value that threads share, changed one at a time; an invariant that every reader can rely on |

**`plus-web`** — web services from functions (depends on `plus-rest` and `plus-db`)

| Module | Contents |
|---|---|
| `Plus.Web` | **Done (Phase 6).** Endpoints that call functions, which return plans; users, errors, news over a WebSocket, serving |
| `Plus.Logins` | **Done (Phase 6).** Logins of browsers in the database, as plans |

**`plus-test`** — tests of web services (depends on `plus-web`)

| Module | Contents |
|---|---|
| `Plus.Test`, `Plus.TestRun` | **Done (Phase 14).** Scenarios as values: given, when, then; steps, checks and sites, and what tries them |
| `Plus.Like` (plus-core) | **Done (Phase 14).** What JSON should be like, place by place |
| `Plus.TestReport` (plus-sys) | **Done (Phase 14).** What a scenario prints, for plus-test and what comes after it |
| `Plus.TestExplore`, `Plus.TestShapes` | **Done (Phase 14).** Requests made from the schemas of the endpoints, and what is wrong with an answer |

**`plus-ui-test`** — tests of web pages (depends on `plus-ui`)

| Module | Contents |
|---|---|
| `Plus.PageTest`, `Plus.PageTestRun` | **Done (Phase 14).** Scenarios for pages: steps, checks and sites, and what tries them |
| `Plus.Seen` | **Done (Phase 14).** What a page shows as a tree, and how something is found there by its label, words or role |
| `Plus.PageStage`, `Plus.PageScreen`, `Plus.PageRules`, `Plus.PageBrowser`, `Plus.PageDriver` | **Done (Phase 14).** Where a scenario is played: the elements of a view, with what a browser does by itself, or a browser that Playwright drives |

**`plus-rest`** — REST APIs (depends on `plus-http-server`)

| Module | Contents |
|---|---|
| `Plus.Rest` | **Done.** `Api`, endpoints, inputs from path, query, headers and body, problem details; lemmas from readers and schemas to actions |
| `Plus.OpenApi` | **Done.** The OpenAPI 3.1 document and a page to read |
| `Plus.Actions`, `Plus.RestServer` | **Done.** `Service`, `New`, `App`: serves an `Api`, with `/openapi.json` and `/docs` |
| `Plus.Mcp` | **Done.** Endpoints with a `Tool` as tools for language models (Model Context Protocol), through the same checks |

**`plus-db`**, **`plus-sqlite`**, **`plus-postgres`**, **`plus-mysql`** — databases. The first has everything but the two `Open` methods, so a
program links only the database library that it uses

| Module | Contents |
|---|---|
| `Plus.Sql` | **Done.** Statements as data, with values apart from the text; quoting and `LIKE` with proofs |
| `Plus.Tables` | **Done.** Column types, tables, conditions with two truth values, queries, sums and groups, statements for changes and table definitions |
| `Plus.Plans` | **Done (Phase 6).** What to do with a database, as a value: put together from small ones, performed in one transaction, with proofs that some only read |
| `Plus.Db` | **Done.** `Database`, `Transaction`, `All`, `First`, `Insert`, `Update`, `Save`, `Transact`, `Migrate`; `Measured` for sums, `Read` for rows as a stream |
| `Plus.Sqlite`, `Plus.Postgres`, `Plus.Mysql` | **Done.** `Open` |

**`plus-redis`**, **`plus-mongo`**, **`plus-s3`** — servers of others. The first two depend on `plus-sys`, the third on `plus-http` and `plus-formats`. **Done (Phase 18)**

| Module | Contents |
|---|---|
| `Plus.Redis` | Redis and Valkey: values, limits, locks, messages, and every command; the protocol in C# |
| `Plus.Documents`, `Plus.Mongo` | conditions and changes as typed values; the database, over MongoDB.Driver |
| `Plus.Aws`, `Plus.S3` | signatures of requests; objects in buckets, no C# |

**`plus-http`** and, for the server, **`plus-http-server`** — the first needs only `plus-core`, the second `plus-sys` as well

| Module | Contents |
|---|---|
| `Plus.Http.Message` | **Done.** `Method`, `Headers` (case-insensitive lookup, with lemmas), `Request`, `Response`; helpers `TextResponse`, `JsonResponse`, `NotFoundResponse`..., body decoding. Named `Message`, not `Plus.Http`, because a nested module cannot import its parent. Status is a `nat`; `path` and `query` stay raw text so that a malformed path can be answered with 400. `JsonResponse` takes a `Plus.Json` value and `BodyJson` reads one with a decoder |
| `Plus.Http.Client` | **Done.** `Send(verb, url, headers, body, options): Result<Response, Error>`, `Get`, `Post`; HTTPS, timeouts, redirects |
| `Plus.Http.Router` | **Done.** Routes as data, path patterns with parameters, verified total dispatch; lemmas for route choice, 404/405, state invariants and status sets |
| `Plus.Http.Server` | **Done, HTTP and HTTPS, concurrent** (package `plus-http-server`). `Serve(config, routes, initialState)` — the only effectful call; `ServeWith` for any pure step function; `Start` in the background; `Listen`/`Accept`/`Reply` for your own loop; `ServeHandler` and `ServeWhile` for handlers with effects |
| `Plus.Http.Middleware` | **Done** (package `plus-http-server`). Log, checks, changes to responses, CORS |
| `Plus.Http.JsonClient` | **Done.** Requests and answers as typed values, with schemas |
| `Plus.Http.WebSocket`, `Plus.Http.Events` | **Done.** WebSockets for both sides, with rooms; server-sent events |
| `Plus.Http.Forms`, `Plus.Http.Cookies`, `Plus.Http.Origins` | **Done.** Forms with files, cookies, and which site a request comes from. Pure |
| `Plus.Http.Handling`, `Plus.Http.Assets` | **Done (added in Phase 10).** The trait of what answers requests, for servers and windows; the files of a page |
| `Plus.Http.Sessions`, `RateLimit`, `Compression`, `Transfer` | **Done** (package `plus-http-server`). Sessions of browsers, limits for each client, gzip and Brotli, files larger than memory |

**`plus-desktop`** — needs `plus-http` and `plus-sys`

| Module | Contents |
|---|---|
| `Plus.Desktop` | **Done (added in Phase 10).** Functions that a page calls and that return a `Task`; windows with a page in the web view of the system, events, dialogs, menus, tray, notifications, the GPU |
| `Plus.DesktopRules` | **Done.** Where a window may go, redirects, scripts, keys of menus. Pure |

### 3.2 Naming and API rules

| Topic | Rule |
|---|---|
| Root module | Everything nested under `Plus` (`Plus.Console`, `Plus.Http.Router`). Required, not only tidy: importing a top-level library module by its own name clashes (section 2.3) |
| Package names | Lowercase with dashes (Lemmata rule). Claim a `plus` namespace if free → `plus.core`, `plus.sys`, `plus.http`; otherwise `plus-core` etc. Availability not checked |
| Casing | Dafny style guide, as the bundled library: PascalCase for modules, types, functions, methods and constructors; camelCase for parameters and locals |
| Functions vs. methods | Pure code is a `function`, named as a noun or conversion (`ToText`, `OfInt`, `Parse`). Anything with an effect is a `method`, named as a verb (`ReadLine`, `Send`) |
| Conversions | `OfX` / `ToX` pairs, like `Std.Strings.OfInt` / `ToInt` |
| Errors | Always `Result<T, Error>` from `Std.Wrappers`, so `:-` works; `Result<(), Error>` when there is no value (not `Outcome`, section 2.5). One error datatype per area (`NotFound(path)`, `PermissionDenied(path)`, `Timeout`), not plain strings as in `Std.FileIO`. An error datatype built by an extern has at least two constructors (section 2.5) |
| Imports | Inside `Plus`, siblings are imported by short name (`import Text`); consumers write `import Plus.Text` |
| Trusted contracts | An extern with a postcondition carries `{:axiom}` and is listed in its module's `.md` and in section 2.5. No `assume`, no `{:axiom}` on anything with a body |
| Long inputs | Functions that walk a whole sequence get a `by method` loop and a long-input test; helper variables in those bodies that mention the specification are `ghost` |
| Exceptions | None cross from C# into Dafny; externs catch and return `Failure` |
| Bytes and text | Bytes are `seq<uint8>` (`Std.BoundedInts`); text is `string` with `--unicode-char` on; conversion between them is always explicit |
| Extern classes | One C# file per module, class named after the module plus `Externs` (`Plus.ConsoleExterns`), next to the `.dfy` in `src/` so Lemmata ships it. Shared conversions live in `Interop.cs`; .NET types are written with `System.` in full (section 2.5) |
| Tests and docs | Each module has `{:test}` examples and a short `.md`, as the bundled library requires of itself |
| Dafny version | 4.11.0, `dafny = ">= 4.11.0"` in each manifest; wrap bundled calls that change between versions |

## 4. Phases

### Phase 0 — Packaging and tooling
- [x] Repo layout: a `lem` workspace (`packages/lem-workspace.toml`) with `packages/plus-core` and
      `packages/plus-sys` (each `lemmata.toml`, `src/`, `tests/`), plus `examples/`; `sources/` stays reference
      only. `packages/plus-http` joined with Phase 3.
- [x] **Lemmata spike** (section 2.3): passed. Library code reaches consumers as Lemmata packages.
- [x] Make `scripts/dafny-native.sh` lem-aware: `lem restore --source`, then build from `src/` + dependencies
      (section 2.1). Registry dependencies under `deps/` are handled too, tried with one small package.
- [x] Choose the Dafny version to target: 4.11.0, decided by the owner. The move from 4.10.0 needed no change in any
      `.dfy` file.
- [x] Single-executable build: `scripts/dafny-native.sh` (section 2.1). Extend later: `--library`, a `lem` task.
- [ ] Fix verification options for the library (start from the bundled library's `dfyconfig.toml`). So far only
      `standard-libraries = true` and `unicode-char = true`; the stricter options are not chosen yet.
- [x] Test harness: `{:test}` methods under `lem test`, run in CI on Dafny 4.11.0. `.github/workflows/ci.yml` runs the
      five parts of `scripts/check.sh` side by side and proves and builds only what changed; `full.yml` repeats
      everything from scratch once a week. The externs are tested through Dafny (no separate C# tests).

Module contents are listed in section 3.1.

### Phase 1 — Everyday I/O (`plus-sys`, first part)
- [x] `Plus.Console`, `Plus.Env`, `Plus.Files`, `Plus.Clock`; `Plus.Path` and the `Plus.Text` basics they need
      from `plus-core` (plus `Plus.Utf8`). Each has a `.md` next to it.
- [x] Acceptance: `wc` and a JSON-lines filter as AOT binaries: `examples/wc`, `examples/jsonl-filter`. (A `grep`-like example
      was planned as well and dropped: it would have shown nothing new.)
- [x] Throughput: `wc` profiled and made 13 times faster in pure Dafny (17.7 s to 1.3 s for 10.8 MB, section
      2.5); no extern fast path was needed. `jsonl-filter` was bounded by `Std.JSON` until Phase 2.

### Phase 2 — Data (`plus-core`, rest of `plus-sys`)
- [x] `Plus.Text`, `Plus.Format`, `Plus.Parse`, `Plus.Sort`.
- [x] `Plus.Json` with the round-trip lemma; `Plus.Url`; `Plus.Csv`; `Plus.Hex` (added).
- [x] `Plus.Random`, `Plus.Hash`, `Plus.Process`.
- [x] In use: `http-notes` and `jsonl-filter` moved to `Plus.Json`; new examples `csv2json` and `sha256`, all in
      `scripts/check.sh`.
- Left out on purpose, until something needs them: indented JSON, dates in `Plus.Format`, floating point,
  streaming in `Plus.Process`, password hashing. `Plus.Process` is tested on Linux only.

### Phase 3 — HTTP (`plus-http`)
- [x] `Plus.Http` types and helpers; pure header and path-pattern matching (`Plus.Http.Message`, `Plus.Http.Router`).
- [x] `Plus.Http.Client` over `HttpClient`, HTTPS included. HTTPS was checked by hand against a public site, not
      in `scripts/check.sh` (which must not need the network). Streams of any length came with Phase 5.
- [x] `Plus.Http.Router` with totality and status-set properties (`Dispatch` is a total function;
      `DispatchPreserves`, `RunPreserves`, `DispatchAnswersWith`).
- [x] `Plus.Http.Server` extern: `HttpListener` first, then replaced by Kestrel for TLS and concurrency (section 2.5).
- [x] Effect story for handlers: pure functions over a state the server keeps, or a `Handler` whose method can have
      effects. Both run in parallel. `Handle` has no `modifies` clause, so Dafny itself rejects a handler that changes
      an object it did not make; shared state goes through `Plus.Shared` (a cell with an atomic `Update`) or a database.
- [x] Acceptance: a verified CRUD example served over HTTPS as an AOT binary, load-tested: `examples/http-notes`,
      in `scripts/check.sh`; the load test was run by hand (section 2.5).

### Phase 5 — Web services and databases (added on the owner's request, done before Phase 4)
- [x] `plus-rest`: endpoints as data, in the spirit of FastAPI. Typed inputs, all problems of a request at once as
      problem details, OpenAPI 3.1 and a documentation page from the same table; a service states what it takes for
      granted, and the inputs are proved to check it.
- [x] `Plus.Schema` (typed JSON with rules, one value for reading, writing and JSON Schema) and `Plus.Date` in `plus-core`;
      `Plus.Http.Middleware`; `Plus.Http.JsonClient`.
- [x] `plus-db` with `plus-sqlite` and `plus-postgres`: typed tables, queries with joins, transactions that start again
      after a conflict, migrations. Proved: values never become SQL text, quoted names are one name, rows are read back
      as they were written. One test suite runs on both databases.
- [x] Acceptance: `examples/tasks-server` (REST, SQLite or PostgreSQL, tokens, CSV export and import, OpenAPI) and
      `examples/tasks-client`, both native, with the JSON of both in `examples/tasks-model`; the same transcript on both
      databases in `scripts/check.sh`, with parallel clients and a restart.
- [x] What was left out at first, added on the owner's request (2026-12-27): MySQL; sums, means and groups; rows and bodies as
      streams; WebSockets and server-sent events; compression; rate limits; forms with file uploads; cookies and sessions.
- [x] `Plus.Mcp` (added on the owner's request, after FastAPI): endpoints as tools for language models. Tried with the official
      Python client, 1.30 and 2.4.1, in all versions of the protocol that it speaks.
- Left out on purpose, until something needs them: OAuth, HTTP/3, other databases, resources and prompts of MCP.

### Phase 6 — Functions first (added on the owner's request, 2026-12-27)
- [x] `Plus.Plans`: what to do with a database as a value. A codatatype, so that plans can be put together and there can be proofs about them.
- [x] `plus-web`: an endpoint names a function; its result is the answer and the documentation. No datatype of actions, no `match`, no
      lemma that they fit. `docs/decisions/plans.md` has the reasons and what was rejected.
- [x] One kind of schema for bodies and parameters; `Me` for the user; types that keep what was checked (`Positive`, `Refined`).
- [x] `split-bill`, the template and `tasks-server` rewritten. The transcripts of the sessions are the same but for one message, which is better now.
- [x] Two reviews by another model. Each finding was checked before fixing it. **Wrong:** the limit on new accounts of `tasks-server` looked at the path as
      text, so `/accounts/` went around it (now `.Limited(...)` at the endpoint, which also counts calls of its tool); `/projects` was quadratic
      in the number of projects (40,000 took 38 s and 8 GB); a WebSocket of the feed went on after the user had logged out; an API with `Me` and a
      server that knows no names answered 401 without saying why (now a mistake at the start); `Change` with nothing to change said that no row was
      there; the log left out what the database refused. **Hard to use:** `Need`, `Always`, `Invalid` and `Delete` of `Plus.Plans` were names
      of other modules too (now `OrStop`, `AsksOnly`, `NotValid`, `DeleteWhere`). **Added:** `plan.And` and `plan.As`, `Paged` with `Pages`,
      `MustChangeOr`, `Refused`, `site.Ask` for tests, headers of `Returns`, `Logins.EndAll`, more lemmas about plans.
- [x] `/code-review` after that: every login deleted old ones with a scan of the table, so that people who logged in at the same moment were in each
      other's way (now one login in 64 does it, with an index); the check of an open feed counted as use of the login, which so never ended (now
      it only looks: `PerformWith(..., keeping := false)`); a parameter with the schema of a list was accepted and could never be read (now a mistake at
      the start).
- [x] `/security-review`: nothing of high or medium weight found, by reading the code (sessions, cross-site requests, MCP, feed, accounts, SQL).
- [x] Schemas and tables say for each field where its value comes from (`from := (n: Note) => n.id`, `Id.From(...)`), and `ObjectN` and `TableN` ask
      for a proof that `make` gives the value back. Before, two fields of one type could be mixed up unnoticed. It refused the table of
      `Plus.Logins`, which kept the user twice.
- [x] Schemas and tables come from annotated datatypes: `tools/dafny-plus`, a program in Dafny, writes `Model.derived.dfy` with a lemma for each. Why, and what else
      was tried (a builder, one function for all fields): `docs/decisions/derived-code.md`. What was learned: Dafny keeps attributes of datatypes,
      constructors and fields, and checks neither their names nor their arguments; two fields with the same name in JSON pass `NoteSchema()`, and only its lemma
      refuses them, which nobody had written by hand for the template and the task list. For a builder, the condition of `Make` has to be a predicate with a
      name: as a quantifier in `requires`, Dafny 4.11 fails with "quantifiers are not allowed in triggers".
- [x] Reviews of that by another model, `/code-review` and `/security-review`. **Wrong without a word:** notes that did nothing (`{:between}` on a row without JSON,
      `{:time}` with `{:between}`), `{:unique false}` was unique, `{:most}` counted for inner lists too, a verbatim text could hide a datatype. **Refused
      by Dafny, in code that the user did not write:** types of other modules, nested modules, a constructor called `None`, comments in notes.
      **Lemmas:** `JsonOfIsCorrect` was missing, and a lemma with `{:stored}` asked for something that nobody had shown to be true; now the
      sample and the task list prove theirs. The security review found nothing of high or medium weight.
- [x] A .NET tool for projects without a checkout, `dafny-plus`, with the commands `derive`, `verify`, `test` and `build`: `scripts/pack-tool.sh`, tried in
      `scripts/check.sh`, not uploaded. The other ways are in the decision. The last three were shell scripts (`quick.sh`, `dafny-native.sh`) and are now
      Dafny. What that showed: `Files.Delete` refused a link to a folder that is not empty instead of removing the link, and a method called `Dafny`
      does not compile, because the C# name hides the one of the runtime.
- [x] The five uses of annotations of section 5, point 8. What was learned: Dafny does look up names in the arguments of an attribute on a datatype (not on a
      field), so `{:changes "TaskChange"}` is a text; `CaseOf` needs the type of a tuple written out before `a.1.0` is known; an equality of `()` needs a `match`.
      One lemma for all constructors compares each with each other: with 15 it took 34 s, and passed only on an idle machine. Now `derive` writes a
      lemma for each, and a function that numbers them: the most expensive one needs a twentieth of that.
      The client of the task list went from 391 lines to 271. What changed for its users: `/live` sends `{"type":"added","id":7}`, `watch --count 4`
      instead of `watch 4`, and the exported CSV has all fields of a task.
- [x] `Input1` ... `Input8` are gone: `Path("id", Ids()).And(Body(...)).To(Change)`. The types are checked as before,
      and nobody counts inputs. `Inputs2` ... `Inputs8` are still there inside, since a function of two parameters is not one of a pair.
- [x] Found by CI, on a slow machine: 16 clients that add tasks at once got 503 on PostgreSQL. It was so before, too. Two causes: the task was read again after
      it was added, which collides with every other new row, and five attempts were over after some 75 ms. With commits of 30 ms, 86 of 240 were refused; now
      none, nor with 100 ms. `commit_delay` and `commit_siblings = 0` make a fast PostgreSQL slow enough to see it.
- [x] Reviews of the last points by another model and `/code-review`, after they were merged. **Refused by Dafny, in derived code:** an `Option` of a datatype with
      several constructors, and what its lemma asks for of other modules; a field of a type from `Plus.*`; two constructors with one name; a datatype that
      contains itself (the last two are errors of `derive` now). `{:changes}` took any datatype with that name; now the one that Dafny would mean.
      **Commands:** 100,000 arguments took 45 s; `add --help` was an error; `copy FILES ... FOLDER` could not be given; two options with one name are
      a mistake now; `AddTask` is `add-task` and `userID` is `--user-id`. **Rows:** two columns with one name, and cells without a column, were ignored.
      **REST:** the default of a parameter was not in OpenAPI and MCP; one parameter for two inputs is a mistake; `TwoRead` to `EightRead`, since `BothReads` alone
      did not prove a rule through `To`. **Transactions:** not tried again after ten seconds; before, it could be about 20.
      What was learned: a lambda over a nested pair needs its type written out, and functions for its halves instead make the proof 17 times as expensive.
- [x] Found on the way: the result of a tool (MCP) whose answer can be `null` had the schema of a `result`, and came without one when it was an object.
- Not done from the reviews: a chain of `Then` nested to the left takes quadratic time (documented; `ForEach` and `Fold` do not); the documentation of
  an endpoint does not know with which reasons its plan can stop, so `AnswersOnly(404)` is still written by hand.
- Ideas, not done: plans for calls of other servers
  (they would happen again when a transaction starts again); `RETURNING` for changes and deletes.
- Found on the way: in C#, Dafny 4.11 answers `x.Constructor?` wrongly for a codatatype with several constructors when `x` is still lazy
  (`is_Ask` tests the class of the wrapper). With one constructor, and the state in a datatype, it cannot happen. `CREATE TABLE` in a plan is refused on
  MySQL, where it would end the transaction.

### Phase 7 — Speed (added on the owner's request, 2026-12-28)
- [x] A baseline, and a way to compare: `benchmarks/functions` times some sixty functions at three sizes and shows how the time grows;
      `benchmarks/compare.py` runs the same four jobs in Dafny, C#, Go, Node and Python; `scripts/bench.py` stays for releases. Results: `docs/benchmarks.md`.
- [x] The functions whose time grew with the square of long input are repaired: CSV with many columns and `Rows` with many, `Schema.OfText` and `ToText`,
      the writers of JSON, URLs and SQL, `PercentDecode`, `Distinct`, `Merge`, cookies, `Path`. All of them keep the definition that they had; the loop is in `by method`.
      What is left: numbers of thousands of digits (limited to 1000 in JSON), `Text.Find` when the text nearly matches everywhere, and recursion over short lists,
      such as headers, parts of a form and the arguments of a command.
- [x] `Plus.Buffers`: a sequence that grows at its end, with two lines of invariant. `Text.CountWords` and `Utf8.Length`, so that `wc` makes no words.
- [x] `dafny-plus build`: fixed texts become fields (Dafny 4.11 makes them again at each use), .NET optimizes for speed, and its garbage collector does not work beside the
      program. It reads the C# token by token: a first version would have changed what looks like a text inside of `@"..."`.
- [x] SQLite: the writers of a program take turns instead of asking again and again, and the commands of a transaction are kept. The server has two threads for each
      processor, and more when handlers wait. A `SemaphoreSlim` was no good for the turns: its slowest took ten times as long as the usual one; strict order
      was fair and slow, since each turn waits until a thread is awake. Now a running thread may go first, for 10 ms.
- [x] `Csv.RowAt`: one row at a time. `csv2json` needs 52 MB instead of 274, and 0.29 s instead of 0.55.
- [x] A review by another model. **Wrong:** `PRAGMA busy_timeout` makes the SQLite of the NuGet package sleep a whole second at a time (it is built without `usleep`), so
      waiting for another program is a loop of our own now; the number of threads also grew when all handlers were computing; a request that came at the
      wrong moment could wait for the next one. **Slow:** texts with escapes in JSON (now 2.8 times as fast as before this phase), small objects, `Path.JoinAll`, a buffer that is emptied early.
      **Unfair:** the C# program for comparison had other settings, and opened its connections anew; with that repaired it is a third faster. **Not true:** that
      Dafny reads numbers of more than 32 bits from text; it does from 64 bits on. Garbage collection beside the program is back for servers: with much in memory, their
      slowest requests wait less than half as long, for some 3 % fewer of them.
- [x] The comparison with the old code was wrong at first: the benchmark counted as a server, so the old and the new one collected garbage differently, and one case failed
      in the old one because a form had too many fields. Measured again, both alike and in turns: `Csv.Parse` is 1.3 times as fast, not 3; JSON 2 to 35 times.
- [x] A proof that needs luck, once more: `ReadNumber` passed in `check.sh proofs` and timed out in `lem build`. With `hide` for three definitions that it does not need, it
      costs a hundredth. A Dafny error on the way: `match` with a pair inside of `Success((row, end))` can end in "undeclared identifier" while verifying; `:-` does not.
- [x] What was learned about the C# of Dafny is a table in the skill `dafny-proofs`. Two things that it said before were wrong: an index of type `int` is a
      problem, and so are quantifiers in compiled code.
- [x] Builds side by side on a machine that has downloaded nothing yet: each build has its own `TMPDIR`, and NuGet keeps its locks there, so two of them unpacked the
      same package into each other. It was noticed only in CI, where the changed files gave an empty cache. `dafny-plus build` sets `NUGET_SCRATCH` now, one for each user.
- [x] Many who write to one SQLite file: plans that have to wait share a transaction (`Database.Perform`), 2.3 times as many rows a second with 64 clients and
      four processors, 1.3 times with two. Two explanations of the slowness were wrong before the right one was measured: neither the
      threads of .NET that look for work nor the disk, but waking up the next thread at every turn. The first version could wait for ever, when a job asked for another
      one or when one before it did not end; reading the code again found it, not the tests.
- [x] Twice as fast? Another model looked for ideas, and most of them were tried. What `dafny-plus build` does now is in [tools/README.md](tools/README.md#what-build-does-for-speed): a class for
      sequences of our own, constants made once, short functions marked. Externs hand over arrays without copying them, text is encoded and decoded many characters at a time, `Files.Reader`
      and the console read lines from bytes, SQLite's rows come without the layer of ADO.NET, dates are calculated in machine integers, JSON goes into bytes at once (`Plus.JsonBytes`), and servers let 64 MB
      of new objects come together before garbage is collected. **Lists of a service are 2.6 times as fast, adding rows 3 times (with the point above), programs 1.6 to 2 times, single rows 1.4 times**; the numbers are in `docs/benchmarks.md`.
- [x] Another language for the critical parts, which was the question: no. See [the decision](docs/decisions/libraries-on-csharp.md).
- [x] `tools/sequences-check` does random things with sequences, with our class and with Dafny's, and compares. It found a crash at once: joining sequences of a class where some of a trait are
      expected. `DOTNET_GCgen0size=0x4000000` does nothing, and says nothing: it has to be `4000000`. A first conclusion, that its size does not matter, came from that.
- [x] A review by another model. One regression: `Console.WriteBytes` had become buffered, so a full disk was no longer noticed; it writes at once again, and `http-get` says so. The comparison of
      sequences has threads now, and showed that Dafny's own sequences crash where ours do not: `circles[0 := square]`, a sequence of a class used as one of its trait.
- Not done, as they gain little for what they cost: machine integers wherever a proof shows that they are enough (4 to 6 %, and a change in the compiler's output that is hard to trust), numbers
      as machine integers inside of JSON values, schemas that write without a JSON value in between (at most 10 % of a list), strings of one byte for each character (every extern would change). One request
      for one row spends half of its time in Kestrel, the kernel and in handing over between threads: twice as fast would need another server.

### Phase 8 — Tested from the outside before the first release (added on the owner's request, 2026-12-28)
With the skill [blackbox-qa](.claude/skills/blackbox-qa/SKILL.md): eight areas, a list of cases for each, a tester for each who knew the documents and wrote programs as a user would, and an oracle that is
not ours (Python, coreutils, curl, the RFCs). Whatever they found was seen twice before it was repaired, and has a test now where a test can see it.
- What is proved had no bugs against its specification. **What was wrong was next to the proofs**: C# externs, what a specification did not say, and what only happens between processes, over time, or in a native program.
- The worst ones:
  - *The hash of our own sequences* (phase 7) gave many texts of digits the same number, so that maps and sets of them were slow: the more, the slower. It mixes all bits now, a server has a random one, and `check.sh` counts how many
    different texts get different hashes.
  - *The same class was never tested with xunit away*: tests ran on .NET, and the native program is another one. `check.sh tests` now runs every test as a native executable as well. `And` with six and more inputs crashed only there: native code has no
    generic types that nobody named, and tuples in tuples made new ones. It has one flat type for each number of inputs now.
  - *A client that follows redirects took the secrets along*: `Authorization` and cookies went to another host. Redirects are our own code now.
  - *A session came back after a logout* when another request of the same browser was under way.
  - *Output was lost in silence*: a full disk, or a pipe that nobody reads, and the program said that all was well. `Files.Append` from two programs lost lines.
  - *A server had 5 s to end* after a signal, and cut downloads; it has 30.
- .NET hides things: it ignores SIGPIPE and programs that it starts inherit that; `FileMode.Append` only looks for the end once; `Path.GetFullPath` takes `a/link/..` to be `a`; `Dns.GetHostAddresses("0.0.0.0")` fails; a header with a line
  break is refused for some names and sent for others; the time limit of `HttpClient` does not count for the body.
- So do databases: `LIKE` of SQLite ends at U+0000, so that a search for that character found every row, and a `Delete` with it took them all; MySQL cuts spaces off a text that is too long, in strict mode too; a pool of connections does
  not know that the server was started again.
- A result that can be ignored is ignored, also by us: `var _ := Console.Flush();` in four programs lost the news of a full disk. `Console` says it at the end now, whatever the program did with the result.
- The examples are read as models, so they were tested like the packages: `wc` needed nine bytes of memory for each of a file, and counts piece by piece now, with a proof that this is the same.
- `dafny-plus` read a small part of TOML, and silently took the rest for something else: an option with a number was ignored. It reads TOML now (`Toml.dfy`), and says the line of what it does not take.
  Searching for a piece of text in generated code finds it in the texts of the program too: every change goes token by token.
- **Proofs passed by luck.** One in ten runs of `PutPart` ran into the time limit, which a user would have seen as a package that does not install. `scripts/flaky.sh` proves everything several times with other random numbers.
  What helps is always the same: a loop in a method of its own with a small contract, and a fact about sequences in a lemma of its own (`OneMore`), where the solver sees nothing else.
- **Repairs can be slow.** Two of them made services 17 % slower, with a large buffer for each request and one for each line of the log, and all tests passed. Measuring before and after, in turns, found it; `perf` with an
  executable that keeps its symbols (`-p:StripSymbols=false`) found the line.
- The review afterwards found three repairs that were half done: options of a project lost against those of the tool, PostgreSQL's pool was not emptied (`ClearPool` does nothing for a data source), and a check that could not fail
  (`yes | head` under `pipefail`). **See a new check fail once, with the old code, before trusting it.**

### Phase 9 — What phase 8 had left (added on the owner's request, 2026-12-29)
- [x] *Long lists.* `Continued(query, after, size)` goes on from the last row instead of counting rows, so half a million rows in, a part takes 0.05 to 0.4 ms and not 20 to 4000. The condition that one would write first is slow on two
      databases, and row values on the third ([measurements](docs/decisions/databases.md#how-a-place-in-a-list-becomes-sql)). Proved: the parts are the list. `Paged` stops at 100,000 rows.
- [x] *A `COMMIT` that hides.* The words of a statement are read as the database reads them, behind comments, and then the database is asked: the authorizer of SQLite, the state of the connection of PostgreSQL, a savepoint in MySQL.
      A procedure of MySQL gets past that, and `Finish` tells. The review found that a connection could still go back to the pool in a transaction that `CALL` had left open, or a comment with a `\r`; that is asked now too. Microsoft.Data.Sqlite says nothing when the second statement of a text fails; the tests found that.
- [x] *Builds at the same time.* Each has its own folder, with a lock that the system takes back when the program dies. After `kill -9`, the `dafny` that it had started went on and wrote into the folder that was swept away: so folders without
      a lock are left over too.
- [x] *No memory left:* one line and exit code 137, and not the message of .NET. A program cannot do more: whatever it does next needs memory as well.

### Phase 10 — Desktop programs (added on the owner's request, 2026-12-29)
"Similar to wails or pywebview. It should support native webviews and gpu." Two programs of the owner were the measure for what is needed: one with pywebview, one with Wails.
The choices are in [the decision](docs/decisions/desktop.md).
- [x] `plus-desktop` for Linux, Windows and macOS, `Handling` and `Assets` in `plus-http`, `[embed]` and `build --source` in the tool.
- [x] `tools/desktop-live`: real windows and a page that tries 50 things, for each choice of GPU, on three systems in CI.
- [x] `examples/stargazer`, driven with a simulated hand (`xdotool`): dialogs, downloads, links, full screen, two windows.
- [ ] On a machine with a real GPU: nobody has looked yet. CI and cloud sessions have only software for that.
- [ ] Not here: the GPU from Dafny itself, without a page. Menus, tray, notifications and installers came with phase 11.

What was learned:
- **WebKitGTK ends the program** when one reads the body of a request that is a `Blob` or a form with a file (`webkit_uri_scheme_request_get_http_body`, 2.52). A script in the page turns such bodies into bytes first.
- It calls every GPU "Apple GPU", against tracking. The real name is in `webkit://gpu`, a page that is loaded unseen.
- Closing a window inside of one of its own signals is a crash some time later: it is put behind the event that is being handled.
- **A code review and a security review** (2026-12-29) found 23 things, 21 of them fixed. The worst: .NET takes `messages.de.json` for a library for German and leaves it out of the
  program; a window that opened while the first one closed kept the program from ending; a page of another site, allowed by `origins`, could reach the handler with a
  picture or a script, as such requests do not say who sends them; and on macOS an open dialog stopped the whole page. Each has a check with real windows now.
  Not changed: links in the folder of `[embed]` are followed, as building a project runs its code anyway; and a page can start the mail program with a filled in mail, when the user clicks.
- **Delegates need `[UnmanagedFunctionPointer]` under Native AOT** when they reach C as a `Delegate`: everything worked with `dotnet run`, and the executable stopped at the first signal. So try the executable, always.
- **macOS tells that a window closed one step later than the others.** The end of the program did not wait for it, so `Run` of a second window could wait forever. The check for windows that
  come late found it, and only in some runs: run such checks more than once.
- `xvfb-run` sets a variable `ARGS` for the program that it starts.

### Phase 11 — Desktop 0.2 (added on the owner's request, 2026-12-30)
"There are no custom menus, tray icons, notifications or installers yet, and no WebGPU on Linux. Well let's try adding those." And: `Handle` as a function, a nicer syntax, React and TypeScript, and to be as
fast as others.
- [x] Calls: functions with `{:call}` that return a `Task`; `Play` for tests, `AsksOnly` for proofs.
- [x] Menus, tray, notifications, a question before closing; `dafny-plus package` for `.deb`, `.dmg` and `.msi`; WebGPU on Linux in an installed Chromium.
- [x] Pages with a `package.json`: `[embed] from`, `types`, `dev`; templates for TypeScript and React.
- [x] Benchmarks next to Wails 2 and 3, Tauri, Electron and pywebview: [desktop](benchmarks/desktop/README.md), results in [DOC-003](docs/benchmarks.md). First of those with the web view of the system in the start, memory and calls; behind
      Electron in the start and calls, and behind Tauri, Electron and Wails 2 in large JSON.
- [ ] Not here: automatic updates, signed installers, `package` on Windows itself.

What was learned:
- **Half a second of every start on Linux was a wait of GTK** for the first picture of a page that had not been asked for yet. Nothing is drawn now until the page begins to come.
- **Without a GPU, WebKitGTK put pages together as if there were one,** with the processor doing its work: 90 MB more, and a later start. `Auto` paints directly there now.
- **A message with an answer** (`register_script_message_handler_with_reply`, WebKitGTK 2.40) takes 150 µs, a request 250 µs. Most of either is changing threads and processes, not the program.
- **The message channel of WebKitGTK is open to frames of other sites**, so whoever listens has to ask who speaks.
- .NET puts arrays of 85,000 bytes and more on a heap of their own, and each 3 MB of them cost a collection of 3 ms: large answers are written into memory of the system.
- A codatatype for tasks can have one constructor only, for the compiler of Dafny; a member of `Task<T>` that returns a `Task<Result<T, ...>>` never ends Native AOT's compiler.

### Phase 12 — Pages in Dafny (added on the owner's request, 2026-12-30)

- [x] `plus-ui`: views as functions with hooks, HTML and CSS as values, requests as tasks, tests without a browser. Proved: the page shows the view of its state ([DOC-015](docs/decisions/pages.md)).
- [x] `dafny-plus`: `[page]`, `build` to one `index.html`, `dev` with the page built again after each change.
- [x] Measured next to React, Svelte, Vue, Preact and Solid with the table of js-framework-benchmark ([DOC-003](docs/benchmarks.md)).
- [x] Template `page`; `tools/page-live`, which compares pages and values in Chrome with .NET.
- [x] Pages can be tested with Playwright, added on the owner's request: `e2e` in the template, and `tools/page-events`, which tries roles, labels, forms, addresses, faked servers and clocks.
- [x] `/security-review` and `/code-review` by another model. **It could prove `false`:** `Pack` promised its value back for every type, also for functions from `Any`. **Did not work:** a box with `BindTick` never
      got ticked, as the browser tells of one tick three times; a field with only `OnChange` lost its letters; a timer and an event with the same name; `Go` in a page from a file. **Wrong without a word:** a function in a
      function with two outer values, which the smaller script worked out only once. **Not safe:** `SCRIPT` and `srcDoc` in capitals, and values of CSS that ended a rule. Each has a test now.

What was learned:

- Dafny's JavaScript is correct and about ten times as slow as it could be. Nearly all of that is its numbers (an object each), its texts (a list of objects) and its sequences, and not the shape of the code. So it was enough
  to replace the runtime and to rewrite how it is called.
- To compare two pages is not what takes the time; to make them is. What helped most: rows that are not worked out again (`Cached`), attributes that are the same object each time, and copies of elements that the browser makes
  with `cloneNode`.
- `--standard-libraries` costs 8 s of every command, since Dafny reads and resolves all of it. With only the modules that a program uses, `verify` and `dev` take half the time. .NET's profile-guided optimization
  makes Dafny a third slower than without (`DOTNET_TieredPGO=0`).
- 400 random pages and thousands of values were the same in Chrome, and still a box could not be ticked: no test had clicked in a real browser. Clicks that a script makes would not have found it either, since
  the browser does other work in between only for real ones.
- An axiom about every type is about types that contain the axiom's own. Try to prove `false` from each.
- Chrome for Testing runs experiments that people do not have: one reads broken CSS in another way, and hid a hole. `--disable-field-trial-config` turns them off.
- **js-framework-benchmark collects garbage before each step, and the browser forgets then how it ran the code.** So a small change is timed with cold code: its cost is how many different functions it touches, not how
  many rows there are. Fewer steps on the way of one event (a comparison as an operator, no buffer for one child, an element that is the same object asked once) took a third off the script of an update; the
  rest of the distance to Svelte and Solid is that a view is made again and compared.
- What is left to try: an item in a patch for "these n stay as they are", which would make moving two rows cheaper; and less work with sets and maps for each event in `UiPage`.
- Git ignored the `.js` files of the package, because `.gitignore` left out what `dafny run` writes. Look at `git status --ignored` after adding a new kind of file.

### Phase 13 — A desktop program in Dafny only (added on the owner's request, 2026-12-30)

- [x] `[page]` in a project with a `Main`: `build` embeds the page, `dev` shows both, `derive` writes the calls for the side of the page.
- [x] `examples/jars`, with its sums proved, tests for both sides, and a hand on the keyboard in `scripts/sessions.sh`.

What was learned: what a page and a program share has to be in modules that import neither. A message of the desktop that cannot be shown must not make what was done look undone.

### Phase 14 — Tests as given, when, then (added on the owner's request, 2026-12-30)

- [x] `plus-test`: scenarios are functions that return values, tried in the program or on an address ([DOC-016](docs/decisions/scenarios.md)).
- [x] `derive` writes the `{:test}` methods: `{:scenario}`, `{:cases ...}` with values or the name of a list, and `{:site}`, which says once where all of them are tried. Cases that are missing are an error.
- [x] `Explore`: valid and invalid requests from the endpoints' schemas, as Schemathesis does. 60,000 of them found nothing in `examples/tasks-server`.
- [x] Used by the template for services and `examples/tasks-server`; `examples/smoke` is a native program that tries a running service.
- [x] `plus-ui-test`: the same for pages of `plus-ui`, without a browser and, with `dafny-plus test --browser`, in one. It replaces `Plus.UiTest`. Used by the template for pages and by Jars. Firefox and WebKit are not tried yet.

What was learned:

- An endpoint of `plus-rest` does not have the type of what it reads, so `Call(AddNote, NewNote("milk"))` cannot be: `Call(AddNote).Json(NewNoteSchema(), NewNote("milk"))` checks the schema when it runs.
- Dafny keeps any argument of an attribute, also a list of tuples, so cases can stand next to the scenario that they are for.
- A test can lie by not looking: a `When` without a `Then`, a field that is "not there" because its name is wrong, a check of the wrong kind of nothing. Each of these is an error now.
- What asks everything must not ask a service that somebody uses. `Explore` and `Remote` were both fine, and not together, so an address has to be said to be for tests.
- To know a page without a browser and in one, make both into one tree and look at that. What differed at first was the time: a page in a browser had today, and the other one 1970.
- What a browser does by itself is most of the difference: a field that is needed stops the form, `change` comes when somebody leaves the field, back from another load is a load. Ask a real one which events come, in which
  order, and try each scenario both ways; reasoning alone was wrong several times.
- A label, its words and its field are one thing for people and three elements for a program: `Click("Call Ana")` has to mean the same for all.
- `ToText` of `Plus.Sql` was proved or not by luck: 3 to 44 million steps of the solver, depending on its seed. With a name for what is still to come and `{:isolate_assertions}` it is 1.4 million at most.
- `Schema.Refined` was luck as well, and a new module in `plus-core` was enough to break it. As a lemma about two named functions it takes 0.33 million steps with each of 12 seeds, instead of 20 million or no end.

### Phase 15 — Formats of text (added on the owner's request, 2026-12-31)

The owner asked for all that is useful to anyone who writes Dafny, for the command line, the web, the desktop and services. In parts, each a pull request: formats of text (this one), then programs (settings, log, terminal, archives, time zones),
services (encryption, signatures, mail, schedules), and connectors (Redis, MongoDB, S3).

- [x] `Plus.Regex`, `Plus.Toml`, `Plus.Yaml`, `Plus.Xml`, `Plus.Markdown`, with the official suites of their formats and next to other readers.
- [x] `benchmarks/formats`: the same next to Node, Python, Go and .NET.
- Left out: reading HTML (it came in phase 19), looking ahead in patterns, YAML's tags of one's own.

What was learned:

- A pattern in linear time, with groups, and proved: the ways to match are kept in the order in which they would be tried, and a table remembers what was seen before. The proof is about one step for a list of ways, and never about the text of a pattern.
- Two functions that call each other, one for a value and one for a list of them, are not a loop in C#: a long list overflowed the stack in the first YAML, XML and TOML. Now the list gets the function for one element as a value.
- A random comparison with two other libraries, instead of one, says who is wrong. For Markdown 399 of 546 differences were those of the other library.
- Dafny 4.11 forgets a part of the result in some recursive functions when it makes C#, and `a && F(i + 1)` is a recursion there. No proof sees that, and a test only by luck. `scripts/check-compiled.py` reads the C# and names both; each recursion that stays is in it, with the reason.
- The two reviews found what the proofs do not say: slow patterns, stacks that overflow, short texts that become huge. The lists of inputs made for that are in the tests now.
- For HTML the strongest statement was the simplest one: read it again, and it is the tree that was written.

### Phase 16 — Programs (added on the owner's request, 2026-12-31)

The second part of what phase 15 began: what programs for the command line, and services, are made of.

- [x] `Plus.Settings`: a datatype from a file, the environment and the command line. `Plus.Log`, also for `Plus.Web`. `Plus.Terminal`: colours, tables, progress, questions.
- [x] `Plus.Archive` with `Plus.Tar`; `Files.Below`, `About`, `SetModified`, `SetExecutable`; `Plus.Glob`.
- [x] `Plus.Zone` and `Plus.Zones`; `Plus.Caches` with `Plus.Cache`; `Plus.Retry`.
- Left out: archives beyond 4 GB or larger than the memory, zip with passwords, menus that move with the arrow keys.

What was learned:

- The first cache was a real LRU: it looked for the oldest use by counting on from the last one, and after many hits on few values that is a long search at one moment. Two halves, where the young one takes the place of the old one, need no search, and a proof of half the size.
- For archives and terminals, the useful theorem is about strangers: no name leads out of the folder, no text brings a code.

### Phase 17 — Services (added on the owner's request, 2026-12-31)

The third part: what services need beside a database.

- [x] `plus-crypto`: passwords, encryption, signatures, tokens, codes.
- [x] `Plus.Tcp`; `plus-mail` on top of it. `Plus.Base64`.
- [x] `Plus.Cron`, and `Plus.Jobs` in plus-db.
- Left out: Argon2 (it needs a library that .NET has not got), Ed25519, reading mail, pictures of QR codes.

What was learned:

- **Proofs about mail are about the reader.** "No line break gets in" is easy to say and not what matters. The lemmas say which headers and parts a program sees that reads the lines as the standard says.
- **Jobs: one thread talks to the database, the others work.** At first each thread took and finished its jobs in transactions of its own. With several threads they got in each other's way, PostgreSQL did 400 jobs in a second,
  and more threads made it slower. With one thread that takes and finishes many at a time, each in one statement, it is a hundred times as much.
- **A lease is a promise about others.** "Longer than any job takes" was in the documents, and nobody knows that number. Now the thread that talks to the database renews what is being done, so a job can take hours, and a program that is gone is noticed after a minute.
- Both reviews by another model found true things here again: a program with fewer schedules threw away those of others, a server could hold a client with one byte now and then, and tokens of others with fractions of a second were refused.
- **A lemma that quantifies in a quantifier** can make Dafny write Boogie code that Boogie refuses ("undeclared identifier"). The inner one as a predicate of its own helps.
- The C# of Dafny does not compile when a class has a field of a generic datatype such as `Queue<T>`; in an `Option` it does. And a module with a `Main` must not be called `Main`.

### Phase 18 — Connectors (added on the owner's request, 2026-12-31)

The fourth part. The owner's advice: connect to such servers, and do not rebuild them in Dafny.

- [x] `plus-redis`, for Redis and Valkey.
- [x] `plus-mongo`.
- [x] `plus-s3`, with signatures that are proved to be for one request.
- [x] `Plus.Parallel`, and `Files.DeleteFolder` and `MakeTemporary`, which were missing on the way.
- Left out: clusters of Redis whose servers divide the keys, change streams and files (GridFS) of MongoDB, uploads to S3 in parts and versions.

What was learned:

- **Measure the library before you wrap it.** The usual client for Redis in .NET puts all calls on one connection and wakes up other threads for each. That is made for thousands of calls at once, and one after the other a call took 113 µs, more than twice that of Node.
  A connection for each caller, and the thread that asks also reads the answer: 55 µs, or 11 with sixteen callers at once, with 500 lines and nothing to install.
- **Whether a query is safe can be a lemma.** "The text of a user never becomes `$gt`" is that two different conditions are never sent as the same document.
- **Portions have two costs.** With all documents as JSON at once, collecting garbage took a third of the time. With a thousand at a time, waiting for the disk of the server took more than it saved. Ten thousand were best.
- **Read all answers, also after an error.** In a pool, what one call leaves unread is the answer that the next one gets. A test with one wrong command and 20,000 after it finds this; one with three commands did not.
- **What a library calls "dispose" may dispose of nothing.** The driver of MongoDB keeps connections, and the threads that look after a server, also for addresses where nobody ever answered. Counting them from outside showed it.
- **A socket does not know what TLS has read already.** Asking it whether a message has come was wrong once two came at the same time.
- An object in S3 that says it is compressed came back decompressed, as from a page: right for browsers, wrong for files. And a server that a test needs can go away: the images of MinIO did, that week.
- S3 needs no library: with an HTTP client that sends files as a stream, a signature and a reader for XML there were 400 lines left to write.

### Phase 19 — HTML of others (added on the owner's request, 2026-12-31)

The last part: what programs need that read pages, or show what others wrote.

- [x] `Plus.Dom`: reading as the standard says, with the official suites; CSS selectors, proved to find exactly what they describe; text and tables.
- [x] `Plus.SafeHtml`, proved about what a browser reads in the result, and tried in Chrome.
- [x] All 2125 names of characters, in Markdown too.
- Left out: `:has()`, comments and doctypes in the tree, pages that are not in UTF-8.

What was learned:

- **Say the statement about the reader and not about the writer.** Cleaners of HTML are broken by texts that they and the browser read in two ways. "The result, cut into tags as a browser does it, has only allowed tags" leaves no room for that, whatever the cleaner does inside. The reader had to be a function for it, and not only a loop. The review then showed what it did not say: tags can be allowed and complete, and still move to another place when they are read, as `<li>` in a table does. Now the result is read again, and the statement is that nothing moved.
- **Functions, also for a large automaton.** `Parse` was a class with arrays first, a quarter faster, and no endpoint or page could call it. As a record that each step changes it is a function; what is rarely changed is in a record of its own, and a step that changes several fields does it at once.
- **`opaque` for functions that do much.** The verifier calculates a function when the argument is a constant, as in `Find(page, "a > b")`, and does not come back.
- **A slice of an array copies all of it** in the C# of Dafny. In a loop that is the square of the length, and it only showed with 1 MB of `<b>`.
- **No `&& (match ...)` before another `case`.** Dafny 4.11 leaves the brackets out when it writes a package, and the next case then belongs to the inner `match`. Only the package that used this one said so, with a warning about a redundant branch.
- **Limit what is copied by its size and not by how often.** `<b title="40 kB">` that is opened again in each of 5,000 paragraphs is 200 MB. All tests with many small tags had missed it, and so had the first two reviews.
- **A quantifier over the letters of a text builds a set of them** when it is compiled. Over the places, `forall k | 0 <= k < |text|`, it is a loop. That alone made cleaning twice as fast.
- **Compare with two others, and in their mode.** jsdom reads a page without `<!doctype html>` in the way of 1998, where `.ITEM` finds `item`. That was no mistake of ours, and looked like one.
- The test with 20,000 of everything found the one function on lists that still used the stack; `scripts/check-compiled.py` had named it, and another one that no test had tried.

### Phase 20 — A hunt for bugs in all packages (added on the owner's request, 2026-12-31)
As in phase 8, with the skill blackbox-qa: nine areas, a tester for each who wrote programs as a user would, compared with something that is not ours (the official suites, Python, jsdom, a fresh page, other servers), and repeated each
bug with the smallest program for it. 79 bugs: 11 that lose data or do the wrong thing in silence, 21 that stop ordinary programs, 47 smaller ones. All are repaired but four, which the documents say now.
- **What is proved was right again.** Of the eleven worst, all were where a specification ends: in C# and JavaScript, between two calls, or in what a word means to a server.
  - `Http.Client` kept the cookies of one user for the next request, as `HttpClient` of .NET does by itself.
  - `Increase(1)` on a price in hundredths added one whole. The type allowed it; now it does not.
  - MongoDB reads `{"$each": []}` in `$push` as an operator, also when it comes from a user. Every value goes in a list of its own now.
  - A job whose error had a U+0000 stopped the whole queue of PostgreSQL: the row could not be written, and was tried again for ever.
  - Archives: a `.gz` that was cut off was complete, a sparse file was read as garbage, and two names in Latin-1 became one.
  - Pages: **a browser calls back while the page is being changed**, when a field with the focus is taken away. The contract of `Browser.Change` could not say so, and the event went to the row after it. Nobody hears such events now.
- **Equal behaviour has to be compared, not reasoned about.** 14,625 calls in .NET and in a page found the division near -2^53, where the largest exact number of JavaScript plus the rest is no longer exact. Testing the edges that one
  thinks of had missed it: -(2^53 - 1) was not among them, its neighbour was.
- **Sizes have to be tried in both.** `xs + [x]` in a loop costs nothing much in .NET with our sequences and copies everything in JavaScript: 64,000 items of an answer took 7 s. A `Buffer` is right in both.
- A repair can be wrong like anything else: a recursion over the parts of a gzip file, and one over the items of a list, would have overflowed the stack. `scripts/check-compiled.py` names every new one.
  The reviews of the repairs found one that made a new hole: with MathML written as a browser reads it, a `<style>` in an `<mglyph>` was not escaped any more, and its text could become a tag. What is written now has to be right also when it is read twice.
- A finding of a review has to be tried as well: to close the output of a program that left another behind, as one proposed, waited for that other to end, and a slow search of MongoDB that one expected was none.

### Phase 21 — What the bug hunt had only documented (added on the owner's request, 2027-01-01)
A model was asked which of these five are worth a repair, before it was asked how. Four are repaired, one is not.
- [x] **Jobs.** The reason that nobody knew was in our own API: a column with `References(Later.Id())` keeps the row of a job, and the one statement that deletes all finished jobs failed for ever. Only four errors, those that say no
      to the data, count as refusals. Everything else is an outage, and waits as before: a wrong guess there would lose outcomes by the hundred.
- [x] **Compressed answers that are cut off.** .NET has a switch for it (`System.IO.Compression.UseStrictValidation`, set in a module initializer), which breaks its own `AutomaticDecompression` for answers without a body. So the client unpacks by itself.
      It is stricter than curl now, and as strict as Go.
- [x] **`Files.Below`** is a `Failure` when it may not look into a folder, whatever the pattern; `Files.Reachable` goes on and names those folders.
      Tried on a real Windows after 0.3.0 (`tools/files-live`): links and closed folders were right, and names that end in a dot, `C:` and long `\\.\` paths were wrong without an error.
      .NET makes the path of each folder "normal" again on the way, so the walk uses `\\?\` paths there.
- [x] **Decimals in JSON Schema** are in the `description`. Two checkers, Python's jsonschema and Ajv, each refuse 11,426 of the 100,000 prices up to 999.99 with `multipleOf: 0.01`, so that stays out.
- [ ] **Sums in SQLite** that leave 64 bits half-way stay `OutOfRange`. It can be done, in two halves of 32 bits, but every sum would take 2.4 times as long, for values of both signs near 2^63.
- [x] Release 0.3.0: version numbers, changelog, a measurement next to 0.2.0. `scripts/flaky.sh` found four proofs that passed by luck, all repaired. `Plus.Mail.WhoIsGood` put four lists together at once and took 3 to
  more than 30 seconds. The first repair passed 40 times of 40 there, and then ran out of time in `lem build`, which gives the solver other libraries in another order. Now the addresses have a lemma of their own, and the
  lines are put together with `hide IsEmail, AreGood`: less than 2 seconds in both. `Plus.UiChanges.ReachedBack` failed in 11 of 100 runs at `s[i := x][a..i] == s[a..i]`, which the solver does not always see for the whole part;
  said for each element in a lemma of its own, in none. `Plus.Schema.FieldWalks` and `Plus.Xml.ContentIs` reached 30 seconds at one statement each, which is now a lemma with only what it needs: 1.3 and 1.9 seconds at most.

### Phase 4 — Ergonomics and release
- [x] Templates for a command-line program and a service (`templates/`), and `scripts/new-project.sh`, which makes a project from
      them; `README.md`, `docs/getting-started.md`. They are templates for `lem new` as well, once published.
- [x] Error messages with source locations: a failed `expect` says file and line of the Dafny source, and a server writes them
      to its log with the request, for its own C# as well where .NET still knows them.
- [x] Release process: `docs/releasing.md`, and `scripts/release.sh`, which checks and packs and publishes nothing.
- [ ] Publish with `lem publish`: needs an account and the owner's go-ahead.
- [x] `scripts/bench.py`, with a section for each release in `docs/benchmarks.md`.
- [ ] Benchmarks on an idle machine: the first numbers are from a shared container.
- [x] A `README.md` for the repository, every package and the examples, with diagrams in `assets/` (green: proved, orange: trusted C#),
      and documents with an index in `docs/`, among them the decisions. `scripts/check-docs.py` compares the code in them with
      the programs it is from. (Added on the owner's request, with the skills `create-repo-skill` and `docs-1`.)
- [x] Skills for coding agents in `.claude/skills` (added on the owner's request): how to write programs with these libraries,
      proofs that stay proved, and externs. Measured in four forms with fresh agents, and divided into one short skill with guides: DOC-017.

## 5. Open questions

1. The root module `Plus` and the package names `plus-*` are confirmed by the owner (2026-12-27). Still open: a Lemmata
   namespace. `lem view` found neither `plus-core` nor `plus-sys` on the registry on 2026-12-26; no `lem namespace` command
   was run.
2. Decided: Dafny 4.11.0. `lem doctor` warns that lem 0.1.29 targets 4.10.x. `lem build`, `lem test` and `lem pack` work with
   4.11 all the same; `lem publish` was not tried.
3. The server is a package of its own, `plus-http-server`, because it needs ASP.NET Core and a `Directory.Build.props`
   in projects that use `lem run` or `lem test` (section 2.5). Confirm the name and the split.
7. Decisions taken in `plus-http` that are easy to reverse now and hard later: the module is `Plus.Http.Message`
   (not `Plus.Http`); `Request.path`/`query` are raw text and decoding can fail; a status is a `nat`; headers are an
   ordered `seq` of pairs; the router gives 405 with `Allow` and does not answer `HEAD` from `GET` routes; handlers
   get parameters as a `map` and must check that a name is present; any response status is a client `Success`.
4. Should bundled-library fixes we hit along the way go upstream to `dafny-lang/dafny`?
5. Decisions taken in Phase 1 that are easy to reverse now and hard later: `Console.ReadLine` returns
   `Result<Option<string>, Error>` (end of input is `Success(None)`, not an error); console text input is decoded
   leniently (U+FFFD) while `Files.ReadText` is strict; `Env.Exit` takes a `uint8` and `ensures false`;
   `Plus.Path` treats only `/` as a separator.
6. Report to the `lem` author: workspace members in nested folders, nested path dependencies, and the help text
   about where `lem test` leaves build output (section 2.5)?
8. **More annotations?** Looked at on 2026-12-28, in all packages and examples: where does code repeat a datatype? All five are built, with two new
   annotations only: 1 and 2 are written by `derive`; 3, 4 and 5 take the schema that `{:json}` makes (`Plus.Rows`, `Plus.Commands`, `Rest.QueryOf`).
   1. *Datatypes whose constructors have fields,* `{:json} Happening = Ready | Added(id: nat) | ...`. `examples/tasks-model` does it by hand in 20 lines, and that
      schema cannot be proved: `{"what":"ready","number":7}` is read, and the 7 is lost. Now `Schema.Union`, `oneOf` in OpenAPI and MCP.
   2. *Changes of a row (PATCH).* `Changes(change)` in `examples/tasks-server` lists the fields again. Without one of them everything is still proved, and the
      server answers 200 and ignores that field. Now `{:changes "TaskChange"}`: a field without a column is an error.
   3. *Rows of CSV.* The server has the header and the values in two places, the client has 45 lines to read them. Now `Plus.Rows`, with "what is written is read back".
   4. *Arguments of command-line tools.* About 95 lines in `examples/tasks-client`: options, reading, the text of the usage. Now `Plus.Commands`. `dafny-plus`
      itself stays as it is: it has short options, and what comes after `--` is for Dafny.
   5. *Parameters of a query,* one datatype for `?status=&page=`. Now `QueryOf(FilterSchema())`, and `Plain.Pairs` for the client.

   Not worth it: endpoints (the table of them is short and its types are checked), texts of errors (they repeat nothing), the three tables inside of plus-db and
   plus-web (the packages would need the tool). No gain in speed is to be expected from any of them: what is derived is the code that one would write.

## 6. Optional later track — Rust backend

Findings from the first exploration, kept for when Rust matters (no garbage collector, embedding in Rust code).

- No Rust standard library: `--target rs --standard-libraries` crashes the compiler (`ExprLvalue.EmitWrite`,
  from `Std.Actions`). 62 of 69 generic library files translate one by one; 43 compile as one crate once JSON,
  Actions, Imap, Ordinal and Termination are left out. Blockers: the Actions crash, covariant-datatype coercion in
  `JSON/Grammar.dfy` (`Dafny-compiler-rust.dfy:1378`), Imap coercion, `ORDINAL`.
- Unsupported or broken: co-datatypes (invalid Rust), `real.Floor`, bitvector rotates, iterators and `:|`
  (`--enforce-determinism` is mandatory), cargo errors swallowed by `dafny run`, set/map print order varies per run,
  `dafny build` produces debug builds only.
- Performance (table in 2.1): native arithmetic goes through BigInt, `Map::update_index` copies the whole map,
  `Sequence` concat overflows the stack, heavy cloning. The runtime has 76 `unsafe` occurrences to audit.
- Externs work: `experiments/extern/stdin_extern.rs` implements `ReadLine` in 15 lines.
- If picked up: fix the two standard-library blockers, add an `rs` `.doo`, then runtime data structures, then
  write Rust extern files for the `Plus` API.

## 7. Index

| Path | What |
|---|---|
| `scripts/setup.sh` | installs .NET SDK 8, Dafny 4.11.0 and lem 0.1.29 under `~/.cache/dafny-plus/tools` |
| `scripts/check.sh`, `scripts/sessions.sh` | verifies, tests and builds everything, in five parts; the last one is in the second file |
| `tools/dafny-plus/`, `scripts/dafny-plus.sh`, `scripts/pack-tool.sh` | the commands for a project: `derive`, `verify`, `test`, `build`, `dev`, `package`; to run it here; to pack it for NuGet |
| `packages/*/` | the packages of section 3.1: `src/*.dfy` with a `.md` each, `src/*Externs.cs`, `tests/`. `packages/Directory.Build.props` is for `lem test` |
| `templates/`, `scripts/new-project.sh` | new projects: `program`, `service`, `desktop`, `desktop-react` |
| `tools/desktop-live/` | opens real windows and tries what a page can do; not a package |
| `tools/files-live/` | what `Files.Below` finds on a real Windows; not a package |
| `tools/derive-sample/` | every annotation of `derive`, and what it writes |
| `docs/`, `README.md`, `CHANGELOG.md`, `.claude/skills/`, `AGENTS.md` | for users: people and agents. `docs/INDEX.md` is generated |
| `assets/` | the icon and the diagrams of the READMEs |
| `scripts/bench.py`, `scripts/flaky.sh`, `scripts/release.sh` | measure; find proofs that pass only sometimes; prepare a release |
| `benchmarks/` | every function at three sizes, the same programs in four other languages, and the same window with four other frameworks |
| `examples/wc/`, `examples/jsonl-filter/`, `examples/csv2json/`, `examples/sha256/` | example programs (lem projects); `examples/samples/` holds input and expected output |
| `examples/split-bill/` | the small service, with a database and its client, that the main README shows |
| `examples/jars/` | a desktop program that is Dafny only, also its page |
| `examples/stargazer/` | a desktop program with everything of `plus-desktop` |
| `examples/http-notes/`, `examples/http-get/` | a verified JSON API server and a small HTTP client |
| `examples/tasks-server/`, `examples/tasks-client/`, `examples/tasks-model/` | a task list: REST service on a database, its command-line client, and the values that both share |
| `.github/workflows/` | `ci.yml` for every change, `full.yml` once a week, both with the five parts side by side; `release.yml` by hand; `desktop.yml` opens windows on three systems |
| `experiments/lib/plus/` | separate library prototype: `IO.dfy`, `IOExterns.cs`, `dfyconfig.toml` → `plus.doo` |
| `experiments/lib/app/` | consumers: `app.dfy` (stdin → JSON lines), `app2.dfy` (calls library Dafny code) |
| `experiments/aot/aot.csproj` | Native AOT project file used for the benchmark and the consumer app |
| `experiments/bench/bench.dfy` | benchmark, run as `bench <bigint|native|seq|map|tree>` (built with `--no-verify`) |
| `experiments/extern/` | stdin extern + pure request handler, Rust version |
| `experiments/probes/*.dfy` | one language feature per file, C# vs Rust |
| `experiments/01_hello.dfy` … `04_fileio.dfy` | first contact with the bundled library on C# vs Rust |
