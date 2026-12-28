<p align="center"><img src="assets/icon.svg" alt="dafny-plus icon: a plus sign with a check mark" width="96" height="96"></p>

<h1 align="center">dafny-plus</h1>

<p align="center"><b>The everyday packages that Dafny was missing: write a backend, a client or a command-line tool,<br>
have it proved, and ship it as one native executable.</b></p>

<p align="center">
  <a href="https://github.com/illescasDaniel/dafny-plus/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/illescasDaniel/dafny-plus/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="Dafny 4.11.0" src="https://img.shields.io/badge/Dafny-4.11.0-0d7c6b">
  <img alt="Tested on Linux x64" src="https://img.shields.io/badge/tested%20on-Linux%20x64-4d6b65">
  <img alt="Not published yet" src="https://img.shields.io/badge/registry-not%20published%20yet-c98d06">
</p>

[Dafny](https://dafny.org) is a language in which you say what your code must do, and the compiler proves that it does. It is
a joy for algorithms, but it comes without standard input, HTTP or databases. These ten packages bring them, so that proofs
can be part of ordinary programs.

## A taste: a web service that cannot lose a cent

Split 10.00 between three people and the usual code charges 3 × 3.33: a cent is gone. Here the rule is part of the function,
and this does not compile until it is true **for every bill**. There is no proof to write.

<!-- from examples/split-bill/src/SplitBill.dfy -->
```dafny
// 10.00 for three is 3.34 + 3.33 + 3.33: no cent is lost,
// and nobody pays more than one cent extra.
function Split(cents: nat, people: Positive): (parts: seq<nat>)
  ensures |parts| == people && Sum(parts) == cents
  ensures forall a <- parts, b <- parts :: a <= b + 1
{
  Deal(cents / people, cents % people, people)
}

// Deals the shares out: `extra` people pay a cent more.
function Deal(each: nat, extra: nat, people: nat): (parts: seq<nat>)
  requires extra <= people
  ensures |parts| == people && Sum(parts) == each * people + extra
  ensures forall part <- parts :: each <= part <= each + 1
{
  if people == 0 then []
  else if extra > 0 then [each + 1] + Deal(each, extra - 1, people - 1)
  else [each] + Deal(each, 0, people - 1)
}

// The web service: GET /split reads a bill, gives it to Split, and answers with the shares.
// Anything that is not a bill gets a 422 that says why. Models see it as `split_bill`.
const Bills := App("Bills", "1.0", [
  Get("/split", Pure(Input2(Query("cents", NatsBetween(0, 1_000_000)),
                            Query("people", Positives(100)), Split)))
    .Returns(ListOf(Nats())).Summary("Share a bill fairly").Tool("split_bill")])

method Main()
  decreases *
{
  Start(Bills);
}
```

That is the [whole program](examples/split-bill/src/SplitBill.dfy), but for three imports and `Sum`, which adds up a list. It answers:

```console
$ curl '127.0.0.1:8080/split?cents=1000&people=3'
[334,333,333]
$ curl '127.0.0.1:8080/split?cents=ten&people=0'
{"title":"Unprocessable Content","status":422, ... "errors":[
  {"in":"query","name":"cents","message":"must be a whole number"},
  {"in":"query","name":"people","message":"must be at least 1"}]}
```

It also has its documentation at `/docs`, OpenAPI at `/openapi.json`, and at `/mcp` the tool `split_bill` for language models.

**Now break it.** Both of these are ordinary bugs, and neither gets as far as a test:

| You change | Dafny says |
|---|---|
| `Split` to the usual `seq(people, _ => cents / people)` | `a postcondition could not be proved`, pointing at `Sum(parts) == cents` |
| `Positives(100)` to `NatsBetween(0, 100)`, so somebody can ask for 0 people | `value does not satisfy the subset constraints`, pointing at `Split`, which wants at least one |

## A taste: a database

What to do is a value too. This function returns a **plan**, and the server performs it: in one transaction, all of it or nothing, and again when
somebody else got in the way.

<!-- from examples/tasks-server/src/Store.dfy -->
```dafny
function ChangeTask(account: nat, id: nat, change: TaskChange): Plan<Task> {
  MustChange(Change(Tasks, Changes(change), Own(account, id)), "There is no such task.").And(
  ReadTask(account, id).Then((task: Task) =>
  Telling(account, Changed(id), task)))
}
```

<!-- from examples/tasks-server/src/Api.dfy -->
```dafny
Patch("/tasks/{id}", Input3(Account, Id, Body(Json.TaskChangeSchema()), Store.ChangeTask))
  .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("Change some of a task")
```

`Account` is who is logged in, so nobody can forget to ask. Code in this style is made of functions over values that never change, up to the one
line that serves them.

A larger one, with accounts, three databases and live events, is the [task list](examples/tasks-server/README.md).

## How it works

<p align="center"><img src="assets/how-it-works.svg" alt="Your Dafny program is proved by Dafny, or refused with the line that is wrong; then it becomes C#, and .NET Native AOT makes one executable." width="880"></p>

Nothing in Dafny is changed: these are libraries, for the stock compiler. JSON schemas and database tables come from
your datatypes, `datatype {:json} {:table "notes"} Note(...)`: [derive](tools/README.md) writes them, and Dafny proves what it wrote. Program logic is pure and proved, and small C# files next to the
modules do the input and output. More: [architecture](docs/architecture.md).

## Packages

<p align="center"><img src="assets/packages.svg" alt="Your program on top; below it plus-web, then plus-rest, plus-http-server, plus-http and plus-sys on one side, the database packages on the other, and plus-core for all. plus-core, plus-rest and plus-web are pure Dafny; the others contain small C# files." width="880"></p>

| Package | What you do with it | Proved, for example |
|---|---|---|
| [**plus-web**](packages/plus-web/README.md) | a whole web service from your own functions: users, a transaction for each request, tools for models | nothing of its own: it is made of the parts below |
| [**plus-core**](packages/plus-core/README.md) | text, numbers, JSON, CSV, URLs, dates, sorting; one schema that reads, checks, writes and documents a datatype | what is written is read back unchanged |
| [**plus-sys**](packages/plus-sys/README.md) | console, files, environment, clock, other programs, random values, hashes, compression, shared state | a shared value always keeps its promise |
| [**plus-http**](packages/plus-http/README.md) | HTTP client, typed JSON client, router, forms, cookies, WebSockets, server-sent events | every request gets an answer |
| [**plus-http-server**](packages/plus-http-server/README.md) | HTTP and HTTPS server, middleware, sessions, rate limits, compression, large files | a rate limit lets no more through |
| [**plus-rest**](packages/plus-rest/README.md) | REST services from a table of endpoints, with OpenAPI and [MCP](https://modelcontextprotocol.io) tools, in the spirit of FastAPI | a service gets only what it accepts |
| [**plus-db**](packages/plus-db/README.md) | typed tables, queries, joins, sums; plans, transactions, migrations | no value ever becomes SQL; a plan of queries changes nothing |
| [**plus-sqlite**](packages/plus-sqlite/README.md) · [**plus-postgres**](packages/plus-postgres/README.md) · [**plus-mysql**](packages/plus-mysql/README.md) | the database behind plus-db: change one line to change it | |

## Start

Needs Linux x64 with `curl`, `unzip`, clang or gcc, and the zlib headers. The script puts the .NET SDK, Dafny and
[`lem`](https://lemmata.sh), the package manager, into `~/.cache/dafny-plus/tools`, and changes nothing else.

```bash
git clone https://github.com/illescasDaniel/dafny-plus && cd dafny-plus
```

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
| something larger | the [task list](examples/tasks-server/README.md), its [client](examples/tasks-client/src/Main.dfy) included |

[Getting started](docs/getting-started.md) goes on from here. Working with a coding agent? `new-project.sh` gives your project the
[skills](.claude/skills) that teach it these packages and proofs that stay proved.

## What a proof is worth here

- **Proved:** about 1,390 obligations in the packages: the examples in the table above, and that no index is out of bounds and
  nothing divides by zero. There is no `assume`.
- **Trusted:** Dafny and its C# compiler, .NET, and the small `*Externs.cs` files. Some 170 tests run them, on real
  databases and over real connections.
- **Not claimed:** that a program always answers, or answers in time.

The details, with every contract that is taken on trust: [proofs and trust](docs/proofs-and-trust.md).

## Status

Everything above works, on Dafny 4.11.0 and Linux x64; other platforms are untested. Nothing is in the
[Lemmata](https://lemmata.sh) registry yet, so for now you use a checkout. Names and signatures can still change.

## More

[Documentation](docs/INDEX.md) · [Decisions, and why](docs/INDEX.md#decisions) · [Benchmarks](docs/benchmarks.md) · [Changes](CHANGELOG.md) ·
[Plan and findings](PLAN.md)

To work on the packages: `scripts/check.sh` proves, tests and builds everything, and skips what did not change.

[MIT license](LICENSE).
