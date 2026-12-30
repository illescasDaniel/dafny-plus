# Plus.Http.Message

HTTP requests and responses as immutable data. Pure Dafny, no externs, no networking.

```dafny
import opened Plus.Http.Message

var request := Request(GET, "/users/a%20b", "page=2", [("Accept", "*/*")], []);
request.Segments()            // Success(["users", "a b"])
request.Parameter("page")     // Some("2")
request.Header("accept")      // Some("*/*")       header names ignore ASCII case
request.BodyText()            // Result<string, Utf8.Error>
request.BodyJson(DecodeUser)  // Result<User, BodyError>; any decoder of Plus.Json

TextResponse(200, "hello\n")              // text/plain; charset=utf-8
JsonResponse(201, Json.Object([("id", Json.OfInt(1))]))    // application/json, from a Plus.Json value
EmptyResponse(204)
NotFoundResponse()   BadRequestResponse("why")   MethodNotAllowedResponse([GET, PUT])
response.WithHeader("Location", "/notes/1")
```

| Type | Shape |
|---|---|
| `Method` | `GET \| HEAD \| POST \| PUT \| PATCH \| DELETE \| OPTIONS \| Custom(name)`; `ParseMethod` / `MethodName` |
| `Headers` | `seq<(string, string)>`: ordered, a name may repeat; `HeaderValue`, `SetHeader`, `RemoveHeader` |
| `Request` | `Request(verb, path, query, headers, body: seq<uint8>, client := "")`; `client` is the IP address a server got it from |
| `Response` | `Response(status: nat, headers, body: seq<uint8>)` |

`path` and `query` are kept **as sent**, still percent-encoded; `Segments()` and `Parameters()` decode
them and can fail. (PLAN.md sketched `path: seq<string>` and `query: map`; keeping the raw text lets
a malformed path become a 400 instead of being lost.)

Proved lemmas:

| Lemma | Statement |
|---|---|
| `MethodNameOfParse` | `MethodName(ParseMethod(name)) == name` |
| `HeaderValueOfSet` | after `SetHeader(h, n, v)`, looking up `n` in any spelling gives `Some(v)`; other names are unchanged |
| `HeaderValueOfRemove`, `HeaderValueOfConcat` | the same for `RemoveHeader` and for `+` |

`BodyJson` fails with `NotText(...)` or `NotJson(...)`; `DescribeBodyError` turns either into text for a 400 answer.
It does not look at `Content-Type`. It reads the bytes without making their text (`JsonBytes.Parse` of plus-core), which is proved to be
the same as `BodyText` and then `Json.Parse`. For a datatype with a schema, `Schema.OfBytes(schema, request.body)` is faster: it does not
make the tree of JSON either.

Not here yet: cookies, content negotiation, status constants.
