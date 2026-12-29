# Plus.RestServer

Serves a [`Plus.Rest`](Rest.md) API. You write a `Service`: a method that carries out one action.

**Most services need less than this:** in [`Plus.Web`](../../plus-web/src/Web.md) endpoints call functions, and there is no service to write. Take
this module when a request has effects on more than a database, such as calls of other servers.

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
network. It also answers `GET /openapi.json` and `GET /docs`, unless one of your endpoints takes these paths: `/{name}` does.

**`Accepts`** is what the service may take for granted about an action. `New` requires `Fits`: a proof that whatever
the endpoints read is accepted. So a rule is checked once, by the input, and the compiler of the service knows it. With
`Accepts` always true there is nothing to prove. Otherwise the lemmas of `Plus.Rest` help:

```dafny
QueryOrHolds("limit", NatsBetween(1, 100), 20, "", call, (n: nat) => 1 <= n <= 100);
```

For the rules of a body, `BodyHolds(NewNote(), call)` needs `S.Correct(NewNote())`, which takes a lemma of a few lines: copy
`NewNoteIsCorrect` and `NotesFit` from [`RestTests.dfy`](../tests/RestTests.dfy). When the service does not rely on a rule, leave it out of
`Accepts`: the input checks it all the same.

**Users.** For endpoints that `NeedsToken()`, write a `UserService<Action, User>` and use `NewWithUsers`. `User` is what
you know about a user, an account number for example.

```dafny
class TaskService extends RestServer.UserService<Action, int> {
  ghost predicate Accepts(action: Action, user: Option<int>) { user.None? ==> action.Register? }

  method Identify(token: string) returns (r: Result<int, Response>) decreases * { ... }   // look the token up
  method Handle(action: Action, user: Option<int>, request: Request) returns (response: Response)
    requires Accepts(action, user)
  { ... }
}
```

`Identify` comes before the parameters and the body are read, so a stranger gets a 401 and nothing else. `user` is
`Some` exactly for the endpoints that need a token; with an `Accepts` like the one above, forgetting `.NeedsToken()` at an
endpoint is an error of the verifier. `NewWithUsers(api, service, name)` takes a function that writes a user as text, for
inputs with `Me`; without it, such an API is refused. With `New`, and no users, a service has to look at the token itself.

The token is the bearer token in `Authorization`, or the cookie that `Api.tokenCookie` names. `Identify` gets either; try
[`Plus.Http.Sessions`](../../plus-http-server/src/Sessions.md) first and then your accounts.

**Models.** [`Plus.Mcp`](Mcp.md) offers endpoints as tools to language models, through the same checks.

**Beside the endpoints.** Streams and WebSockets are routes of the server, not endpoints:
`Server.ServeHandler(config, app.value, [Server.Streaming(GET, "/export", handler), Server.Sockets("/live", handler)])`.
`Rest.TokenOf` tells them who asks, by the same rules.

**State.** `Handle` runs in parallel and has no `modifies` clause, so Dafny rejects a service that changes objects.
Keep state in a database (`plus-db`) or in a `Plus.Shared` variable.
