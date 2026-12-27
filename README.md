# dafny-plus

Libraries that make [Dafny](https://dafny.org) usable for everyday programs: text, files, JSON, HTTP, REST services,
databases, and tools for language models. You write verified Dafny and get one native executable, with no .NET to install.

```dafny
[Get("/notes", ListInput()).Summary("The newest notes").Answers(200, S.ListOf(NoteSchema())).Tool("list_notes"),
 Post("/notes", AddInput()).Summary("Add a note").Answers(201, NoteSchema()).NeedsToken().Tool("add_note")]
```

From a table like this come the checks of every request, the errors, the OpenAPI document and the tools for models. Dafny
proves that your service gets only what its table lets through.

> **Status:** works, tested on Linux x64, nothing published yet. You use it from a checkout. [PLAN.md](PLAN.md) has the
> design, the findings and what is open; [CHANGELOG.md](CHANGELOG.md) what changed.

## Start

Needs Linux x64 with `curl`, `unzip`, clang or gcc, and the zlib headers. The script puts the .NET SDK, Dafny 4.11.0 and
[`lem`](https://lemmata.sh) into `~/.cache/dafny-plus/tools`, and changes nothing else.

```bash
scripts/setup.sh && source ~/.cache/dafny-plus/tools/env.sh
```

```bash
scripts/new-project.sh service ~/notes
```

There is `program` for a command-line tool, and `service` for a REST service with SQLite.
[docs/getting-started.md](docs/getting-started.md) goes on from here.

## Packages

| Package | Modules |
|---|---|
| **plus-core**, pure | [Text](packages/plus-core/src/Text.md) · [Format](packages/plus-core/src/Format.md) · [Parse](packages/plus-core/src/Parse.md) · [Json](packages/plus-core/src/Json.md) · [Schema](packages/plus-core/src/Schema.md) · [Csv](packages/plus-core/src/Csv.md) · [Url](packages/plus-core/src/Url.md) · [Date](packages/plus-core/src/Date.md) · [Sort](packages/plus-core/src/Sort.md) · [Path](packages/plus-core/src/Path.md) · [Utf8](packages/plus-core/src/Utf8.md) · [Hex](packages/plus-core/src/Hex.md) |
| **plus-sys** | [Console](packages/plus-sys/src/Console.md) · [Files](packages/plus-sys/src/Files.md) · [Env](packages/plus-sys/src/Env.md) · [Clock](packages/plus-sys/src/Clock.md) · [Process](packages/plus-sys/src/Process.md) · [Random](packages/plus-sys/src/Random.md) · [Hash](packages/plus-sys/src/Hash.md) · [Compress](packages/plus-sys/src/Compress.md) · [Shared](packages/plus-sys/src/Shared.md) |
| **plus-http** | [Message](packages/plus-http/src/Message.md) · [Client](packages/plus-http/src/Client.md) · [JsonClient](packages/plus-http/src/JsonClient.md) · [Router](packages/plus-http/src/Router.md) · [WebSocket](packages/plus-http/src/WebSocket.md) · [Events](packages/plus-http/src/Events.md) · [Forms](packages/plus-http/src/Forms.md) · [Cookies](packages/plus-http/src/Cookies.md) · [Origins](packages/plus-http/src/Origins.md) |
| **plus-http-server** | [Server](packages/plus-http-server/src/Server.md) · [Middleware](packages/plus-http-server/src/Middleware.md) · [Sessions](packages/plus-http-server/src/Sessions.md) · [RateLimit](packages/plus-http-server/src/RateLimit.md) · [Compression](packages/plus-http-server/src/Compression.md) · [Transfer](packages/plus-http-server/src/Transfer.md) |
| **plus-rest** | [Rest](packages/plus-rest/src/Rest.md) · [RestServer](packages/plus-rest/src/RestServer.md) · [OpenApi](packages/plus-rest/src/OpenApi.md) · [Mcp](packages/plus-rest/src/Mcp.md) |
| **plus-db** | [Db](packages/plus-db/src/Db.md) · [Tables](packages/plus-db/src/Tables.md) · [Sql](packages/plus-db/src/Sql.md) |
| **plus-sqlite**, **plus-postgres**, **plus-mysql** | [Sqlite](packages/plus-sqlite/src/Sqlite.md) · [Postgres](packages/plus-postgres/src/Postgres.md) · [Mysql](packages/plus-mysql/src/Mysql.md) |

## Examples

| | |
|---|---|
| [tasks-server](examples/tasks-server/src/Main.dfy), [tasks-client](examples/tasks-client/src/Main.dfy), [tasks-model](examples/tasks-model/src/Model.dfy) | a task list with accounts, three databases, files, live events, a page for browsers and tools for models: the one to learn from |
| [http-notes](examples/http-notes/src), [http-get](examples/http-get/src) | a small server without a database, over HTTP and HTTPS, and a client |
| [wc](examples/wc/src), [csv2json](examples/csv2json/src), [jsonl-filter](examples/jsonl-filter/src), [sha256](examples/sha256/src) | command-line tools |

## What is proved, and what is not

- **Proved:** what is written can be read back (JSON, CSV, URLs, numbers, dates, rows of tables); values never become SQL
  text; the router answers every request; a service gets only actions that it says it accepts; and that no index is out
  of bounds and nothing divides by zero in any Dafny here. Each `.md` lists its lemmas.
- **Trusted:** Dafny and its C# compiler, .NET, and the small C# files next to the modules (`*Externs.cs`). Their
  contracts are listed in [PLAN.md, section 2.5](PLAN.md#25-building-the-first-packages-cloud-session-2026-12-26). There
  is no `assume`.
- **Not claimed:** that a program always answers, or answers in time. Methods that wait for the world are marked `decreases *`.

## For coding agents

[.claude/skills](.claude/skills) has what an agent needs to know to write programs with these libraries and proofs that
stay proved. `new-project.sh` copies them into your project.

## Working on it

```bash
scripts/check.sh
```

proves, tests and builds everything, and skips what did not change. Its first lines explain the parts.
[docs/releasing.md](docs/releasing.md) is about new versions, [docs/benchmarks.md](docs/benchmarks.md) about speed.
