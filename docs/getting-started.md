---
id: DOC-001
title: Getting started
summary: From nothing to a program in one file: tools, a project, proving, testing, building, the shape of a program and of a service, and what common errors mean
type: tutorial
status: current
updated: 2026-12-27
verified: 2026-12-27 b0ad005
covers: [scripts/setup.sh, scripts/new-project.sh, scripts/quick.sh, scripts/dafny-native.sh, templates]
related: [DOC-004]
supersedes:
superseded_by:
---

# Getting started

From nothing to a program in one file. You need to know a little Dafny; the
[online tutorial](https://dafny.org/latest/OnlineTutorial/guide) is enough.

## 1. Tools and a project

```bash
scripts/setup.sh && source ~/.cache/dafny-plus/tools/env.sh
```

```bash
scripts/new-project.sh program ~/sums && cd ~/sums
```

| | |
|---|---|
| `lemmata.toml` | name, options and packages. Every package is named, also those that only other packages need |
| `src/Total.dfy` | what the program computes, without effects |
| `src/Main.dfy` | what it reads, prints and answers to the shell |
| `tests/` | methods with `{:test}` |

## 2. Prove, test, build

```bash
lem lock && lem build
```

proves your code, and the packages first: minutes the first time, and again whenever a package changes. While you write, the
[editor extension](https://marketplace.visualstudio.com/items?itemName=dafny-lang.ide-vscode) checks as you type.

```bash
lem test
```

```bash
~/dafny-plus/scripts/dafny-native.sh .
```

makes `bin/sums`, about 2 MB, which runs on any Linux of the same kind without .NET. It proves everything again; with
`-- --no-verify` at the end it does not, which is fine right after `lem build`.

## 3. The shape of a program

**A pure core and a thin shell.** Functions compute; one method with `decreases *` reads and writes. Dafny proves things about
functions easily, and tests need no files or network.

**Every effect returns a `Result`.** Nothing throws. In a method that returns a `Result`, `:-` passes a failure on:

```dafny
method CopyUpper(from: string, to: string) returns (r: Result<(), Files.Error>) {
  var text :- Files.ReadText(from);
  r := Files.WriteText(to, Text.ToUpperAscii(text));
}
```

**JSON through a schema.** One value describes a datatype; reading, checking, writing and documentation follow from it:

```dafny
function Notes(): S.Schema<Note> {
  S.Object2("Note", S.Required("text", S.StringsBetween(1, 100)), S.Optional("due", S.Times()),
            (text: string, due: Option<int>) => Note(text, due), (n: Note) => (n.text, n.due))
}
```

## 4. A service

```bash
cd -                                             # back to dafny-plus
scripts/new-project.sh service ~/notes
```

is a REST service on SQLite, small enough to read in one go. Its parts, in the order in which you change them:

1. `Model.dfy`: the datatypes and their schemas.
2. `Store.dfy`: a `Table` for each, and a new entry in `Migrations()` for each change of the tables after the first release.
3. `Notes.dfy`: an `Action` for each thing that can be asked; an endpoint that reads it; a `case` that does it. When `Handle`
   relies on something, say so in `Accepts`. Then Dafny asks for a proof that the endpoints check it, in `ServiceFits`.
4. `tests/`: ask `app.Handle(request)`, on `Sqlite.OpenMemory()`.

`lem build` proves the packages too, which takes minutes. While you change something, run `scripts/quick.sh verify` and
`scripts/quick.sh test` of dafny-plus in the folder of the project: half a minute each.

When you need more, [`examples/tasks-server`](../examples/tasks-server/README.md) has it:

| For | Look at |
|---|---|
| accounts, bearer tokens, sessions of browsers | `Service.Identify`, `LogIn`; [Sessions](../packages/plus-http-server/src/Sessions.md) |
| PostgreSQL or MySQL | `Open`; nothing else changes |
| transactions, joins, sums | `Store.dfy`; [Tables](../packages/plus-db/src/Tables.md), [Db](../packages/plus-db/src/Db.md) |
| files up and down | `AttachFile`, `ReadFile`; for large ones [Transfer](../packages/plus-http-server/src/Transfer.md) |
| answers larger than memory | `Export` |
| telling clients what happens | `Watch`; [WebSocket](../packages/plus-http/src/WebSocket.md), [Events](../packages/plus-http/src/Events.md) |
| tools for language models | `.Tool(...)`; [Mcp](../packages/plus-rest/src/Mcp.md) |
| compression, CORS, a log, rate limits | the end of `Run`, `NewAccountLimit` |
| a client for your API | [`tasks-client`](../examples/tasks-client/src/Main.dfy), with the model in a package that both use |

## When something does not work

| You see | It means |
|---|---|
| `lem build` fails with *no lock* | run `lem lock`, once and after changes of `lemmata.toml` |
| `module Std does not exist` | `standard-libraries = true` is missing under `[options]` |
| `... declares a path dependency on ...` or a module of ours is missing | a package needs others: name them all in `lemmata.toml` |
| `lem test`: `Microsoft.AspNetCore` or `Sqlite` not found | `DirectoryBuildPropsPath=$PWD/Directory.Build.props lem test`, as in the README of the service template |
| *ambiguously refers to* | two opened modules have the name. `Rest` and `Tables` both have `Ints`: keep tables in a module of their own |
| a call of a method inside an expression | give it a line of its own: `var now := Clock.Now();` |
| a proof that passes once and times out the next time | [.claude/skills/dafny-proofs](../.claude/skills/dafny-proofs/SKILL.md) |
| `... halted` with a file and a line | an `expect` was false; in a server, the request gets a 500 and the line is in the log |
