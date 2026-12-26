# dafny-plus — plan

Goal: make Dafny usable for everyday programs — stdin, files, time, HTTP/HTTPS, typed JSON — and a
functional/immutable way to define API backends.

**Direction (decided 2026-12-26): a separate library, C# first.** No changes to the Dafny compiler or its bundled
standard libraries. Programs ship as native binaries through .NET Native AOT. The Rust backend is an optional later
track (section 6).

Status: exploration only. No library code exists yet beyond the prototypes in `experiments/`.

- Experiments ran with the installed `dafny 4.11.0` and .NET SDK 11.0.100.
- Upstream checkout for reference: `sources/dafny` (fork `illescasDaniel/dafny`, 4.11.1, git-ignored here).

**Setting up a machine** (Linux x64, for example a cloud session): `scripts/setup.sh` installs the .NET SDK 8,
Dafny 4.11.0 and `lem` 0.1.29 into `~/.cache/dafny-plus/tools` (nothing system-wide), then
`source ~/.cache/dafny-plus/tools/env.sh`. Tested from scratch here, including a Native AOT build with only those
tools. Native AOT also needs clang or gcc and zlib headers, which the script does not install.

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

Not verified: our library consumed as a published package, `lem test`, `lem` with Dafny 4.11.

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

### 3.1 Packages and modules (proposal)

Three Lemmata packages, so a command-line tool does not pull in HTTP. All Dafny modules sit under one root
module, `Plus`.

**`plus-core`** — pure Dafny, no externs, works on every backend

| Module | Contents |
|---|---|
| `Plus.Text` | split, join, trim, pad, starts/ends-with, replace, case conversion, lines |
| `Plus.Format` | numbers to text with padding and radix; simple string templates |
| `Plus.Parse` | text to `int`, bounded ints, `bool`; `Result` errors that say where parsing failed |
| `Plus.Sort` | verified merge sort, binary search, `SortBy`, `GroupBy`, `Dedup` |
| `Plus.Url` | parse and print URLs and query strings, percent-encoding, round-trip lemma |
| `Plus.Json` | typed encoders/decoders for user datatypes over `Std.JSON`; `Decode(Encode(x)) == Success(x)` |
| `Plus.Csv` | read and write |
| `Plus.Path` | join, parent, file name, extension |

**`plus-sys`** — thin C# externs (depends on `plus-core`)

| Module | Contents |
|---|---|
| `Plus.Console` | `ReadLine`, `ReadAll`, `ReadBytes`, `Write`, `WriteError`, `Flush` |
| `Plus.Env` | `Get`, `All`, `Args`, `Exit(code)`, `CurrentDirectory` |
| `Plus.Files` | `ReadText`, `WriteText`, `Append`, streaming line reader/writer, `Exists`, `Delete`, `List`, `CreateDirectory` |
| `Plus.Clock` | `Now`, `Monotonic`, `Sleep` |
| `Plus.Random` | integers and bytes; a seeded pure generator for tests |
| `Plus.Process` | run a command, capture output and exit code |
| `Plus.Hash` | SHA-256, hex, UUID |

**`plus-http`** — depends on `plus-core` and `plus-sys`

| Module | Contents |
|---|---|
| `Plus.Http` | `Method`, `Status`, `Headers` (case-insensitive lookup), `Request`, `Response`; helpers `Json(status, value)`, `Text(...)`, `NotFound`, body decoding |
| `Plus.Http.Client` | `Send(request): Result<Response, HttpError>`, HTTPS, timeouts |
| `Plus.Http.Router` | routes as data, path patterns with parameters, verified total dispatch |
| `Plus.Http.Server` | `Serve(config, routes, context)` — the only effectful call |

### 3.2 Naming and API rules

| Topic | Rule |
|---|---|
| Root module | Everything nested under `Plus` (`Plus.Console`, `Plus.Http.Router`). Required, not only tidy: importing a top-level library module by its own name clashes (section 2.3) |
| Package names | Lowercase with dashes (Lemmata rule). Claim a `plus` namespace if free → `plus.core`, `plus.sys`, `plus.http`; otherwise `plus-core` etc. Availability not checked |
| Casing | Dafny style guide, as the bundled library: PascalCase for modules, types, functions, methods and constructors; camelCase for parameters and locals |
| Functions vs. methods | Pure code is a `function`, named as a noun or conversion (`ToText`, `OfInt`, `Parse`). Anything with an effect is a `method`, named as a verb (`ReadLine`, `Send`) |
| Conversions | `OfX` / `ToX` pairs, like `Std.Strings.OfInt` / `ToInt` |
| Errors | Always `Result<T, Error>` from `Std.Wrappers`, so `:-` works. One error datatype per area (`NotFound(path)`, `PermissionDenied(path)`, `Timeout`), not plain strings as in `Std.FileIO` |
| Exceptions | None cross from C# into Dafny; externs catch and return `Failure` |
| Bytes and text | Bytes are `seq<uint8>` (`Std.BoundedInts`); text is `string` with `--unicode-char` on; conversion between them is always explicit |
| Extern classes | One C# file per module, class named after the module plus `Externs` (`Plus.ConsoleExterns`), next to the `.dfy` in `src/` so Lemmata ships it |
| Tests and docs | Each module has `{:test}` examples and a short `.md`, as the bundled library requires of itself |
| Dafny version | Target 4.10.0 (the version `lem` bundles), also test on 4.11; wrap the bundled calls that changed between them |

## 4. Phases

### Phase 0 — Packaging and tooling
- [ ] Repo layout: a `lem` workspace with `packages/plus-core`, `packages/plus-sys`, `packages/plus-http` (each
      `lemmata.toml`, `src/`, `tests/`), plus `examples/`; `sources/` stays reference only.
- [x] **Lemmata spike** (section 2.3): passed. Library code reaches consumers as Lemmata packages.
- [ ] Make `scripts/dafny-native.sh` lem-aware: `lem restore --source`, then build from `src/` + `deps/`.
- [ ] Choose the Dafny version to target (lem bundles 4.10.0; this machine has 4.11.0).
- [x] Single-executable build: `scripts/dafny-native.sh` (section 2.1). Extend later: `--library`, a `lem` task.
- [ ] Fix verification options for the library (start from the bundled library's `dfyconfig.toml`).
- [ ] Test harness: Dafny `{:test}` methods + C# extern tests, run in CI against a pinned Dafny version.

Module contents are listed in section 3.1.

### Phase 1 — Everyday I/O (`plus-sys`, first part)
- [ ] `Plus.Console`, `Plus.Env`, `Plus.Files`, `Plus.Clock`; `Plus.Path` and the `Plus.Text` basics they need
      from `plus-core`.
- [ ] Acceptance: `wc`, `grep`-like and JSON-lines filter examples, each published as an AOT binary.

### Phase 2 — Data (`plus-core`, rest of `plus-sys`)
- [ ] `Plus.Text`, `Plus.Format`, `Plus.Parse`, `Plus.Sort`.
- [ ] `Plus.Json` with the round-trip lemma; `Plus.Url`; `Plus.Csv`.
- [ ] `Plus.Random`, `Plus.Hash`, `Plus.Process`.

### Phase 3 — HTTP (`plus-http`)
- [ ] `Plus.Http` types and helpers; pure header and path-pattern matching.
- [ ] `Plus.Http.Client` over `HttpClient`, HTTPS included.
- [ ] `Plus.Http.Router` with totality and status-set properties.
- [ ] `Plus.Http.Server` extern. Check first: `HttpListener` (base framework, no extra reference) vs. Kestrel (needs the
      ASP.NET framework reference and our own project file); AOT compatibility and binary size of each.
- [ ] Effect story for handlers: capability traits vs. returning effect descriptions; concurrency model
      (shared immutable context, `Std.Concurrent` for mutable state).
- [ ] Acceptance: a verified CRUD example served over HTTPS as an AOT binary, load-tested.

### Phase 4 — Ergonomics and release
- [ ] Project template and docs; error messages with source locations from externs.
- [ ] Release process per Dafny version (`.doo` version lock); publish with `lem publish` (needs your sign-in and go-ahead).
- [ ] Benchmarks on an idle machine, tracked per release.

## 5. Open questions

1. Confirm the name: root module `Plus`, Lemmata namespace `plus` (proposal in section 3.2; availability unchecked).
2. Confirm the Dafny target: 4.10.0 as bundled by `lem`, tested on 4.11 as well (section 3.2).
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
