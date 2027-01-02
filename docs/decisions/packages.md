---
id: DOC-007
title: Many packages under one root module
summary: Why there are many small packages, why the server and each database are separate, the rules for names, and why every effect returns a Result
type: decision
status: current
updated: 2027-01-02
verified: 2026-12-31 76faa65
covers: [packages/lem-workspace.toml, packages/Directory.Build.props]
related: [DOC-004]
supersedes:
superseded_by:
---

# Many packages under one root module

A command-line tool should not pull in a web server, and an HTTP client no database driver.

## Choice

- **Split by what they bring along.** `plus-http-server` is apart from `plus-http` because it needs ASP.NET Core. Each database is a package
  of its own, so a program links only the driver that it uses. `plus-desktop` needs the web view of the system, and no server. `plus-ui` runs in browsers, where the others do not.
- **Large tables apart.** `plus-regex`, `plus-formats` and `plus-unicode` are pure Dafny and could be in `plus-core`. They are thousands of lines of proofs that most programs never use, and Dafny reads and proves them for each project that names the package.
- **One format, one package.** `plus-zstd` brings a library of 3 MB, so it is not in `Plus.Compress`; it gives the same errors and readers, so programs change one word. `plus-stardict` is for dictionaries alone; what it needed and others need too is in `plus-sys`: any part of a file (`Files.OpenParts`) and DEFLATE alone (`Compress.Inflate`).
- **Few need them.** `plus-crypto` and `plus-mail` are apart from `plus-sys`, so that whoever reviews what a program trusts sees by the name of a package that it has keys, or sends mail.
- **Connectors and not databases of our own.** `plus-redis`, `plus-mongo` and `plus-s3` have the few things that programs do every day as typed calls, and every other command as it is (`Do`, `Raw`, `Command`). They are not behind `plus-db`: a query that has to work
  with tables and with documents could do little with either.
- **A library for the protocol where it is worth it.** MongoDB has a large protocol with sessions, retries and search for servers, so `plus-mongo` uses its driver. That of Redis is small, and the usual library of .NET took 113 µs for a call
  since it hands each one over to other threads: with 500 lines of our own it is 55, or 11 with sixteen callers at once. S3 is HTTP, which was there.
- **What several need is below them.** The trait `Handler` is in `plus-http`, since the server and the windows both ask one.
- **What puts them together is on top.** `plus-web` needs `plus-rest` and `plus-db`; neither of these knows the other, so each can be used alone. `plus-test` is
  above that, because a scenario asks an app of `plus-web`.
  `plus-ui-test` is apart from both: a page needs no server for its tests, and tests need Node.js for a browser, which a page does not.
- **One root module, `Plus`,** for all: `Plus.Console`, `Plus.Http.Router`.
- **Functions are named after what they give** (`Parse`, `OfInt`), methods after what they do (`ReadLine`, `Send`).
- **Every effect returns `Result<T, Error>`,** with one error datatype for each area.

## Rejected

- **One large package.** Simple to add, but every program would be as large as a server.
- **Texts as errors,** as in the file functions that come with Dafny: a program cannot match them reliably.
- **`Outcome` for effects without a value.** `:-` only hands it on in methods that return an `Outcome` too, so it is `Result<(), Error>`.

## Consequences

- `lemmata.toml` has to name all packages, also the indirect ones: `lem` refuses nested path dependencies.
- A server project needs a `Directory.Build.props` next to its `lemmata.toml` for `lem test`. The template for services has it.
- `Plus.Schema` and `Plus.Tables` both have an `Ints`: keep the endpoints and the tables in different modules.
