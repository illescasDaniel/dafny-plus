<p align="center"><img src="assets/icon.svg" alt="dafny-plus icon: a plus sign with a check mark" width="96" height="96"></p>

<h1 align="center">dafny-plus</h1>

<p align="center"><b>The everyday packages that Dafny was missing: write a backend, a web page, a desktop program or a command-line tool,<br>
have it proved, and ship it as one native executable.</b></p>

<p align="center">
  <a href="https://github.com/illescasDaniel/dafny-plus/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/illescasDaniel/dafny-plus/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="Dafny 4.11.0" src="https://img.shields.io/badge/Dafny-4.11.0-0d7c6b">
  <img alt="Tested on Linux x64" src="https://img.shields.io/badge/tested%20on-Linux%20x64-4d6b65">
  <img alt="Not in the registry yet" src="https://img.shields.io/badge/registry-not%20yet-c98d06">
</p>

[Dafny](https://dafny.org) is a language in which you say what your code must do, and the compiler proves that it does. It is
a joy for algorithms, but it comes without standard input, HTTP or databases. These packages bring them, so that proofs
can be part of ordinary programs.

## A taste: a service, from the datatype to the client

Split 10.00 between three people and the usual code charges 3 × 3.33: a cent is gone. This is a whole service that cannot do
that: [two files](examples/split-bill/src), database and client included.

**1. The datatypes, with annotations.** They say what a bill looks like as JSON and in the database. `dafny-plus derive` writes the schemas
and the table from them, with their proofs: `NewBillSchema()`, `BillSchema()`, `Bills`.

<!-- from examples/split-bill/src/Model.dfy -->
```dafny
datatype {:json} NewBill = NewBill(
  {:between 1, 100}
  title: string,

  {:between 1, 1_000_000}
  cents: nat,

  {:between 1, 100}
  people: Positive)

datatype
  {:json}
  {:table "bills"}
Bill = Bill(
  {:generated}
  id: nat,

  title: string,
  cents: nat,
  people: Positive)
```

**2. The rule.** It is part of the function, which does not compile until it is true **for every bill**. There is no proof to write.

<!-- from examples/split-bill/src/Model.dfy -->
```dafny
// 10.00 for three is 3.34 + 3.33 + 3.33: no cent is lost,
// and nobody pays more than one cent extra.
function Split(cents: nat, people: Positive): (shares: seq<nat>)
  ensures |shares| == people && Sum(shares) == cents
  ensures forall a <- shares, b <- shares :: a <= b + 1
{
  Deal(cents / people, cents % people, people)
}

// Deals the shares out: `extra` people pay a cent more.
function Deal(each: nat, extra: nat, people: nat): (shares: seq<nat>)
  requires extra <= people
  ensures |shares| == people && Sum(shares) == each * people + extra
  ensures forall share <- shares :: each <= share <= each + 1
{
  if people == 0 then []
  else if extra > 0 then [each + 1] + Deal(each, extra - 1, people - 1)
  else [each] + Deal(each, 0, people - 1)
}
```

**3. The database.** These functions return a **plan**: what to do, as a value. The server performs it in one transaction, all of it or nothing.

<!-- from examples/split-bill/src/SplitBill.dfy -->
```dafny
function Add(bill: NewBill): Plan<Bill> {
  Insert(Bills, Bill(0, bill.title, bill.cents, bill.people))
}

function SharesOf(id: nat): Plan<seq<nat>> {
  Find(Bills.Where(BillId.Is(id)), "There is no such bill.").Map((bill: Bill) =>
  Split(bill.cents, bill.people))
}
```

**4. The endpoints.** Each names one of those functions, and the types have to fit. With `.Tool`, language models can use it too.

<!-- from examples/split-bill/src/SplitBill.dfy -->
```dafny
const BillApp := App("Bills", "1.0", [
  Post("/bills", Body(NewBillSchema()).To(BillStore.Add))
    .Returns(BillSchema(), 201).Summary("Add a bill").Tool("add_bill"),
  Get("/bills/{id}/shares", Path("id", Ids()).To(BillStore.SharesOf))
    .Returns(ListOf(Nats())).AnswersOnly(404).Summary("What everybody pays, in cents").Tool("split_bill")],
  BillStore.Migrations)
```

**5. The client.** It uses the same datatypes and schemas, so there is no JSON to write or read, and `split-bill Dinner 1000 3` is a `NewBill` too.
`:-` stops at the first error.

<!-- from examples/split-bill/src/SplitBill.dfy -->
```dafny
method AskForShares(server: Service, bill: NewBill) returns (shares: Result<seq<nat>, Error>) {
  var added :- AskWith(server, POST, "/bills", NewBillSchema(), bill, BillSchema());
  shares := Ask(server, GET, "/bills/" + Format.Nat(added.id) + "/shares", ListOf(Nats()));
}
// ... in `Client`:
var bill := Commands.Read(NewBillSchema(), arguments);
```

One executable is both. Start it with `split-bill`, and in another terminal:

```console
$ split-bill Dinner 1000 3
Dinner: 3.34 + 3.33 + 3.33
$ curl 127.0.0.1:8080/bills/1/shares
[334,333,333]
$ curl 127.0.0.1:8080/bills -H 'Content-Type: application/json' -d '{"title":"Dinner","cents":"ten","people":0}'
{"title":"Unprocessable Content","status":422, ... "errors":[
  {"in":"body","pointer":"/cents","message":"must be a whole number"},
  {"in":"body","pointer":"/people","message":"must be at least 1"}]}
```

It also has its documentation at `/docs`, OpenAPI at `/openapi.json`, and the tools for models at `/mcp`.

**Now break it.** Both of these are ordinary bugs, and neither gets as far as a test:

| You change | Dafny says |
|---|---|
| `Split` to the usual `seq(people, _ => cents / people)` | `a postcondition could not be proved`, pointing at `Sum(shares) == cents` |
| `people: Positive` in `Bill` to `people: nat`, so a bill for nobody can be stored | `value does not satisfy the subset constraints`, pointing at `Split`, which wants at least one |

A larger one, with accounts, three databases, live events and a page, is the [task list](examples/tasks-server/README.md).

## In a browser

A page is a function of its state, with hooks as in React. Dafny proves that the page always shows what the function says, and there is no JavaScript to write:

<!-- from packages/plus-ui/tests/UiTests.dfy -->
```dafny
function Counter(use: Hooks): Html {
  var count := use.State("count", 0);
  Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
}
```

`dafny-plus build` makes one `index.html` of it, small and [fast](docs/benchmarks.md#web-pages): about as fast as with Svelte, and faster than with React. Requests to a server have types: `use.Load("notes", Fetch("/notes", ListOf(NoteSchema())))`.
Tests say what a user does, and run without a browser or, the same ones, [in a real one](packages/plus-ui-test/README.md):

<!-- from templates/page/tests/PageTests.dfy -->
```dafny
function {:scenario} Remembers(): Scenario {
  Scenario("the list is still there tomorrow").Given(Added("Call Ana")).When(Reload).Then(Shows("Call Ana")).Then(HasValue("What is to do?", ""))
}
```

More: [plus-ui](packages/plus-ui/README.md).

## In a window

The page of a desktop program calls your functions, and the web view of the system draws it, with the GPU. No server, no port, one executable of a few megabytes. This is
from a template, and in the page it is `await exportNotes()`:

<!-- from templates/desktop/src/Calls.dfy -->
```dafny
  // Asks where, and says where it was written. None: the user changed their mind.
  function {:call} ExportNotes(): Task<Option<string>> {
    ChooseNewFile("notes.txt").Then((path: Option<string>) =>
      if path.None? then Done(None)
      else Notes.Read().Then((notes: seq<Note>) => WriteText(path.value, AsText(notes)).As(path)))
  }
```

The page can be plain HTML, TypeScript, React, or what else makes files. `dafny-plus dev` shows changes as you write, and `dafny-plus package` makes an installer. A service like the one above
fits in as well: [Stargazer](examples/stargazer/README.md) is one in a window, with a menu, dialogs and a sky in WebGL.

<p align="center"><img src="assets/stargazer.webp" alt="Stargazer: a night sky drawn with WebGL, with marks where something was seen, and the logbook next to it." width="880"></p>

The page can be in Dafny too. [Jars](examples/jars/README.md) has not a line of anything else, and it is proved that its jars add up:

<p align="center"><img src="assets/jars.webp" alt="Jars: a shelf with six glass jars, each filled as high as money is left, and below it what was taken out." width="880"></p>

## How it works

<p align="center"><img src="assets/how-it-works.svg" alt="Your Dafny program is proved by Dafny, or refused with the line that is wrong; then it becomes C#, and .NET Native AOT makes one executable." width="880"></p>

Nothing in Dafny is changed: these are libraries, for the stock compiler. JSON schemas and database tables come from
your datatypes: the tool [`dafny-plus`](tools/README.md) writes them, and Dafny proves what it wrote. The same tool proves, tests and builds. Program logic is pure and proved, and small C# files next to the
modules do the input and output. More: [architecture](docs/architecture.md).

## Packages

<p align="center"><img src="assets/packages.svg" alt="Your program on top; below it plus-web and plus-test, then plus-rest, plus-http-server, plus-desktop, plus-http, plus-sys, plus-crypto and plus-mail on one side, the database packages, plus-ui and plus-ui-test on the other, plus-redis, plus-mongo, plus-s3, plus-zstd and plus-stardict beside them, and plus-core with plus-regex, plus-formats and plus-unicode for all. These four, plus-mail, plus-s3, plus-stardict, plus-rest, plus-web and plus-test are pure Dafny; the others contain small C# files, or JavaScript for plus-ui." width="880"></p>

| Package | What you do with it | Proved, for example |
|---|---|---|
| [**plus-web**](packages/plus-web/README.md) | a whole web service from your own functions: users, a transaction for each request, tools for models | nothing of its own: it is made of the parts below |
| [**plus-test**](packages/plus-test/README.md) | tests of a service as given, when, then: in the program or against an address, with many cases, and with requests made from its schemas | a request that is made to be wrong is refused by the schema |
| [**plus-core**](packages/plus-core/README.md) | text, numbers, JSON, TOML, CSV, URLs, dates, time zones, sorting; one schema that reads, checks, writes and documents a datatype, as JSON, CSV or the arguments of a command | what is written is read back unchanged |
| [**plus-regex**](packages/plus-regex/README.md) | regular expressions, `Regex.Parse(@"\d{4}-\d\d").Find(text)` | what is found is what the pattern means, and its time grows only with the text |
| [**plus-formats**](packages/plus-formats/README.md) | YAML, XML, Markdown (TOML is in plus-core); HTML of others, read, searched with CSS selectors and made safe | XML is read back as written; no script gets through, whoever wrote the Markdown or HTML |
| [**plus-unicode**](packages/plus-unicode/README.md) | normal forms, comparing without capital letters, and kinds of characters, in all scripts | both normal forms of a text say the same, and no mark is lost |
| [**plus-sys**](packages/plus-sys/README.md) | console, files, environment, clock, other programs, settings, logs, colours and questions in a terminal, zip and tar, random values, hashes, shared state, caches, several things at once | a shared value always keeps its promise |
| [**plus-crypto**](packages/plus-crypto/README.md) | passwords, encryption, signatures, tokens (JWT), codes of an authenticator app | a token that is accepted was signed by one of your keys, and keeps all of the rules |
| [**plus-mail**](packages/plus-mail/README.md) | e-mail with HTML and files, sent through your mail server | no text can become a header, another part or a second mail |
| [**plus-http**](packages/plus-http/README.md) | HTTP client, typed JSON client, router, forms, cookies, WebSockets, server-sent events | every request gets an answer |
| [**plus-desktop**](packages/plus-desktop/README.md) | desktop programs: functions that a page calls, menus, tray, dialogs, notifications, windows, the GPU | a link never takes the window to another site |
| [**plus-ui**](packages/plus-ui/README.md) | web pages: functions with hooks that return HTML and CSS as values, requests, saved state | a page shows what its state says; no text becomes code |
| [**plus-ui-test**](packages/plus-ui-test/README.md) | tests of pages as given, when, then: without a browser, and the same ones in a real one | nothing of its own: what "Add" means is one function for both |
| [**plus-http-server**](packages/plus-http-server/README.md) | HTTP and HTTPS server, middleware, sessions, rate limits, compression, large files | a rate limit lets no more through |
| [**plus-rest**](packages/plus-rest/README.md) | REST services from a table of endpoints, with OpenAPI and [MCP](https://modelcontextprotocol.io) tools, in the spirit of FastAPI | a service gets only what it accepts |
| [**plus-db**](packages/plus-db/README.md) | typed tables, queries, joins, sums; plans, transactions, migrations; jobs for later and schedules | no value ever becomes SQL; a plan of queries changes nothing |
| [**plus-sqlite**](packages/plus-sqlite/README.md) · [**plus-postgres**](packages/plus-postgres/README.md) · [**plus-mysql**](packages/plus-mysql/README.md) | the database behind plus-db: change one line to change it | |
| [**plus-redis**](packages/plus-redis/README.md) | Redis or Valkey: a cache, counters, locks, limits and messages between programs | nothing of its own: each part of a command is sent with its length |
| [**plus-mongo**](packages/plus-mongo/README.md) | MongoDB with the types of your program, and transactions | a text of a user never becomes an operator such as `$gt` |
| [**plus-s3**](packages/plus-s3/README.md) | files in buckets of Amazon S3, MinIO, R2 and others; links for browsers | a signature is for one request |
| [**plus-zstd**](packages/plus-zstd/README.md) | `.zst` files, in memory or of any size, also as archives | never more than you accept |
| [**plus-stardict**](packages/plus-stardict/README.md) | dictionaries in the format of StarDict: two million words searched in a tenth of a second, with a test of yours | a search finds exactly the words that the test takes |

## Start

Needs Linux x64 with `curl`, `unzip`, clang or gcc, and the zlib headers. The script puts the .NET SDK, Dafny and
[`lem`](https://lemmata.sh), the package manager, into `~/.cache/dafny-plus/tools`, and changes nothing else.

```bash
git clone https://github.com/illescasDaniel/dafny-plus && cd dafny-plus
```

Without git: unpack the archive of the [latest release](https://github.com/illescasDaniel/dafny-plus/releases/latest), and go into its folder.

```bash
scripts/setup.sh && source ~/.cache/dafny-plus/tools/env.sh
```

```bash
scripts/new-project.sh service ~/notes
```

| To make | Start from |
|---|---|
| a command-line tool | `scripts/new-project.sh program ~/sums`, and the [small examples](examples/README.md) |
| a backend | `scripts/new-project.sh service ~/notes`: REST, SQLite, OpenAPI and tools for models |
| a web page | `scripts/new-project.sh page ~/list` |
| a desktop program | `scripts/new-project.sh desktop ~/notes` with a page in TypeScript, `desktop-react` for React; or the [smallest one](packages/plus-desktop/README.md) |
| something larger | the [task list](examples/tasks-server/README.md), its [client](examples/tasks-client/src/Main.dfy) included |

[Getting started](docs/getting-started.md) goes on from here. Working with a coding agent? `new-project.sh` gives your project the
[skills](.claude/skills) that teach it these packages and proofs that stay proved ([how they were tested](docs/decisions/skills.md)).

## What a proof is worth here

- **Proved:** about 1,900 obligations in the packages: the examples in the table above, and that no index is out of bounds and
  nothing divides by zero. There is no `assume`.
- **Trusted:** Dafny and its C# compiler, .NET, and the small `*Externs.cs` and `.js` files. Some 270 tests run them, on real
  databases and over real connections.
- **Not claimed:** that a program always answers, or answers in time.

The details, with every contract that is taken on trust: [proofs and trust](docs/proofs-and-trust.md).

## Speed

The same jobs in other languages, each written the usual way there, on 4 cores of a shared cloud machine:

| | dafny-plus | C# | Go | Node | Python |
|---|---|---|---|---|---|
| CSV to JSON, 100,000 rows | 179 ms | 88 ms | 145 ms | 279 ms | 428 ms |
| filter 100,000 lines of JSON | 173 ms | 104 ms | 278 ms | 137 ms | 240 ms |
| count the words in 10 MB | 115 ms | 61 ms | 588 ms | 338 ms | 161 ms |
| REST and SQLite: read one row | 59,354/s | 89,995/s | 63,032/s | 95,309/s | 12,773/s |
| REST and SQLite: read 20 rows | 27,951/s | 58,237/s | 27,195/s | 38,642/s | 8,730/s |
| REST and SQLite: add a row | 20,559/s | 24,358/s | 20,536/s | 17,955/s | 10,749/s |

So programs are in the range of Go and Node, services in that of Go, and C# without proofs is up to 2.1 times as fast. Memory, waiting times, the libraries, and what is uneven about this:
[benchmarks](docs/benchmarks.md).

## Status

Everything above works, on Dafny 4.11.0 and Linux x64; other platforms are untested, but for the windows of plus-desktop, which CI also opens on Windows and macOS. Nothing is in the
[Lemmata](https://lemmata.sh) registry yet, so for now you use a checkout or a [release](https://github.com/illescasDaniel/dafny-plus/releases). Names and signatures can still change.

## More

[Documentation](docs/INDEX.md) · [Decisions, and why](docs/INDEX.md#decisions) · [Benchmarks](docs/benchmarks.md) · [Changes](CHANGELOG.md) ·
[Plan and findings](PLAN.md)

To work on the packages: `scripts/check.sh` proves, tests and builds everything, and skips what did not change.

[MIT license](LICENSE).
