# Plus.Http.JsonClient

Uses HTTP APIs that take and answer JSON. With a `Plus.Schema` for each value, there is no JSON in the program.
Package `plus-http`.

```dafny
var service := Service("https://example.com/api", Some(token));
var notes := Ask(service, GET, "/notes?limit=5", S.ListOf(NoteSchema()));
var added := AskWith(service, POST, "/notes", NewNote(), "Buy milk", NoteSchema());
var gone := Tell(service, DELETE, "/notes/7");
```

| Method | |
|---|---|
| `Ask(service, verb, path, answer)` | no body; the answer read with a schema |
| `AskWith(service, verb, path, schema, body, answer)` | a JSON body, and the same |
| `AskWithForm(service, verb, path, parts, boundary, answer)` | a form, with files ([`Forms`](Forms.md)), and the same |
| `Tell(service, verb, path)` | no body; the plain `Response`, for answers that are not JSON |

`Service` has the address, an optional bearer token and the options of `Plus.Http.Client`. Errors: `NoAnswer` (with the
error of the client), `Refused(status, message, problems)` for any status other than 200 to 299, with the texts of the
problem details if the server sent some, and `WrongAnswer` when the answer does not fit the schema. `Describe` makes one
line of any of them.

Between the address and the path there is always one `/`, whether you write it or not. The path goes into the URL as it is: use `Url.PercentEncode` and `Url.FormatQuery` for parts that are not constant.
