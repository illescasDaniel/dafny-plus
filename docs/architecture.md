---
id: DOC-004
title: Architecture
summary: How a program is put together: pure Dafny core and small C# externs, how the packages depend on each other, and how source becomes one native executable
type: explanation
status: current
updated: 2027-01-02
verified: 2027-01-01 98b11f2
covers: [tools/dafny-plus, packages/lem-workspace.toml, packages/Directory.Build.props]
related: [DOC-005, DOC-006, DOC-007]
supersedes:
superseded_by:
---

# Architecture

How the packages and a program that uses them are built. Read it before you change a package or the build.

![The packages and what they build on](../assets/packages.svg)

## A pure core and a thin border

Nearly everything is a function over immutable values: parsing, routing, queries, the rules of a rate limit. Such code can be proved,
tested without a network, and used inside other proofs. Only a few methods touch the world. Each of them is a Dafny declaration
with a contract (`{:extern}`), completed by a C# file of the same name next to it: `Files.dfy`, `FilesExterns.cs`.

- What can fail returns a `Result` with an error datatype of its area. No exception crosses from C# into Dafny.
- Nothing that a program sees mentions .NET, so another backend later means other extern files and not other programs.
- `plus-core`, `plus-regex`, `plus-formats`, `plus-unicode`, `plus-mail`, `plus-s3`, `plus-stardict`, `plus-rest`, `plus-web` and `plus-test` have no C# at all. `plus-ui` has JavaScript instead, for the browser, and a little C# for tests. `plus-ui-test` has a script for Node.js, which drives a browser with Playwright.

## Dependencies

| Package | Uses | Outside of Dafny |
|---|---|---|
| `plus-core` | | |
| `plus-regex`, `plus-formats`, `plus-unicode` | core | |
| `plus-sys` | core | .NET, and a few functions of the C library: what .NET hides about output, files and signals |
| `plus-crypto` | sys, core | `System.Security.Cryptography`, which is OpenSSL on Linux |
| `plus-mail` | sys, core | |
| `plus-http` | core | `HttpClient`, `System.Net.WebSockets` |
| `plus-http-server` | http, sys, core | Kestrel (ASP.NET Core) |
| `plus-desktop` | http, sys, core | WebKitGTK and GTK 3, WKWebView and AppKit, or WebView2 and Win32: loaded when a window opens |
| `plus-ui` | core | the browser |
| `plus-ui-test` | ui, sys, core | Playwright, only for `dafny-plus test --browser` |
| `plus-rest` | http-server, http, sys, core | |
| `plus-db` | sys, core | ADO.NET |
| `plus-web` | rest, db, http-server, http, sys, core | |
| `plus-test` | web, rest, db, http-server, http, sys, core | |
| `plus-sqlite`, `plus-postgres`, `plus-mysql` | db, sys, core | `Microsoft.Data.Sqlite`, Npgsql, MySqlConnector |
| `plus-redis` | sys, core | |
| `plus-mongo` | sys, core | MongoDB.Driver |
| `plus-s3` | http, formats, sys, core | |
| `plus-zstd` | sys, core | ZstdSharp |
| `plus-stardict` | sys, core | |

A program names every package that it uses in its `lemmata.toml`, also those that only other packages need. Lemmata has no packages that are for tests only, so `plus-test` and
`plus-ui-test` are named there too. The native compiler leaves `plus-test` out, except for 12 KB, and a page has nothing of `plus-ui-test`.

## From source to one executable

`dafny-plus build FOLDER` does it, a [tool](../tools/README.md) that is itself written with the packages:

1. It finds the sources of all packages through `lemmata.toml`; `lem restore --source` fetches those from the registry.
2. `dafny verify` proves the files of the project and of packages in folders of your own. The packages of dafny-plus and of the registry count as proved, unless told `--all`: that takes many
   minutes, and was done before their release. `--no-verify` proves nothing, and the tool says so.
3. `dafny translate cs` writes one C# file, with the sequences and numbers of its runtime in it. `build` changes a few
   things there [for speed](../tools/README.md#what-build-does-for-speed): `tools/dafny-plus/src/Literals.dfy` four habits of the code, and `Runtime.dfy` the class for
   sequences, for which it puts `runtime/Sequences.cs`. Only the runtime of Dafny 4.11 is replaced: it is recognized by its hash. `--plain` leaves all as it was.
4. A small project file is made, with the extern files. A comment in them, `// nuget: Npgsql 8.0.6`, says which NuGet package they need, and `// window: app` that the program has windows,
   so that Windows opens no console for it. The files of the folder in `[embed]` of `lemmata.toml` go into the executable as resources.
5. `dotnet publish` with Native AOT compiles and links it. Each build has a folder of its own in that of the project (`.dafny-native/ID`, held with `ID.lock`), but NuGet's locks
   are in the cache of the user (`NUGET_SCRATCH`): builds side by side must see each other's.

The result needs no .NET: 2 MB for a command-line tool, 13 MB for a server with TLS, 28 MB with three databases, 5.2 MB for a window with a page. Programs that use
`Plus.Random`, `Plus.Hash` or TLS load OpenSSL from the system.

**A page** takes another way: `dafny translate js` writes one script, `src/Script.dfy` of the tool makes it small and fast, with `UiRuntime.js` in place of Dafny's own runtime and `UiExterns.js` for the browser, and
`index.html` gets it. [Why](decisions/pages.md). When the project has a `Main` too, the page is made first and goes into the program, where a window shows it. The page and the program are
translated apart: the page gets nothing of `Plus.Desktop`, only the calls that `derive` writes for it.

The tool reads which modules of Dafny's standard library a program imports, and gives Dafny only those (`src/Standard.dfy`). To read all of it takes Dafny 8 s, for each command.

## How it is checked

`scripts/check.sh` has five parts that CI runs side by side: `packages`, `proofs`, `tests`, `programs` and `sessions`. What was proved or
built before is found by a hash of its sources. Two things that a proof does not see are looked for in the C# that Dafny makes: `scripts/check-compiled.py`. How fast it is, and next to other languages, is measured by hand: [benchmarks](benchmarks.md). Windows with pages are tried on Linux, Windows and macOS by
`.github/workflows/desktop.yml`: one machine translates [desktop-live](../tools/desktop-live) to C# (`build --source`), and each system compiles and runs it. `windows.yml` does the same for [files-live](../tools/files-live), `Plus.Files` on Windows. Pages in Dafny are tried in Chrome by `scripts/page-live.sh`. `check.sh --full`, once a week in CI, repeats everything from nothing.
