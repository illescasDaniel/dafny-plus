# Plus.Http.Router

Routes as data and a total, verified dispatch. Pure Dafny, no externs.

```dafny
import opened Plus.Http.Message
import Plus.Http.Router

// A handler: (state, request, captured parameters) -> (new state, response)
function Hello(visits: nat, request: Request, parameters: Router.Parameters): (nat, Response) {
  (visits + 1, TextResponse(200, "hello " + parameters["name"] + "\n"))   // needs "name" in parameters: see below
}

function Api(): seq<Router.Route<nat>> {
  [ Router.Route(GET, Router.P("/hello/{name}"), Hello) ]
}

Router.Dispatch(Api(), state, request)        // (State, Response), for every request
Router.Run(Api(), state, requests)            // the same over a sequence of requests
```

- A pattern is `/`-separated; `{name}` captures one decoded segment. A name used twice must capture
  the same value. There is no wildcard for "the rest of the path" yet.
- The first route that accepts the request wins.
- No route for the path: 404. Routes for the path but not the method: 405 with `Allow`. A path
  that is not valid percent-encoded UTF-8: 400. In these three cases the state is unchanged.
- A `HEAD` request that no route accepts goes to the matching `GET` route; the server drops the body. `Allow`
  lists `HEAD` wherever it lists `GET`.
- Handlers are total functions: they cannot block, fail or perform effects. For handlers that need
  effects, use the lower level of `Plus.Http.Server`.
- Handlers should check `name in parameters` (or use `Router.ResolveFound`): the type does not say
  which names a pattern captures.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `FillOfMatch` | `Fill(pattern, Match(pattern, segments).value) == Some(segments)`: what was captured rebuilds the path |
| `ResolveFound` | the chosen route has the request's method (or is a `GET` route for a `HEAD` request that no route accepts), its pattern matches, the parameters are the captured ones, and no earlier route accepts the request |
| `ResolveNotFound` | 404 only when no route has a pattern for the path |
| `ResolveMethodNotAllowed` | `Allow` is non-empty, lists only methods some route accepts for the path (`HEAD` where `GET` is), and never the request's own |
| `UnroutedRequests` | without a route the state is unchanged and the status is 400, 404 or 405 |
| `DispatchPreserves`, `RunPreserves` | if every handler keeps a property of the state, so do `Dispatch` and `Run` |
| `RunOfConcat` | running two groups of requests is running the first, then the second from the state it leaves |
| `RunWithoutReader` | a request that leaves the state unchanged can be removed from a sequence without changing the final state or any other response: why the server may handle it in parallel |
| `DispatchAnswersWith` | if every handler answers with a status in `S`, `Dispatch` answers within `S + {400, 404, 405}` |

`examples/http-notes` uses the last three to prove that its store stays valid under any sequence of
requests and that it only ever answers 200, 201, 204, 400, 404 or 405.
