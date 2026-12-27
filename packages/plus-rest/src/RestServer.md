# Plus.RestServer

Serves a [`Plus.Rest`](Rest.md) API. You write a `Service`: a method that carries out one action.

```dafny
class NoteService extends RestServer.Service<Action> {
  const db: Db.Database
  constructor (db: Db.Database) { this.db := db; }

  ghost predicate Accepts(action: Action) { action.ListNotes? ==> 1 <= action.limit <= 100 }

  method Handle(action: Action, request: Request) returns (response: Response)
    requires Accepts(action)
    decreases *
  { ... }
}

var service := new NoteService(db);
NotesFit(service);                                  // the lemma below
var app := RestServer.New(Notes(), service);        // Failure(mistakes) for a wrong table
var failure := Server.ServeHandler(Server.Local(8080), app.value);
```

`App` is a `Server.Handler`: put `Plus.Http.Middleware` around it, or call `app.Handle(request)` in a test, without a
network. It also answers `GET /openapi.json` and `GET /docs`.

**`Accepts`** is what the service may take for granted about an action. `New` requires `Fits`: a proof that whatever
the endpoints read is accepted. So a rule is checked once, by the input, and the compiler of the service knows it. With
`Accepts` always true there is nothing to prove. Otherwise the lemmas of `Plus.Rest` help, as in
`examples/tasks-server`:

```dafny
QueryOrHolds("limit", IntsBetween(1, 100), 20, "", call, (n: int) => 1 <= n <= 100);
```

**State.** `Handle` runs in parallel and has no `modifies` clause, so Dafny rejects a service that changes objects.
Keep state in a database (`plus-db`) or in a `Plus.Shared` variable.
