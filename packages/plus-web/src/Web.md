# Plus.Web

A web service from functions. An endpoint is a path, what to read from the request, and a function of your own that gets it, typed and
checked. Package `plus-web`.

```dafny
function Newest(search: Option<string>, limit: nat): Plan<seq<Note>> {
  All(Notes.WhereSome(search, Text.Contains).OrderBy(Id.Descending()).Limit(limit))
}

const NotesApp := App("Notes", "1.0", [
  Get("/notes", OptionalQuery("search", Strings()).And(QueryOr("limit", NatsBetween(1, 100), 20)).To(Newest))
    .Returns(ListOf(NoteSchema())).Summary("The newest notes").Tool("list_notes")])

method Main() decreases * {
  var db := Sqlite.Open("notes.db");
  StartWith(NotesApp, db);
}
```

That serves the endpoint with all its checks, documentation at `/docs` and `/openapi.json`, tools for language models at `/mcp`, and a log.
`templates/service` is a whole one; `examples/tasks-server` has users, files, a stream and a WebSocket.

## An endpoint

`Get`, `Post`, `Put`, `Patch` or `Delete`, with a path and an input of [`Plus.Rest`](../../plus-rest/src/Rest.md), whose function returns
a [`Plan`](../../plus-db/src/Plans.md). Then what it answers, which is also what the documentation says:

| | Status | Body |
|---|---|---|
| `.Returns(schema)`, `.Returns(schema, 201)` | 200, or this one | what the function returns, as JSON |
| `.Creates(schema, x => path)` | 201, with `Location`; without a `/` at the start, it goes on from the path of the request | the new thing |
| `.ReturnsNothing()` | 204 | |
| `.Responds(status, contentType, x => response)` | this one | a page, a file, a cookie |

`Returns` can add headers: `headers := (note: Note) => [("ETag", TagOf(note))]`. After that:

- `.Summary(text)`, and `.Tool(name, description)` for language models.
- `.Limited(RateLimit.PerMinute(5))`: so many requests for each client, then 429. It counts for the endpoint, however its path is spelled, also as a tool.
  Behind a proxy, say who a client is: `client := (request: Request) => RateLimit.ClientBehind(1, request)` in the `App`.
- `.AnswersOnly(404)`: for the documentation. What a plan can stop with is not looked up, so say it yourself.

- **A function without effects** goes in `Pure(...)`: `Get("/split", Pure(Query("cents", Nats()).And(Query("people", Positives(100))).To(Split)))`.
- **An endpoint that reads nothing:** `NoInput(plan)`.
- **What a function needs is in its types.** `people: Positive` can be divided by, and only a schema that checks it fits there. So there is
  no check to forget, and nothing to prove. For types of your own, see `Refined` in [`Plus.Schema`](../../plus-core/src/Schema.md).

When the plan stops, the client gets problem details: 404 for `Missing`, 409 `Taken`, 403 `Forbidden`, 401 `Unauthorized`, 422 `NotValid`, and
the status of a `Refused`. For `Broken`: 409 for a duplicate or a broken reference, 422 for a value that the database cannot keep, 503 when trying again can help, and
else 500. The words of the database go to the log, with the method and the path, and never to the client.

## Users

```dafny
App(..., login := Some(WhoIs), cookie := Some("session"))       // function WhoIs(token: string): Plan<Option<string>>

Get("/tasks/{id}", Me(Ids()).And(Path("id", Ids())).To(ReadTask))
```

`Me(schema)` is who is logged in, as an input. An endpoint with it needs a token, without saying so; a function that gets the
user from it cannot be called for a stranger. Tokens come in the `Authorization` header, or in the cookie. For endpoints that need a user
and do not care which, there is `.NeedsToken()`, after what it answers: `Get(...).Returns(schema).NeedsToken()`. [`Plus.Logins`](Logins.md) keeps logins in the database.

## Telling others

A plan can `Tell(topic, message)`. With `feed := Some(Feed("/live"))`, the WebSocket at `/live` passes it on, once the changes are kept: to
everybody for topic `""`, and with users, to all connections of the user whose name is the topic. Who logs out hears no more after 30 seconds at
most (`checkSeconds`).

## Running it

| | |
|---|---|
| `Start(app)`, `StartWith(app, db)` | all of a `Main`: migrations, serving, and an exit code of 1 with a reason when it cannot |
| `NewSite(app, Some(db))` | the site, a `Server.Handler` |
| `Serve(site, next, options)` | serves `next`: the site, or your handler around it |

`App(..., log := Some(log))` writes a line for each request, and what goes wrong in the database, with a [`Plus.Log`](../../plus-sys/src/Log.md): as text or as lines of JSON. Without it they are plain lines on standard error.

`Options`: `config` (address, port, HTTPS, largest body), `cors`, `compressed`, `logged`, `live` for streams and WebSockets of your own, and `hosts`.
The environment variable `PORT` goes before the port of `config`. The address is written to standard error once the server listens there.

**Tests** need no network: `var answer := site.Ask(POST, "/notes?x=1", "{\"text\":\"Hi\"}", token);`, with `Sqlite.OpenMemory()` as the database. Then look at
`answer.status`, `answer.text`, `answer.Header(name)` and `answer.Cookie(name)`.

**Without a login, whoever reaches the server can do everything.** Such a server answers only when it is asked for as `localhost`, so that no
page elsewhere can use it through a browser. Behind a proxy, name it in `hosts`, or in the environment variable `HOST_NAMES`: `notes.example.com`,
or `notes.example.com:8443` when the port is not the usual one.

A `GET` performs its plan with `Look`, without a transaction; everything else, with `Perform`.

## When it does not fit

Effects other than a database, such as calls of other servers, need a method: then take
[`Plus.RestServer`](../../plus-rest/src/RestServer.md), where a class of yours handles actions, with the endpoints of `Plus.Actions`.

Nothing here is proved beyond what the types say; `tests/WebTests.dfy` and the examples try it. The parts underneath have their own proofs.
