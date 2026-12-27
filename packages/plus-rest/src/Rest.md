# Plus.Rest

REST endpoints as data: which path, which inputs, which answers. From one table come the parsing and checking of
requests, the errors and the [OpenAPI](OpenApi.md) document. Package `plus-rest`; pure and verified. A program serves
the table with [`Plus.RestServer`](RestServer.md). `examples/tasks-server` is a complete one.

```dafny
datatype Action = ListNotes(limit: int) | CreateNote(title: string) | ReadNote(id: nat)

function Notes(): Api<Action> {
  Api("Notes", "1.0", [
    Get("/notes", Input1(QueryOr("limit", IntsBetween(1, 100), 20), (limit: int) => ListNotes(limit)))
      .Summary("All notes").Answers(200, S.ListOf(NoteSchema())),
    Post("/notes", Input1(Body(NewNote()), (title: string) => CreateNote(title)))
      .Answers(201, NoteSchema()).NeedsToken(),
    Get("/notes/{id}", Input1(Path("id", Ids()), (id: nat) => ReadNote(id)))
      .Answers(200, NoteSchema()).AnswersOnly(404)])
}
```

An endpoint turns a request into an **action**, a value of a datatype of your own. The service then works with
actions, never with raw requests.

## Inputs

| Input | From |
|---|---|
| `Path(name, reader)` | `{name}` in the path |
| `Query`, `OptionalQuery`, `QueryOr(name, reader, absent)`, `QueryList` | `?name=value`; a list is `?tag=a&tag=b` |
| `Header`, `OptionalHeader` | a request header |
| `Body(schema)` | the JSON body, with a schema of `Plus.Schema` |
| `Cookie`, `OptionalCookie` | a cookie |
| `FormField`, `OptionalFormField` | a field of a form that is sent as the body |
| `FormFile`, `OptionalFormFile`, `FormFiles` | files of a form, as [`Forms.Part`](../../plus-http/src/Forms.md): name, type and bytes |
| `BodyBytes(contentType)` | the body as it is: `BodyBytes("image/*")` |
| `Input1` ... `Input8` | several inputs and the function that makes the action; nest them for more |
| `NoInput(action)`, `Map`, `Both` | nothing; a changed input; two as a pair |

Readers say what the text of a parameter must be: `Strings`, `StringsBetween`, `Ints`, `IntsBetween`, `Nats`, `Bools`,
`Choice`, `Times`, and `Where(reader, rule, description)` for rules of your own. Each has an optional description for the
documentation.

## What a client gets when something is wrong

All problems of a request at once, as problem details (RFC 9457): 422, or 400 when the body is not JSON, 415 when it
is not sent as JSON in UTF-8, or as a form where one is wanted. At most 100 problems are listed. 401 without a token where one is needed, 404 and 405 (with `Allow`) for the path.

```json
{"title":"Unprocessable Content","status":422,"detail":"The request does not have what this endpoint takes.",
 "errors":[{"in":"query","name":"limit","message":"must be at most 100"},
           {"in":"body","pointer":"/title","message":"is missing"}]}
```

## Answers

`Reply(status, schema, value)`, `Created(location, schema, value)`, `NoContent()`, `ProblemResponse(status, detail)`,
`UnauthorizedResponse(detail)`, and everything in `Plus.Http.Message`. Without an endpoint for the new thing, use
`Reply(201, schema, value)` and not `Created`. `NeedsToken()` asks for a bearer token; whose it is,
a [`UserService`](RestServer.md) finds out. `Answers` and `AnswersWith(status, contentType)` are documentation: nothing checks that the service gives that answer.

**Language models** can use an endpoint that has a `.Tool("list_notes")`: see [`Plus.Mcp`](Mcp.md).

**Web pages** can send the token in a cookie: `Api(title, version, endpoints, Some("__Host-session"))`, with a session of
[`Plus.Http.Sessions`](../../plus-http-server/src/Sessions.md). A page of any site can make the browser send that cookie, so everything
but reading is then answered with 403 when it comes from another site; `Api.origins` lists the ones that may. A token in the
header needs no such check.

Browsers ask a server first (CORS) before a page of another site may send it something, except for a `POST` with the type of a form or
without any. Such a request is a 403 for every endpoint, also for those that need no token, unless its site is in `Api.origins`.

**Numbers.** `Nats()` and `Ints()` have no limits, but a database has: more than 64 bits is `OutOfRange` there. For the id of a row, use
`Ids()`, and for other numbers `IntsBetween(low, high)`; then it is a 422 that says why.

For `PATCH`, use `Editable` of [`Plus.Schema`](../../plus-core/src/Schema.md): it tells a field that is missing from one that is
null.

## Proved

| Lemma | Says |
|---|---|
| `DoIsRead` | an action is what the input of one of the endpoints read |
| `BodyHolds`, `QueryOrHolds`, `Input1Reads` ... `Input8Reads` | the rules of schemas and readers hold for the action: what [`RestServer`](RestServer.md) needs |
| `RefusalStatuses` | a refused request gets 400, 401, 403, 404, 405, 415 or 422 |

`Mistakes(api)` finds a path parameter that nobody reads, an input whose parameter is not in the path, and an endpoint
that an earlier one hides, and two different objects with the same name in the documentation, and an endpoint whose
inputs want the body in different ways (`Body` next to `FormField`).
