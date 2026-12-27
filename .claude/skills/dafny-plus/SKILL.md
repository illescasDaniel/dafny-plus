---
name: dafny-plus
description: Write programs in Dafny with the dafny-plus libraries (Plus.*) - command-line tools, REST services, databases, HTTP clients, WebSockets, MCP tools - as one native executable. Use whenever a Dafny program has to read input, files, JSON, a network or a database, when lemmata.toml names a plus-* package, or when the user wants to start a Dafny project.
---

# Programs with dafny-plus

Dafny with a standard library for real programs. Read the `.md` of a module before you use it: they are short, exact and
next to the source. Do not guess an API from another language, and do not write what a module already has.

**Where things are.** `LIB` below is the dafny-plus checkout: this repository, or the folder to which the `path`s in
`lemmata.toml` lead (without the `/packages/...` at the end).

- `LIB/packages/PACKAGE/src/Module.md`: how to use a module. `Module.dfy` next to it: exact signatures and lemmas.
- `LIB/examples/tasks-server`, `tasks-client`, `tasks-model`: a complete service and its client. **Copy its patterns.**
- `LIB/templates/program`, `LIB/templates/service`: the small starting points.

## Start

```bash
source ~/.cache/dafny-plus/tools/env.sh          # after LIB/scripts/setup.sh; also puts lem, dafny and dotnet on the PATH
LIB/scripts/new-project.sh service ~/notes       # or: program
```

`lemmata.toml` must name **all** packages, also those that only others need: plus-rest needs plus-http-server, plus-http,
plus-sys, plus-core; a database needs plus-db, plus-sys, plus-core.

## Which module

| Need | Module |
|---|---|
| arguments, environment, exit code | `Plus.Env` |
| standard input and output | `Plus.Console` |
| files | `Plus.Files`, with `Plus.Path` |
| split, trim, search, pad; numbers from and to text | `Plus.Text`; `Plus.Parse`, `Plus.Format` |
| your datatypes as JSON | `Plus.Schema` (rules, optional fields, all errors at once); `Plus.Json` for JSON of unknown shape |
| CSV, dates, URLs, sorting | `Plus.Csv`, `Plus.Date`, `Plus.Url`, `Plus.Sort` |
| time, random values, tokens, SHA-256 | `Plus.Clock`, `Plus.Random`, `Plus.Hash` |
| other programs; gzip and Brotli | `Plus.Process`; `Plus.Compress` |
| call an HTTP API | `Plus.Http.JsonClient`; `Plus.Http.Client` for anything else, and for streams |
| an API for others | `Plus.Rest` + `Plus.RestServer`; never `Plus.Http.Router` by hand, unless the service is a pure function |
| tools for language models (MCP) | `.Tool("name")` on an endpoint + `Plus.Mcp` |
| a database | `Plus.Tables` + `Plus.Db`, opened with `Plus.Sqlite`, `Plus.Postgres` or `Plus.Mysql` |
| browsers: sessions, forms, uploads | `Plus.Http.Sessions`, `Plus.Rest` (`FormField`, `FormFile`), `Plus.Http.Transfer` for large files |
| live events | `Plus.Http.WebSocket` (`Rooms`), `Plus.Http.Events` |
| CORS, log, compression, rate limits | `Plus.Http.Middleware`, `Compression`, `RateLimit` |
| state that requests share | a database, or `Plus.Shared` |

## The shape of a program

1. **Pure core, thin shell.** Compute in `function`s over immutable datatypes. One or two `method`s with `decreases *` do the
   reading and writing. Put the rule that matters in an `ensures` or a lemma of the core.
2. **Effects return `Result`.** In a method that returns a `Result`, `var x :- Call();` passes a failure on. At the edge,
   `match` it, print to standard error and `Env.Exit(1)`. Never drop a `Result` that matters; `var _ :=` says that it does not.
3. **One error text per place:** turn error datatypes into words with a function like `ErrorText` in `tasks-server`. Users get a
   short sentence, the log gets the details.
4. **Text is `string` (characters), data is `seq<uint8>`.** Convert with `Plus.Utf8`.

## A service, step by step

As in `LIB/templates/service`; keep model, store and API in **separate modules**, because `Plus.Tables` and `Plus.Rest` share
names such as `Ints` and `Created`.

1. **Model**: datatypes and a `Schema` for each. Rules (`StringsBetween(1, 100)`) belong here and nowhere else.
2. **Store**: a `Table` for each datatype that is stored, queries as functions, `Migrations()` as a list that only grows.
   Every query on data of a user starts from a function that filters by that user (`TasksOf` and its lemma `OnlyOwnTasks`).
3. **API**: `datatype Action`, one constructor for each request; a named function for each `Input`; the table of endpoints. Ids in paths
   are `Ids()`, not `Nats()`: a database cannot hold every number.
4. **Service**: `Handle(action, ...)` with a `match`. What it takes for granted goes into `Accepts`.
5. **`ServiceFits`**: proves that the inputs check `Accepts`. One `forall call: Call | XInput().read(call).Success? ensures ...`
   for each input; `QueryOrHolds` and `InputNReads` for rules, and `BodyHolds` together with a lemma like `NewNoteIsCorrect` in
   `LIB/packages/plus-rest/tests/RestTests.dfy`. Two lambdas are never equal for the verifier, so the function that puts an action
   together has a name (`MakeList`) when a lemma speaks about it. With more than about ten endpoints, split the table
   into several functions with a lemma each (`PublicFit`, `TasksFit` in `tasks-server`).
6. **Main**: open the database, migrate, make the app, wrap it (`Mcp.New`, `Cors`, `Compressed`, `Logged`), serve, close.
7. **Tests**: `app.Handle(request)` on `Sqlite.OpenMemory()`, without a network. Test refusals too, and one account reaching for
   the data of another.

**Change only if it is still so** (lend a book that is not lent): put the condition into the change and look at the number of rows, instead
of reading first: `Db.Change(db, Books(), [Lent.To(true)], Id.Is(id).AndAlso(Lent.Is(false)))`. For 0 rows, read the row to tell 404
from 409.

Handlers run in parallel. `Handle` has no `modifies` clause, so changing a field is an error of the verifier: use the
database or `Plus.Shared`. Transactions run again after a conflict, so a `Work` must not send mail or print.

**Tools for models.** Name them with a verb (`add_task`), describe when to use each one and which other one is better. Leave out
what a model should not do. Calls go through the same token, input checks and `Accepts` as requests.

## Check, in this order

```bash
LIB/scripts/quick.sh verify [src/X.dfy]                       # proves your files, or one, also one of tests/: 20 to 60 s
LIB/scripts/quick.sh test                                     # the {:test} methods, without proofs: 20 to 60 s
lem lock && lem build                                         # all, with the packages: about 8 minutes for a service
DirectoryBuildPropsPath=$PWD/Directory.Build.props lem test   # the same with tests, 7 minutes (variable: only for services)
LIB/scripts/dafny-native.sh . -- --no-verify                  # bin/NAME, 1 to 2 minutes; --no-verify only after lem build passed
```

Work with the first two, and run the slow ones in the background when they pass. Only one `lem` at a time: `lem test` writes files next to
the sources of the packages.

Then **run the program** and try wrong input: a proof says nothing about what you did not specify.

## Mistakes that cost time

| Message or symptom | Do |
|---|---|
| *expression is not allowed to invoke a method* | give the call a line of its own: `var now := Clock.Now();` |
| *ambiguously refers to* | do not open both modules; `import S = Plus.Schema` and write `S.Ints()` |
| a function used as a value (`Text.PadStart`, `Title.Contains`) has the wrong type | defaults of parameters are lost: write `(s: string) => Text.PadStart(s, 3)` |
| types of lambdas not inferred | write them: `(id: nat, text: string) => ...` |
| `set`, `old`, `export`, `opened`, `invariant`, `by` as names | reserved words |
| `var (a, b) :- F();` is a syntax error | no patterns with `:-`: `var both :- F(); var (a, b) := both;` |
| slow with large input | `xs := xs + [x]` in a loop, or recursion on `xs[1..]`: see the skill dafny-proofs |
| `module Std does not exist` | `standard-libraries = true` under `[options]` |

For proofs that fail or time out use the skill **dafny-proofs**; for something that no module can do, **dafny-externs**.
