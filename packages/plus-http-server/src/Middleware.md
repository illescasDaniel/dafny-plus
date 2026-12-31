# Plus.Http.Middleware

Handlers around another handler, for what every request has in common. Package `plus-http-server`. Each one is a
`Server.Handler` itself, so they can be stacked in any order; the outermost sees a request first.

```dafny
var cors := new Middleware.Cors(Middleware.AnyOrigin, app);
var logged := new Middleware.Logged(cors);
var failure := Server.ServeHandler(Server.Local(8080), logged);
```

| Class | What it does |
|---|---|
| `Logged(next)` | a line on standard error for every answer: `2026-01-31T09:05:00.250Z GET /notes 200 3 ms`. Not the query, which can hold secrets. `Logged(next, Some(log))` writes it with a [`Plus.Log`](../../plus-sys/src/Log.md), as JSON if you like: `{"time":...,"message":"GET /notes","status":200,"milliseconds":3}` |
| `Checked(check, next)` | `check(request)` is a pure function that can answer instead: maintenance, blocked paths |
| `Changed(change, next)` | `change(request, response)` changes every response: security headers, for example |
| `Cors(policy, next)` | lets web pages of other origins use the server: answers preflight requests and adds the headers. `AnyOrigin` allows all; credentials (cookies) are never allowed |

`OtherOriginsGetNothing` proves that a page whose origin is not in the policy gets no permission header.

`OwnPagesOnly(origins)` is a check for `Checked`: `new Checked(OwnPagesOnly(), app)` answers 403 when a page of another site
makes a browser send anything but a `GET`, `HEAD` or `OPTIONS`. A server that knows its users by a cookie needs it (`Plus.Rest`
does the same by itself for tokens from a cookie). The rule is `Plus.Http.Origins.IsFromElsewhere`.

`OnlyHosts(hosts)` is one too: `new Checked(OnlyHosts(LocalHosts(8080)), app)` answers 421 when somebody asks for another name than
these. A server that knows no users and listens on your machine needs it: a page elsewhere can give a name of its own your address,
and then read everything (DNS rebinding). Behind a proxy, add the public name, or the one that the proxy sends. Live handlers do not pass
through here: `CheckedLive(check, live)` puts the same check before one of them.

`LoggedStream(next)` and `LoggedSocket(next)` write the line for live handlers ([`Server.Live`](Server.md)) when they end.

More handlers of this kind: [`RateLimit.Limited`](RateLimit.md), [`Compression.Compressed` and `Decompressed`](Compression.md).
Your own is a class with a `Handle` method that calls `next.Handle(request)`.
