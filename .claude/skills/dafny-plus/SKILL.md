---
name: dafny-plus
description: Write programs in Dafny with the dafny-plus libraries (Plus.*) - command-line tools, web pages, desktop programs, REST services, HTTP clients, MCP tools, databases, Redis, MongoDB, S3, YAML, XML, HTML, regular expressions, encryption, mail - as one native executable. Use whenever a Dafny program has to read input, files, JSON, a network or a database, when lemmata.toml names a plus-* package, or when the user wants to start a Dafny project.
---

# Programs with dafny-plus

Dafny with a standard library for real programs. Three rules save most of the time:

1. **Read before you write:** the guide for what you make, and the `.md` of each module that you will use. They are short and exact. Do not guess a name from another language.
2. **Do not write what a module already has.** Look into the table below first.
3. **Do not prove the packages again.** `verify`, `test` and `build` of `dafny-plus.sh` are all you need, and take a minute each.

**Where things are.** `LIB` below is the dafny-plus checkout: this repository, or the folder to which the `path`s in
`lemmata.toml` lead (without the `/packages/...` at the end).

- `LIB/packages/PACKAGE/src/Module.md`: how to use a module. `Module.dfy` next to it: exact signatures and lemmas.
- `LIB/examples/tasks-server`, `tasks-client`, `tasks-model`: a complete service and its client. **Copy its patterns.**
- `LIB/templates/program`, `service`, `page`, `desktop`: the small starting points.

## Start

```bash
source ~/.cache/dafny-plus/tools/env.sh          # after LIB/scripts/setup.sh; also puts lem, dafny and dotnet on the PATH
LIB/scripts/new-project.sh service ~/notes       # or: program, page, desktop, desktop-react
```

`lemmata.toml` must name **all** packages, also those that only others need: plus-web needs plus-rest, plus-db,
plus-http-server, plus-http, plus-sys, plus-core; a database needs plus-db, plus-sys, plus-core.

## Guides

In the folder `guides` next to this file. A command-line program needs none.

| You make | Read |
|---|---|
| a REST service, or anything with a database: plans, endpoints, logins, tests of a service, tools for models | [guides/service.md](guides/service.md) |
| a web page in Dafny | [guides/page.md](guides/page.md) |
| a desktop program; with a page in Dafny, the guide for pages too | [guides/desktop.md](guides/desktop.md) |

## Which module

| Need | Module |
|---|---|
| arguments, environment, exit code | `Plus.Env` |
| standard input and output | `Plus.Console` |
| files | `Plus.Files`, with `Plus.Path`; `Files.Below(folder, "**/*.md")` for many; zip and tar: `Plus.Archive` |
| settings of a program | `Plus.Settings`: `Settings.Load(SettingsSchema(), "notes.toml", "NOTES", arguments)`, from a file, the environment and options |
| say what happens | `Plus.Log`: `log.Info("saved", [Log.Number("id", 3)])`; `Log.JsonLines` for programs that collect logs |
| colours, tables, progress, questions, passwords | `Plus.Terminal` |
| split, trim, search, pad; numbers from and to text | `Plus.Text`; `Plus.Parse`, `Plus.Format` |
| your datatypes as JSON, or as tables | `{:json}`, `{:table "notes"}` on the datatype and `LIB/scripts/dafny-plus.sh derive src`: all annotations in `LIB/tools/README.md` |
| datatypes with several constructors as JSON | the same: `{"type":"added","id":7}` |
| the arguments of a command-line program | `datatype {:json} Command = Add(...) \| Done(id: nat)` and `Plus.Commands`: options, errors and the usage come from it |
| JSON that is not like the datatype | `Plus.Schema` by hand (rules, optional fields, all errors at once); `Plus.Json` for JSON of unknown shape |
| search, take apart, replace by a pattern | `Plus.Regex` (package plus-regex): `Regex.Parse(@"(?<year>\d{4})")`, then `Find`, `All`, `Matches`, `Replace`, `Split` |
| accents, capital letters and kinds of characters in all scripts; keys to search by | `Plus.Unicode` (package plus-unicode): `Nfc`, `Nfd`, `Fold`, `Lower`, `SameFold`, `IsMark`; for protocols `Text.EqualsIgnoreAsciiCase` |
| TOML, YAML | `Plus.Toml` (plus-core), `Plus.Yaml` (plus-formats): `Toml.OfText(ConfigSchema(), text)` makes a datatype with `{:json}` |
| XML; Markdown, and HTML from texts of users | `Plus.Xml`, `Plus.Markdown` (plus-formats): `Markdown.ToHtml(text)` is safe as it is |
| HTML of others: take things out of a page; put it into yours | `Plus.Dom` (plus-formats): `Dom.Parse`, `Dom.Find(page, "td.price a[href]")`, `TextOf`, `Rows`; `SafeHtml.Clean(html)`, never your own replacing |
| QR codes | `Plus.Qr` (package plus-formats) |
| CSV, dates, URLs, sorting | `Plus.Rows` for the rows of a datatype, `Plus.Csv`, `Plus.Date`, `Plus.Url`, `Plus.Sort` |
| time, random values, tokens, SHA-256 | `Plus.Clock`, `Plus.Random`, `Plus.Hash` |
| time zones | `Plus.Zones.Load("Europe/Madrid")`, then `zone.Format(instant)`, `zone.At(local)` |
| passwords; encryption; signatures; tokens (JWT); codes of an authenticator app | `Plus.Passwords`, `Plus.Sealed`, `Plus.Signatures`, `Plus.Jwt`, `Plus.Codes` (package plus-crypto); scrypt, for data that has it already: `Plus.Scrypt` |
| send mail | `Plus.Mail`, `Plus.Smtp` (package plus-mail), in a job |
| work for later, or every night | `Plus.Jobs` (plus-db): `Later.Add(job)` in a plan, `Jobs.Start(...)` in `Main`; `Plus.Cron` for the schedule alone |
| another protocol over TCP or TLS | `Plus.Tcp` |
| several things at once | `Plus.Parallel`: `Map` for a function on all cores, `Run` for requests, `Start` and `Wait` for one beside the rest |
| keep what was found; try again | `Plus.Caches`; `Plus.Retry` |
| other programs; gzip and Brotli; `.zst` files | `Plus.Process`: `Run`, `RunUntil` for one that ends with a window or a job, `Launch` for one that can be stopped; `Plus.Compress`; `Plus.Zstd` (package plus-zstd) |
| write a file so that it is never there by half; read any part of a large one | `Files.Replace(path, bytes)`; `Files.OpenParts(path)`, then `ReadAt(offset, most)` |
| single files of a large archive, in any compression | `Archive.ExtractSome(reader, folder, wanted)` |
| copy with progress; move without replacing; free space; how much is in a folder | `Plus.Files`: `OpenNew` + `Pump`, `MoveNew`, `FreeSpace`, `Measure` |
| a large zip, written piece by piece | `Archive.CreateZip`, `AddEntry`, `Files.Pump` |
| wait until shared state changes; one thread at a time | `cell.WaitUntil(p, ms)`, `Shared.NewLock()` |
| the address of this machine in the local network | `Tcp.LanAddress()` |
| dictionaries of StarDict | `Plus.StarDict` (package plus-stardict): `Open`, `Find(d, StarDict.Is(w), StarDict.IsWord(w))`, `Article` |
| call an HTTP API | `Plus.Http.JsonClient`; `Plus.Http.Client` for anything else, and for streams |
| an API for others | `Plus.Web`, with the inputs of `Plus.Rest`; `Plus.RestServer` only for effects on more than a database; never `Plus.Http.Router` by hand, unless the service is a pure function |
| tools for language models (MCP) | `.Tool("name")` on an endpoint |
| a database | `Plus.Tables` + `Plus.Plans` (`Plus.Db` for methods, streams of rows, migrations), opened with `Plus.Sqlite`, `Plus.Postgres` or `Plus.Mysql` |
| a cache, counters, locks, limits or messages that several programs share | `Plus.Redis` (package plus-redis), also for Valkey: `cache.Set`, `Redis.Cached`, `Redis.Allow`, `Redis.TryLock`; `cache.Do([...])` for the rest |
| MongoDB | `Plus.Mongo`, `Plus.Documents` (package plus-mongo): places like `At("year", S.Ints())`, then as with tables |
| files in S3, MinIO, R2 | `Plus.S3` (package plus-s3): `Put`, `Get`, `Upload`, `Download`, `Link` for browsers |
| browsers: logins, forms, uploads | `Plus.Logins`, `Plus.Rest` (`FormField`, `FormFile`), `Plus.Http.Transfer` for large files |
| live events | `Tell` in a plan + `Web.Feed`; `Plus.Http.WebSocket` (`Rooms`), `Plus.Http.Events` |
| a web page | `Plus.Ui`, `Plus.Css`, `Plus.PageTest`; `LIB/scripts/new-project.sh page`, which has tests with Playwright in `e2e/` too |
| a window: a desktop program with HTML | `Plus.Desktop`: `Start`, functions with `{:call}`; `LIB/scripts/new-project.sh desktop` (TypeScript) or `desktop-react`; with a database: `LIB/examples/stargazer` |
| tests of a service | `Plus.Test`: `Scenario(...).Given(...).When(...).Then(...)`, with `Plus.Like` for JSON; add plus-test to `lemmata.toml` |
| downloads that go on after a break, videos that start in the middle, 304 | `Plus.Http.Transfer.ServeFile`; the rules alone are in `Plus.Http.Ranges` |
| one check of the login before everything, streams and WebSockets too; headers such as CSP for all answers | `Plus.Http.Middleware`: `Gate`, `Gated`, `AllBehind` |
| CORS, log, compression, rate limits | `Plus.Http.Middleware`, `Compression`, `RateLimit` |
| state that requests share | a database, or `Plus.Shared` |

## The shape of a program

1. **Pure core, thin shell.** Compute in `function`s over immutable datatypes. One or two `method`s with `decreases *` do the
   reading and writing. Put the rule that matters in an `ensures` or a lemma of the core.
2. **Effects return `Result`.** In a method that returns a `Result`, `var x :- Call();` passes a failure on. At the edge,
   `match` it, print to standard error and `Env.Exit(1)`. Never drop a `Result` that matters; `var _ :=` says that it does not.
3. **One error text per place:** turn error datatypes into words with a function like `ResponseTo` in `Plus.Web`. Users get a
   short sentence, the log gets the details.
4. **Text is `string` (characters), data is `seq<uint8>`.** Convert with `Plus.Utf8`.

## Check, in this order

```bash
LIB/scripts/dafny-plus.sh verify [src/X.dfy]     # proves your files, or only one, also one of tests/
LIB/scripts/dafny-plus.sh verify --users src/X.dfy    # and those that need it, after a change of a contract
LIB/scripts/dafny-plus.sh test                   # the {:test} methods, without proofs
LIB/scripts/dafny-plus.sh build                  # proves src/ and packages of your own, and then makes bin/NAME
```

When `verify`, `test` and `build` pass, you are done with proofs. (`verify tests/X.dfy` proves tests, for those that call functions with a `requires`.) The packages of dafny-plus were proved before their release: `lem build`, `lem test` and `build --all` prove them again, which takes 15 minutes or more and
several GB of memory (exit code 137 when there is not enough), and says nothing about your program. They are for people who publish a package.

Then **run the program** and try wrong input: a proof says nothing about what you did not specify.

## Mistakes that cost time

| Message or symptom | Do |
|---|---|
| *expression is not allowed to invoke a method*; `new C(...)` or a call as an argument, or `return buffer.Contents();`; `var a, b := F(), G();` with methods | give each call a line of its own: `var now := Clock.Now();` |
| `Plan<int>` is not `Plan<nat>`; *not an instance of* | name the type at the call in the lambda, `Telling<nat>(...)`, or a function of its own with a result type |
| *type of the receiver is not fully determined* in a lambda | write the type of the parameter: `(note: Note) => note.id` |
| *wrong number of arguments (got 0 ...)* at `.To(Change)` | a constructor is no function: `.To((id: nat, title: string) => Change(id, title))` |
| *value does not satisfy the subset constraints* at a function in `.To(...)` | an input is wider than the parameter: `Positives`, `NatsBetween`, `Refined` instead |
| *member does not exist* in a `.derived.dfy`, or it is *not up to date* | `LIB/scripts/dafny-plus.sh derive src tests`. What is in `module NotesModel` gets the module `NotesModelDerived`, and a table the name of the note `{:table "accounts"}`, here `Accounts` |
| a wrong field in JSON or YAML is not refused | unknown fields are ignored; compare the names yourself when a typing mistake matters |
| *Verification of ... timed out* | smaller lemmas, and `hide *;` with `reveal` for what a lemma needs: the skill dafny-proofs. Never a longer limit |
| *ambiguously refers to*, also of a constructor or constant that two opened modules have | do not open both modules; `import S = Plus.Schema` and write `S.Ints()`. `Plus.Ui` and your own model are worth opening, little else is |
| a function used as a value (`Text.PadStart`, `Title.Contains`) has the wrong type | defaults of parameters are lost: write `(s: string) => Text.PadStart(s, 3)` |
| types of lambdas not inferred | write them: `(id: nat, text: string) => ...` |
| `set`, `old`, `label`, `export`, `opened`, `invariant`, `by`, `class`, `is` as names, or *invalid CasePattern*, *invalid Ident* | reserved words |
| *module Format does not exist*, *unresolved identifier: Some*, *uint8* | `import Plus.Format`; `import opened Std.Wrappers` has `Option` and `Result`; `import opened Std.BoundedInts` has `uint8` |
| *unresolved identifier: NoteSchema* | `derive` made it: `import opened NotesDerived`, where `Notes` is the module with the type, also in `Notes` itself when a field has the type of another module |
| *module Passwords does not exist*, with the import there | its package is not in `lemmata.toml` |
| *member 'Rules' does not exist in type 'Rules'* | a module and a datatype with one name: give one of them another |
| *type conversions are not supported to this type*, at `book as Ledger` | a type with a rule is no conversion: `var sound: Ledger := book;`, where the rule is known |
| *expected seq<(string, Json)>, found Json* at `Json.Get(json, ...)` | it takes the fields of an `Object`: `Json.Get(json.fields, ...)` |
| `var (a, b) :- F();` is a syntax error | no patterns with `:-`: `var both :- F(); var (a, b) := both;` |
| slow with large input | `xs := xs + [x]` in a loop, or recursion on `xs[1..]`: use `Plus.Buffers`, and see the skill dafny-proofs |
| *Pipe is broken* at a proof, or exit code 137 | no error in the code: too little memory. With several agents on one machine `export DAFNY_PLUS_PROOFS=2` for all of them, or `verify -- --cores:1` |
| *note: these 40 values are made again at each call* | a `const` for the list: it is made once |
| `module Std does not exist` | `standard-libraries = true` under `[options]` |

For proofs that fail or time out use the skill **dafny-proofs**; for something that no module can do, **dafny-externs**.
