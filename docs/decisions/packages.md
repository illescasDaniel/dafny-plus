---
id: DOC-007
title: Nine packages under one root module
summary: Why there are nine packages, why the server and each database are separate, the rules for names, and why every effect returns a Result
type: decision
status: current
updated: 2026-12-27
verified: 2026-12-27 b0ad005
covers: [packages/lem-workspace.toml, packages/Directory.Build.props]
related: [DOC-004]
supersedes:
superseded_by:
---

# Nine packages under one root module

A command-line tool should not pull in a web server, and an HTTP client no database driver.

## Choice

- **Split by what they bring along.** `plus-http-server` is apart from `plus-http` because it needs ASP.NET Core. Each database is a package
  of its own, so a program links only the driver that it uses.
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
- `Plus.Rest` and `Plus.Tables` both have an `Ints`: open them in different modules.
