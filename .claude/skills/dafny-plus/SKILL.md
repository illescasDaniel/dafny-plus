---
name: dafny-plus
description: Write programs in Dafny with the dafny-plus libraries (Plus.*) - command-line tools, web pages, desktop programs, REST services, databases, HTTP clients, WebSockets, MCP tools - as one native executable. Use whenever a Dafny program has to read input, files, JSON, a network or a database, when lemmata.toml names a plus-* package, or when the user wants to start a Dafny project.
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
LIB/scripts/new-project.sh service ~/notes       # or: program, page, desktop, desktop-react
```

`lemmata.toml` must name **all** packages, also those that only others need: plus-web needs plus-rest, plus-db,
plus-http-server, plus-http, plus-sys, plus-core; a database needs plus-db, plus-sys, plus-core.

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
| TOML, YAML | `Plus.Toml` (plus-core), `Plus.Yaml` (plus-formats): `Toml.OfText(ConfigSchema(), text)` makes a datatype with `{:json}` |
| XML; Markdown, and HTML from texts of users | `Plus.Xml`, `Plus.Markdown` (plus-formats): `Markdown.ToHtml(text)` is safe as it is |
| HTML of others: take things out of a page; put it into yours | `Plus.Dom` (plus-formats): `Dom.Parse`, `Dom.Find(page, "td.price a[href]")`, `TextOf`, `Rows`; `SafeHtml.Clean(html)`, never your own replacing |
| CSV, dates, URLs, sorting | `Plus.Rows` for the rows of a datatype, `Plus.Csv`, `Plus.Date`, `Plus.Url`, `Plus.Sort` |
| time, random values, tokens, SHA-256 | `Plus.Clock`, `Plus.Random`, `Plus.Hash` |
| time zones | `Plus.Zones.Load("Europe/Madrid")`, then `zone.Format(instant)`, `zone.At(local)` |
| passwords; encryption; signatures; tokens (JWT); codes of an authenticator app | `Plus.Passwords`, `Plus.Sealed`, `Plus.Signatures`, `Plus.Jwt`, `Plus.Codes` (package plus-crypto) |
| send mail | `Plus.Mail`, `Plus.Smtp` (package plus-mail), in a job |
| work for later, or every night | `Plus.Jobs` (plus-db): `Later.Add(job)` in a plan, `Jobs.Start(...)` in `Main`; `Plus.Cron` for the schedule alone |
| another protocol over TCP or TLS | `Plus.Tcp` |
| several things at once | `Plus.Parallel`: `Map` for a function on all cores, `Run` for requests, `Start` and `Wait` for one beside the rest |
| keep what was found; try again | `Plus.Caches`; `Plus.Retry` |
| other programs; gzip and Brotli | `Plus.Process`; `Plus.Compress` |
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

## A service, step by step

As in `LIB/templates/service`; keep model, store and API in **separate modules**, because `Plus.Tables` and `Plus.Schema` share
names such as `Ints` and `Nats`. Of your own names, avoid those of `Plus.Schema` (`Names`, `Page`, `Part`, `Problem`) in a module that opens it.

1. **Model**: annotated datatypes, `datatype {:json} {:table "notes"} Note({:generated} id: nat, {:between 1, 100} text: string)`. Rules belong here and nowhere
   else. Write each note on a line of its own above its field, as in `LIB/templates/service/src/Model.dfy`. Then `LIB/scripts/dafny-plus.sh derive src` writes `Model.derived.dfy` with `NoteSchema()`, the table `Notes` and columns such as `NoteText`. Never change
   that file; run it again after each change of the datatypes. Everything with `{:json}` is shown to clients: when a column must not be,
   make a datatype of its own for the row, without `{:json}`, in a module of its own (`LIB/examples/tasks-server/src/Rows.dfy`).
2. **Store**: `Migrations` as a list that only grows, and **a function for each endpoint that
   returns a `Plan`**. Read `LIB/packages/plus-db/src/Plans.md` first. A function on data of a user has the user as its first parameter, and
   every query starts from one that filters by it (`TasksOf` and its lemma `OnlyOwnTasks` in `tasks-server`).
3. **API**: a table of `Get(path, Path("id", Ids()).And(Body(NewNoteSchema())).To(Store.Function)).Returns(schema)`. The function comes last and has no arguments
   there. More than two or three query parameters are a datatype: `QueryOf(FilterSchema())`. For `PATCH`, `{:changes "NoteChange"}` on the row. Ids in paths are `Ids()`,
   not `Nats()`: a database cannot hold every number. The user is `Me(Ids())`; do not read the token yourself, and do not take the user from the
   path or the body.
4. **Main**: open the database, `Web.StartWith(app, db)`. With handlers of your own around it: `NewSite`, then `Serve`.
5. **Tests**: scenarios, as in `LIB/templates/service/tests/NotesTests.dfy`; all words are in `LIB/packages/plus-test/src/Test.md`. A `function {:scenario} Name(): Scenario`, with parameters and
   `{:cases [("", 422), ("milk", 201)]}` when it is about several values, and one `method {:site} Open() returns (site: Site)` with `site := InProcess(TheApp, db)`. `LIB/scripts/dafny-plus.sh test` writes
   the `{:test}` methods. Make steps of your own (`AddNote(text)`, `LoggedIn(name)`) instead of repeating requests. Test refusals, one account reaching for the data of another
   (`LIB/examples/tasks-server/tests/ApiTests.dfy`), and add one scenario with `Explore(TheApp)`. For what needs more, `site.Ask(GET, "/books?limit=2", token := t)` gives an `Answer`.

**Write plans like this.** One step for each line, the type of every parameter written, the closing brackets together at the end:

```dafny
function Lend(id: nat, to: string): Plan<Book> {
  Find(Books.Where(Id.Is(id)), "There is no such book.").Then((book: Book) =>
  MustChangeOr(Change(Books, [Lent.To(Some(to))], Id.Is(id).AndAlso(Lent.Is(None))), Taken("It is lent.")).And(
  Tell("", "lent " + book.title).As(book.(lent := Some(to)))))
}
```

- `Then` when the next step is a plan, `Map` when it is a value; `And` and `As` when they do not need what came before. Stop with `Stop(Taken("..."))`, `Check`, `OrStop`, `Find`; the status follows
  from the reason. `IfTaken` for a unique column.
- **Change only if it is still so**, as here: put the condition into the change. Reading first only gives a better answer.
- A list that may grow long: `Continued(query, after, limit)` with `.Returns(Parts("BookPart", BookSchema()))`; `Paged` only when people want page numbers. No `Offset` of your own.
- Prefer a type to a check: `Positives(100)` gives a `Positive`, `Refined` makes your own. Then the function needs no `requires`.
- `Insert` returns the row with its id. Reading it again makes transactions collide on PostgreSQL.
- Many rows: `InsertAll`, not `ForEach` with `Insert`. State from one item to the next: `Fold`.
- Mail, calls of other servers: not in a plan. Write down that it is to be done, and let a method do it.

Everything runs in parallel. For handlers of your own, `Handle` has no `modifies` clause, so changing a field is an error of the verifier: use the
database or `Plus.Shared`. Transactions run again after a conflict, so a `Work` of `Plus.Db` must not send mail or print.

**A desktop program.** The page calls functions, `await dafny.add("milk")`; mark them with `{:call}` and run `derive`. Each returns a `Task`:

```dafny
function {:call} Export(text: string): Task<Option<string>> {
  ChooseNewFile("notes.txt").Then((path: Option<string>) => if path.None? then Done(None) else WriteText(path.value, text).As(path))
}
```

- State between calls: `Cell(name, schema, initial)`, changed with `Change`, never `Read` and then `Write`. A database: `site := Some(site)` and `Fetch`.
- Say the type of each parameter of a lambda, and use `.As<nat>(n)` where a `Task<nat>` is wanted. A long chain times out: make functions of its parts.
- Test with `Play(task, question => reply)`; prove what a call may ask for with `AsksOnly`. No window is needed for either.
- Never build a script for `Evaluate` out of data; news go to the page with `Tell`. No cookies, WebSockets or streams in a window. `Start` belongs into `Main`.
- `dafny-plus dev` while you write the page. Without a screen: `xvfb-run -a bin/NAME`. All of it: `LIB/packages/plus-desktop/src/Desktop.md`.

**A web page.** A view is a function `Hooks -> Html`, named by `[page] view` in `lemmata.toml`. Read `LIB/packages/plus-ui/src/Ui.md` first; `LIB/templates/page` is a whole one:

```dafny
function App(use: Hooks): Html {
  var names := use.Load("names", Fetch("/names", ListOf(Strings())));
  var search := use.State("search", "");
  Body([Input().Bind(search).Hint("Search"), match names
    case Loading => P("Please wait")
    case Ready(all) => Ul(Each(all, (name: string) => Li(name).Key(name)))
    case Refused(message) => P(message)])
}
```

- Each hook has a name that is unique in its component; a component used twice gets `use.At("left")`. What a load depends on belongs in its name.
- `Change((n: int) => n + 1)` when the new value comes from the old one, `Set` otherwise. Tasks are values: join them with `.And` and `.Then`, and give the result to `OnClick`.
- Lists that change need `.Key(...)`. From some hundreds of rows on, `Cached(RowView, (row, isSelected, state.slot))` with a function that has a name.
- Looks are constants: `const Card := Look([Padding("1rem"), Hover([...]), Narrow(600, [...])])`, then `.Style(Card)`.
- Test with scenarios of `Plus.PageTest` (package plus-ui-test): `Scenario("...").Given(Type("What is to do?", "milk")).When(Click("Add")).Then(Shows("1 of 1 left"))`, and one `method {:site} Open()` with `PageOf(App)`. All words are in
  `LIB/packages/plus-ui-test/src/PageTest.md`. `dafny-plus test`, and with `--browser chromium` the same in a browser. Things are found by label, words or hint, never by class; when two have the name, add `.Inside("...")`.
- JavaScript only for what Dafny has no words for, such as a chart library: `Script("name", input, value, output)` in Dafny, `scripts.name = value => ...;` in a `.js` file in `src`.
  `Call` is for the desktop program.

**A desktop program with a page in Dafny:** `[page]` in `lemmata.toml` next to a `Main` with `Start(..., page := "page")`. Copy `LIB/examples/jars`: a model that both sides open, `Calls.dfy` with `{:call}`,
`Page.dfy` with `import Program = CallsPage` (written by `derive`), and after a change `use.Reload(...)`. News of the program: `use.On("changed", ...)`.

**Tools for models.** Name them with a verb (`add_task`), describe when to use each one and which other one is better. Leave out
what a model should not do. Calls go through the same token and input checks as requests.

## Check, in this order

```bash
LIB/scripts/dafny-plus.sh verify [src/X.dfy]                  # proves your files, or one, also one of tests/: 20 to 60 s
LIB/scripts/dafny-plus.sh test                                # the {:test} methods, without proofs: 20 to 60 s
lem lock && lem build                                         # all, with the packages: about 8 minutes for a service
DirectoryBuildPropsPath=$PWD/Directory.Build.props lem test   # the same with tests, 7 minutes (variable: only for services)
LIB/scripts/dafny-plus.sh build -- --no-verify                # bin/NAME, 1 to 2 minutes; --no-verify only after lem build passed
```

Work with the first two, and run the slow ones in the background when they pass. Only one `lem` at a time: `lem test` writes files next to
the sources of the packages.

Then **run the program** and try wrong input: a proof says nothing about what you did not specify.

## Mistakes that cost time

| Message or symptom | Do |
|---|---|
| *expression is not allowed to invoke a method* | give the call a line of its own: `var now := Clock.Now();` |
| `Plan<int>` is not `Plan<nat>`; *not an instance of* | name the type at the call in the lambda, `Telling<nat>(...)`, or a function of its own with a result type |
| *type of the receiver is not fully determined* in a lambda | write the type of the parameter: `(note: Note) => note.id` |
| *wrong number of arguments (got 0 ...)* at `.To(Change)` | a constructor is no function: `.To((id: nat, title: string) => Change(id, title))` |
| *value does not satisfy the subset constraints* at a function in `.To(...)` | an input is wider than the parameter: `Positives`, `NatsBetween`, `Refined` instead |
| *member does not exist* in a `.derived.dfy`, or it is *not up to date* | `LIB/scripts/dafny-plus.sh derive src` |
| *ambiguously refers to* | do not open both modules; `import S = Plus.Schema` and write `S.Ints()` |
| a function used as a value (`Text.PadStart`, `Title.Contains`) has the wrong type | defaults of parameters are lost: write `(s: string) => Text.PadStart(s, 3)` |
| types of lambdas not inferred | write them: `(id: nat, text: string) => ...` |
| `set`, `old`, `export`, `opened`, `invariant`, `by` as names | reserved words |
| `var (a, b) :- F();` is a syntax error | no patterns with `:-`: `var both :- F(); var (a, b) := both;` |
| slow with large input | `xs := xs + [x]` in a loop, or recursion on `xs[1..]`: use `Plus.Buffers`, and see the skill dafny-proofs |
| `module Std does not exist` | `standard-libraries = true` under `[options]` |

For proofs that fail or time out use the skill **dafny-proofs**; for something that no module can do, **dafny-externs**.
