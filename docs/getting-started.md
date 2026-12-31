---
id: DOC-001
title: Getting started
summary: From nothing to a program in one file: tools, a project, proving, testing, building, the shape of a program, of a service, of a page and of a window, and what common errors mean
type: tutorial
status: current
updated: 2026-12-29
verified: 2026-12-31 b298075
covers: [scripts/setup.sh, scripts/new-project.sh, scripts/dafny-plus.sh, tools/dafny-plus, templates]
related: [DOC-004, DOC-013]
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
~/dafny-plus/scripts/dafny-plus.sh verify
```

proves your code, in half a minute. While you write, the [editor extension](https://marketplace.visualstudio.com/items?itemName=dafny-lang.ide-vscode) checks as you type.

```bash
~/dafny-plus/scripts/dafny-plus.sh test
```

```bash
~/dafny-plus/scripts/dafny-plus.sh build
```

makes `bin/sums`, about 2 MB, which runs on any Linux of the same kind without .NET. It proves your code first, so nothing
wrong is built.

The packages of dafny-plus were proved before their release. `lem lock && lem build` does it again on your machine, which takes minutes, and only the first time: do it when you want to trust
nobody, and before you publish a package of your own.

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

**JSON through a schema.** One value describes a datatype; reading, checking, writing and documentation follow from it. Put notes into the datatype, and
`scripts/dafny-plus.sh derive src` writes the schema `NoteSchema()`, with a proof that what is written is read back:

```dafny
datatype {:json} Note = Note(
  {:between 1, 100}
  text: string,

  {:time}
  due: Option<int>)
```

The same schema reads and writes [CSV](../packages/plus-core/src/Rows.md), and the [arguments](../packages/plus-core/src/Commands.md) of a program: a datatype
with a constructor for each command gives the options, the errors and the text of the usage.

[All notes](../tools/README.md), those for tables too. For JSON that is not like the datatype, [write the schema yourself](../packages/plus-core/src/Schema.md).

## 4. A service

```bash
cd -                                             # back to dafny-plus
scripts/new-project.sh service ~/notes
```

is a REST service on SQLite, small enough to read in one go. Its parts, in the order in which you change them:

1. `Model.dfy`: the datatypes, with notes for their schemas and tables. After a change, `scripts/dafny-plus.sh derive ~/notes/src` writes
   `Model.derived.dfy` ([derive](../tools/README.md)).
2. `Store.dfy`: a new entry in `Migrations` for each change of the tables after the first release, and the functions
   that say what to do. Each returns a [`Plan`](../packages/plus-db/src/Plans.md): a value, which the server performs in one transaction.
3. `Api.dfy`: for each endpoint, what it reads from the request, which function gets it, and what it answers. The types of the inputs have to fit
   the parameters of the function; if one is too wide, such as `NatsBetween(0, 100)` where a `Positive` is wanted, it does not compile.
4. `tests/`: scenarios as given, when, then, on `Sqlite.OpenMemory()`: `Scenario("...").When(AddNote("milk")).Then(Status(201))`. [Test](../packages/plus-test/src/Test.md) has the words. `test` writes
   the methods for them.

While you change something, run `scripts/dafny-plus.sh verify` and `scripts/dafny-plus.sh test` of dafny-plus in the folder of the project: half a minute each.

When you need more, [`examples/tasks-server`](../examples/tasks-server/README.md) has it:

| For | Look at |
|---|---|
| accounts, bearer tokens, logins of browsers | `Register`, `WhoIs`, `LogIn` in `Store.dfy`; [Logins](../packages/plus-web/src/Logins.md) |
| PostgreSQL or MySQL | `Open` in `Main.dfy`; nothing else changes |
| several steps, joins, sums | `Store.dfy`; [Plans](../packages/plus-db/src/Plans.md), [Tables](../packages/plus-db/src/Tables.md) |
| files up and down | `AttachFile`, `ReadFile`; for large ones [Transfer](../packages/plus-http-server/src/Transfer.md) |
| answers larger than memory | `Export` |
| telling clients what happens | `Telling`, and `feed` in `Api.dfy`; [Web](../packages/plus-web/src/Web.md#telling-others) |
| tools for language models | `.Tool(...)`; [Mcp](../packages/plus-rest/src/Mcp.md) |
| compression, CORS, a log, rate limits | `Run` in `Main.dfy`; `.Limited(...)` in `Api.dfy` |
| a check of the service on its server | [`smoke`](../examples/smoke/src/Smoke.dfy) |
| a client for your API | [`tasks-client`](../examples/tasks-client/src/Main.dfy), with the model in a package that both use |

## 5. A page

```bash
scripts/new-project.sh page ~/list && cd ~/list && ~/dafny-plus/scripts/dafny-plus.sh dev
```

is a web page, all of it in Dafny. `Model.dfy` has the datatypes and what can happen to them, with proofs; `Page.dfy` is the page, a function of its state, and how it looks. The address that `dev` prints
shows it again after each change. [Ui](../packages/plus-ui/src/Ui.md) has the elements and hooks, and `tests/` has scenarios as given,
when, then: `test` runs them without a browser, and `test --browser chromium` in one. [PageTest](../packages/plus-ui-test/src/PageTest.md) has their words.

## 6. A window

```bash
scripts/new-project.sh desktop ~/notes && cd ~/notes && ~/dafny-plus/scripts/dafny-plus.sh dev
```

opens a desktop program whose page is in TypeScript; `desktop-react` has one in React. The page calls functions in `Calls.dfy`, `await add("milk")`, and each returns a `Task`: what it wants done, as a value. The
README of the project shows how to add one, and [Desktop](../packages/plus-desktop/src/Desktop.md) has all that a task can do.

## When something does not work

| You see | It means |
|---|---|
| `lem build` fails with *no lock* | run `lem lock`, once and after changes of `lemmata.toml` |
| `module Std does not exist` | `standard-libraries = true` is missing under `[options]` |
| `... declares a path dependency on ...` or a module of ours is missing | a package needs others: name them all in `lemmata.toml` |
| `lem test`: `Microsoft.AspNetCore` or `Sqlite` not found | `DirectoryBuildPropsPath=$PWD/Directory.Build.props lem test`, as in the README of the service template |
| *ambiguously refers to* | two opened modules have the name. `Schema` and `Tables` both have `Ints`: keep tables in a module of their own |
| `Plan<int>` *is not known to be an instance of* `Plan<nat>` | say it at the call in the lambda, `Telling<nat>(...)`, or give that part a function with a type |
| a call of a method inside an expression | give it a line of its own: `var now := Clock.Now();` |
| *type of the receiver is not fully determined* in a lambda | write the type of its parameter: `(note: Note) => note.id` |
| a proof that passes once and times out the next time | [.claude/skills/dafny-proofs](../.claude/skills/dafny-proofs/SKILL.md) |
| `... halted` with a file and a line | an `expect` was false; in a server, the request gets a 500 and the line is in the log |
| `error CS0119: ... is a method` in `build` | a member of a datatype or class is called `Plus`, `Std` or `Dafny`, which hides the modules of that name: rename it |
| `[Program halted] out of memory: this program may use 512 MiB`, exit code 137 | the system or the container gave no more memory, or `DOTNET_GCHeapHardLimit` did, a number of bytes in hexadecimal without `0x`: `20000000` is 512 MiB. Read large inputs piece by piece, as [`wc`](../examples/wc/src/Wc.dfy) does |
