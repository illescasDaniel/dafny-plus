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
    Get("/notes/{id}", Input1(Path("id", Nats()), (id: nat) => ReadNote(id)))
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
| `Input1` ... `Input8` | several inputs and the function that makes the action; nest them for more |
| `NoInput(action)`, `Map`, `Both` | nothing; a changed input; two as a pair |

Readers say what the text of a parameter must be: `Strings`, `StringsBetween`, `Ints`, `IntsBetween`, `Nats`, `Bools`,
`Choice`, `Times`, and `Where(reader, rule, description)` for rules of your own. Each has an optional description for the
documentation.

## What a client gets when something is wrong

All problems of a request at once, as problem details (RFC 9457): 422, or 400 when the body is not JSON, 415 when it
is not sent as JSON. 401 without a token where one is needed, 404 and 405 (with `Allow`) for the path.

```json
{"title":"Unprocessable Content","status":422,"detail":"The request does not have what this endpoint takes.",
 "errors":[{"in":"query","name":"limit","message":"must be at most 100"},
           {"in":"body","pointer":"/title","message":"is missing"}]}
```

## Answers

`Reply(status, schema, value)`, `Created(location, schema, value)`, `NoContent()`, `ProblemResponse(status, detail)`,
`UnauthorizedResponse(detail)`, and everything in `Plus.Http.Message`. `NeedsToken` only checks that there is a bearer
token; `BearerToken(request)` gives it to the service, which must check it.

## Proved

| Lemma | Says |
|---|---|
| `DoIsRead` | an action is what the input of one of the endpoints read |
| `BodyHolds`, `QueryOrHolds`, `Input1Reads` ... `Input8Reads` | the rules of schemas and readers hold for the action: what [`RestServer`](RestServer.md) needs |
| `RefusalStatuses` | a refused request gets 400, 401, 404, 405, 415 or 422 |

`Mistakes(api)` finds a path parameter that nobody reads, an input whose parameter is not in the path, and an endpoint
that an earlier one hides.
