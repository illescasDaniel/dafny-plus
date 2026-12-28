<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-rest</h1>

<p align="center"><b>REST services from one table of endpoints, in the spirit of FastAPI, with a proof that every input is checked.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-http-server, plus-http, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--http--server%2C%20plus--http%2C%20plus--sys%2C%20plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-rest.svg" alt="From one table of endpoints come checked requests, a list of all problems, OpenAPI, a documentation page and tools for language models. The service gets only actions that it accepts." width="880"></p>

You write what an endpoint takes and answers. Reading, checking, error messages, documentation and tools for language models come from
that, so they cannot disagree.

```dafny
Get("/notes", QueryOr("limit", NatsBetween(1, 100), 20).To(...)).Summary("The newest notes")
  .Answers(200, ListOf(NoteSchema())).Tool("list_notes")
Post("/notes", Body(NewNote()).To(...)).Answers(201, NoteSchema()).NeedsToken().Tool("add_note")
Get("/notes/{id}", Path("id", Ids()).To(...)).Answers(200, NoteSchema()).AnswersOnly(404)
```

What stands at `...` is up to you. There are two ways to go on:

| | An input is given to | Take it for |
|---|---|---|
| [**plus-web**](../plus-web/README.md) | a function of yours, which returns what to do with the database | nearly everything |
| `RestServer`, here | a constructor of your `Action`, which a class of yours carries out | effects of any kind, such as calls of other servers |

In the second case the class says what it takes for granted, here for a `datatype Action = List(limit: nat) | ...`:

```dafny
ghost predicate Accepts(action: Action) { action.List? ==> 1 <= action.limit <= 100 }
```

**A service whose endpoints do not guarantee that does not compile.** The rule is checked once, by the input, and nobody has to remember it.

## Modules

| | |
|---|---|
| [Rest](src/Rest.md) | the table: paths, parameters, bodies, forms, files, cookies, answers |
| [Actions](src/Actions.md), [RestServer](src/RestServer.md) | endpoints for a class of yours, with or without users; `/docs` and `/openapi.json` |
| [OpenApi](src/OpenApi.md) | the OpenAPI 3.1 document and a page to read |
| [Mcp](src/Mcp.md) | endpoints as tools for language models, at `/mcp` |

## Why it is like this

- **All problems at once.** A wrong request gets one answer (422, as problem details) with everything that is wrong and where.
- **Who asks comes first.** Without a good token there is a 401, before the parameters and the body are looked at.
- **Inputs are put together by their types.** `Path("id", Ids()).And(Body(NewNote())).To(Change)`: when `Change` takes something else, or
  in another order, it does not compile.
- **No second way in.** A tool call goes through the same checks as a request, so what is safe for your users is as safe for
  their models. [The decision](../../docs/decisions/endpoints-as-data.md).
- **Pages of other sites are refused** when they try to change something with somebody's cookie.
- **Tested without a network:** `app.Handle(request)` is all of it.
- **Not here:** OAuth, and that the service answers what `Answers` says: that is documentation.
- **Parameters have the schemas of bodies.** `Ids()` or `Times()` means the same in a path, in a query and in JSON.

A small service is [split-bill](../../examples/split-bill/src/SplitBill.dfy), a large one the [task list](../../examples/tasks-server/README.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
