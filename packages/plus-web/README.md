<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-web</h1>

<p align="center"><b>A web service from your own functions: checked inputs, a database, users, documentation and tools for models.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-rest, plus-db, plus-http-server, plus-http, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--rest%2C%20plus--db%20and%20theirs-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-web.svg" alt="A request is read and checked by the input; a function of yours gets typed values and returns a plan; plus-web performs it in one transaction and answers." width="880"></p>

An endpoint is a path, what to read from the request, and a function. This is all of the web part of the
[template for services](../../templates/service):

<!-- from templates/service/src/Api.dfy -->
```dafny
const NoteEndpoints: Endpoints := [
  Get("/notes", OptionalQuery("search", StringsBetween(1, 100)).And(OptionalQuery("after", StringsBetween(1, 4096)))
                  .And(QueryOr("limit", Positives(100), 20)).To(Store.Newest))
    .Returns(Parts("NotePart", NoteSchema())).Summary("The newest notes, and in `next` the `after` for those behind them")
    .Tool("list_notes", "Lists the newest notes, or those that contain a text. For more, ask again with `next` as `after`."),
  Post("/notes", Body(NewNoteSchema()).To(Store.Add))
    .Creates(NoteSchema(), PlaceOf).Summary("Add a note").Tool("add_note"),
  Get("/notes/{id}", Path("id", Ids()).To(Store.Read))
    .Returns(NoteSchema()).AnswersOnly(404).Summary("One note").Tool("read_note"),
  Delete("/notes/{id}", Path("id", Ids()).To(Store.Remove))
    .ReturnsNothing().AnswersOnly(404).Summary("Remove a note")]
```

The functions know nothing of HTTP:

<!-- from templates/service/src/Store.dfy -->
```dafny
function Found(search: Option<string>): Query<Note> {
  Notes.WhereSome(search, NoteText.Contains).OrderBy(NoteId.Descending())
}

// The newest first; with a text, only those that contain it. `after` is where the last answer ended.
function Newest(search: Option<string>, after: Option<string>, limit: Positive): Plan<Part<Note>> {
  Continued(Found(search), after, limit)
}

function Read(id: nat): Plan<Note> { Find(Notes.Where(NoteId.Is(id)), "There is no such note.") }
```

`StartWith(app, db)` serves that, with migrations, a log, `/docs`, `/openapi.json` and `/mcp`.

## Modules

| | |
|---|---|
| [Web](src/Web.md) | endpoints, apps, users, errors, news over a WebSocket, serving |
| [Logins](src/Logins.md) | logins of browsers, kept in the database |

## Why it is like this

- **Types instead of proofs.** `Me(Ids())` is the user, so a function that needs one cannot be called without; `Positives(100)` can be
  divided by. What used to be a condition with a lemma is a parameter now.
- **One line for one fact.** The status, the JSON and the documentation of an answer come from the same `.Returns(...)`, so they
  cannot disagree.
- **One transaction for each request that can change something.** A function that stops, for whatever reason, leaves nothing behind. A `GET` only looks, without one: when others write between two of its queries, the second sees that.
- **The words of the database stay here.** The log gets them; the client gets the kind of problem.
- **Closed by default.** Without users, the server answers only on the machine itself. With `Me` and no `login`, it does not start.
- **Not here:** passwords and OAuth, and effects on other systems than the database. [The decision](../../docs/decisions/plans.md).

For tests as given, when, then, see [plus-test](../plus-test/README.md). Used by [split-bill](../../examples/split-bill/src/SplitBill.dfy), in two files, and by the [task list](../../examples/tasks-server/README.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
