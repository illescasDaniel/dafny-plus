# dafny-plus — plan

Goal: make Dafny usable for everyday programs — stdin, files, time, HTTP/HTTPS, typed JSON — and a
functional/immutable way to define API backends.

**Direction (decided 2026-12-26): a separate library, C# first.** No changes to the Dafny compiler or its bundled
standard libraries. Programs ship as native binaries through .NET Native AOT. The Rust backend is an optional later
track (section 6).

Status: exploration only. No library code exists yet beyond the prototypes in `experiments/`.

- Experiments ran with the installed `dafny 4.11.0` and .NET SDK 11.0.100.
- Upstream checkout for reference: `sources/dafny` (fork `illescasDaniel/dafny`, 4.11.1, git-ignored here).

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

**How to build a single executable: `scripts/dafny-native.sh`** (tested on two programs).

```bash
# plain program → ./bin/hello
scripts/dafny-native.sh hello.dfy

# with more Dafny files, C# externs and Dafny options (everything after -- goes to `dafny translate`)
scripts/dafny-native.sh -o out app.dfy lib/IO.dfy lib/IOExterns.cs -- --standard-libraries
```

- Steps it runs: `dafny translate cs --include-runtime` → writes a project file with `PublishAot` →
  `dotnet publish -c Release`. The program is verified as part of translate unless `--no-verify` is passed.
- Output: one executable named after the first `.dfy` file, in `./bin` or the `-o` folder. Intermediate files go
  to `.dafny-native/` next to the source (git-ignored).
- `-r RID` picks another platform (for example `linux-arm64`); untested, and Native AOT generally cannot
  cross-compile between operating systems.
- Needs `dafny`, the .NET SDK and a C toolchain (clang or gcc) for the linker.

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

Consequence: publish our library **as Lemmata packages** instead of inventing packaging, if a spike confirms the
unknowns above. `scripts/dafny-native.sh` stays as the fallback and as the AOT step.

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

## 4. Phases

### Phase 0 — Packaging and tooling
- [ ] Repo layout: `src/Plus/**.dfy`, `src/Plus/**/*.cs` externs, `examples/`, `tests/`; `sources/` stays reference only.
- [ ] **Lemmata spike:** install `lem` on Linux, package `experiments/lib/plus` with its C# extern, consume it from
      a second project, and build that project into a Native AOT binary. Decides the next item.
- [ ] Decide how library Dafny code reaches the consumer (section 2.2): Lemmata packages (preferred if the spike
      passes), or ship sources and verify once via `.doo`, or a prebuilt DLL/NuGet with our own project file.
- [x] Single-executable build: `scripts/dafny-native.sh` (section 2.1). Extend later: `--library`, a `lem` task.
- [ ] Fix verification options for the library (start from the bundled library's `dfyconfig.toml`).
- [ ] Test harness: Dafny `{:test}` methods + C# extern tests, run in CI against a pinned Dafny version.

### Phase 1 — Everyday I/O
- [ ] `Plus.IO`: `ReadLine`, `ReadAll`, byte reads, stdout/stderr writers, flush.
- [ ] `Plus.Env`: environment variables, exit code, working directory.
- [ ] `Plus.Files`: streaming read/write, directory listing, paths (on top of `Std.FileIO`).
- [ ] `Plus.Time`: now, monotonic clock, sleep (reusing `Std` DateTime/Duration types).
- [ ] Acceptance: `wc`, `grep`-like and JSON-lines filter examples, each published as an AOT binary.

### Phase 2 — Data
- [ ] Typed JSON: encode/decode combinators for user datatypes over `Std.JSON`, with a round-trip lemma.
- [ ] URL and query-string parsing/printing (pure, verified), percent-encoding.
- [ ] String formatting helpers, sorting, mutable `HashMap`/`HashSet`, random, hashing.

### Phase 3 — HTTP
- [ ] `Plus.Http` types: Method, Status, Headers, Request, Response; pure header and path-pattern matching.
- [ ] Client extern over `HttpClient`: `Send(Request): Result<Response, Error>`, HTTPS included.
- [ ] Verified router (section 3) with totality and status-set properties.
- [ ] Server extern. Check first: `HttpListener` (base framework, no extra reference) vs. Kestrel (needs the
      ASP.NET framework reference and our own project file); AOT compatibility and binary size of each.
- [ ] Effect story for handlers: capability traits vs. returning effect descriptions; concurrency model
      (shared immutable context, `Std.Concurrent` for mutable state).
- [ ] Acceptance: a verified CRUD example served over HTTPS as an AOT binary, load-tested.

### Phase 4 — Ergonomics and release
- [ ] Project template and docs; error messages with source locations from externs.
- [ ] Release process per Dafny version (`.doo` version lock); publish to GitHub and, if we go the DLL route, NuGet.
- [ ] Benchmarks on an idle machine, tracked per release.

## 5. Open questions

1. Library name and module namespace (`Plus` is a placeholder).
2. Minimum Dafny version, and how many Dafny versions to support at once.
3. HTTP server: `HttpListener` first for simplicity, or Kestrel from the start?
4. Should bundled-library fixes we hit along the way go upstream to `dafny-lang/dafny`?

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

## 7. Experiment index

| Path | What |
|---|---|
| `scripts/dafny-native.sh` | Dafny program → single native executable (section 2.1) |
| `experiments/lib/plus/` | separate library prototype: `IO.dfy`, `IOExterns.cs`, `dfyconfig.toml` → `plus.doo` |
| `experiments/lib/app/` | consumers: `app.dfy` (stdin → JSON lines), `app2.dfy` (calls library Dafny code) |
| `experiments/aot/aot.csproj` | Native AOT project file used for the benchmark and the consumer app |
| `experiments/bench/bench.dfy` | benchmark, run as `bench <bigint|native|seq|map|tree>` (built with `--no-verify`) |
| `experiments/extern/` | stdin extern + pure request handler, Rust version |
| `experiments/probes/*.dfy` | one language feature per file, C# vs Rust |
| `experiments/01_hello.dfy` … `04_fileio.dfy` | first contact with the bundled library on C# vs Rust |
