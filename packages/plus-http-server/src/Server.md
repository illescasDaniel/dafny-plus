# Plus.Http.Server

An HTTP and HTTPS server (HTTP/1.1, and HTTP/2 over TLS). Package `plus-http-server`; externs in
`ServerExterns.cs`, over Kestrel, the web server of ASP.NET Core.

```dafny
import Plus.Http.Server

method Main() decreases * {
  // The only effect in the program. Returns when listening fails, or with Stopped after SIGTERM or Ctrl-C.
  var failure := Server.Serve(Server.Local(8080), Api(), initialState);
}
```

HTTPS takes a certificate (followed by its intermediates) and its unencrypted key, as PEM files:

```dafny
Server.Config("*", 443, Server.Tls("fullchain.pem", "privkey.pem"), 1024 * 1024, 30_000, 1000, 64)
```

| Level | Use |
|---|---|
| `Serve(config, routes, initial)` | a routed, pure API (`Plus.Http.Router`) |
| `ServeWith(config, step, initial)` | any pure `(State, Request) -> (State, Response)` |
| `Start(config, step, initial)` → `Running` with `Stop()` and `Wait()` | the same in the background; `Routed(routes)` is the `step` of a routed API |
| `ServeHandler(config, handler)` | a `Handler`: a class whose method answers requests and can have effects (files, databases, other servers) |
| `ServeHandler(config, handler, live)` | the same, and `Live` handlers for streams and WebSockets, see below |
| `ServeWhile(config, handler, program)` | the same while `program.Run()` works, then stop; for tests, and for servers that also do something else |
| `Listen(config)`, `Listener.Accept()`, `Exchange.Request()`, `Exchange.Reply(response)`, `Listener.Stop()` | your own loop |

```dafny
class Files_ extends Server.Handler {
  const folder: string
  constructor (folder: string) { this.folder := folder; }

  method Handle(request: Message.Request) returns (response: Message.Response) {
    var read := Files.ReadBytes(folder + "/index.html");
    return if read.Success? then Message.BytesResponse(200, "text/html", read.value) else Message.NotFoundResponse();
  }
}
...
var files := new Files_("/srv/site");
var failure := Server.ServeHandler(Server.Local(8080), files);
```

`Server.Handler` is a [`Handling.Handler`](../../plus-http/src/Handling.md), and all methods here take one of those.

For a REST API over this, with typed parameters and checked bodies, see package `plus-rest`. Your own loop:

```dafny
var listener :- Server.Listen(Server.Local(8080));
while true decreases * {
  var exchange :- listener.Accept();
  var request := exchange.Request();
  ...                                    // read files, call other services, ...
  var _ := exchange.Reply(response);     // reply to every exchange
}
```

## Streams and WebSockets

An ordinary handler gets a whole request and gives a whole response. For anything else, give `ServeHandler` or `ServeWhile`
a list of live handlers, each with its path:

```dafny
var live := [
  Server.Streaming(GET, "/ticks", ticks),                             // a StreamHandler
  Server.Streaming(POST, "/files", upload, Some(10_000_000_000)),     // with a limit of its own for the body
  Server.Sockets("/chat/{room}", chat)];                              // a SocketHandler
var failure := Server.ServeHandler(config, app, live);
```

```dafny
class Ticks extends Server.StreamHandler {
  constructor () {}
  method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
    decreases *
  {
    var _ := stream.Start(Response(200, [("Content-Type", Events.ContentType)], []));
    var n, open := 0, true;
    while open decreases * {
      var _ := stream.Write(Events.ToBytes(Events.Event(Format.Nat(n))));
      n := n + 1;
      open := stream.Wait(1000);      // false when the client left or the server stops
    }
    return None;
  }
}
```

| `Stream` | |
|---|---|
| `Read()` | the next bytes of the body, `[]` at its end; `BodyTooLarge`, `BodyTooSlow` or `ConnectionLost`, and `Refusal(error)` is the response for each |
| `Start(head)`, `Write(bytes)` | status and headers, then the body, sent at once. `Write` waits for a slow client |
| `SendFrom(file, from, count)` | a part of an open file as the body, without bringing it into the program. `Plus.Http.Transfer` uses it |
| `Wait(milliseconds)` | a pause that ends early, with `false`, when it is time to end |

- A handler returns `Some(response)` instead of starting, or `None` after it. A response **after** `Start`, or a failed
  `expect`, breaks the connection: the client sees that something is missing.
- Give `Start` a `Content-Length` when you know it, for a progress bar. Files are in [`Plus.Http.Transfer`](Transfer.md).
- A `SocketHandler` has two methods. `Refuse` can answer with a response before the connection opens: look there at who it
  is. `Handle` then talks over a [`WebSocket.Socket`](../../plus-http/src/WebSocket.md), which is closed when it returns.
- **Pages of other sites cannot open a WebSocket here** unless `Sockets(path, handler, origins)` names them; browsers do not
  prevent it themselves. `SocketsAreForTheWelcome` is the proof.
- The rules for handlers hold: no `modifies`, everything in parallel, shared state in a `Cell`. Each live request has a thread
  of its own until it ends, and one of the `maxRequests` places. They do not use up `handlerThreads`.
- When the server stops, `Wait` returns `false` and sockets are closed with code 1001. A socket whose client does not answer
  that within 5 seconds loses the connection; so does a stream that goes on for longer than 5 seconds, or 30 after a signal.
- Middleware is for ordinary handlers: log, checks and compression do not see live requests (`LoggedStream`, `LoggedSocket`;
  `Middleware.AllBehind` puts one check, such as a login, before all of them).

## Building a program that uses it

`dafny-plus build` needs nothing more. `lem run` and `lem test` compile with a C# project that Dafny
generates, which does not reference ASP.NET Core: put this in a `Directory.Build.props` next to your
`lemmata.toml` (see `examples/http-notes`), or the build fails with "`AspNetCore` does not exist in the
namespace `Microsoft`".

```xml
<Project><ItemGroup><FrameworkReference Include="Microsoft.AspNetCore.App" /></ItemGroup></Project>
```

With path dependencies, `lem test` can create that project in a dependency's `src/`; then the file must be in a
folder above both, as `packages/Directory.Build.props` is here. Running the result without Native AOT needs the
ASP.NET Core runtime, which the .NET SDK includes.

## Concurrency

Requests are received and answered in parallel, so a slow or stalled client does not delay the others
(as long as fewer than `maxRequests` of them are being served at once, see below).

**Pure handlers also run in parallel**, one per processor. That is safe because a handler is a `->` function:
Dafny guarantees that it neither reads nor changes the heap, and all it gets are immutable values. The state is
kept consistent like this:

1. the handler runs on the current state, without a lock;
2. if it returned that same state, its response is sent;
3. otherwise the new state is stored, provided that no other request changed the state meanwhile; if one did,
   the handler runs once more, on the new state, while other changes wait.

The result is always that of handling the requests **one at a time in some order** (`Router.Run`), where a request
that was answered before another one arrived comes first. So what you prove about `Router.Run`
(`RunPreserves`, for instance) holds for the server. `Router.RunWithoutReader` is the proof of step 2: a request
that leaves the state alone can be handled beside the others. That the C# code follows these steps (class
`Machine`, 30 lines) is trusted, not proved.

To benefit from step 2, return the state you were given when nothing changes, as in `(state, response)`. A
rebuilt but equal state counts as a change, which is correct but slower. Changes are stored one at a time, so
handlers that do heavy work **and** change the state do not get faster with more processors.

**Handlers with effects run in parallel**, up to `handlerThreads` at the same time (64 with `Local`); more requests
wait for a free one. Two threads for each processor are the usual number, since more of them only get in each other's way. When requests wait while
the processors have little to do, because handlers wait for a database or another server, there are twice as many every 50 ms, up to `handlerThreads`. What keeps them from getting in each other's way is
Dafny itself: `Handler.Handle` has no `modifies` clause, so a handler that changes one of its own fields, or any
object that existed before the call, is **rejected by the verifier**. `ServeHandler` does not return while handlers run,
and in `ServeWhile` the program that runs meanwhile has the same restriction. So no two threads ever touch the same
changing memory. What handlers can do:

- have effects through externs: files, databases, HTTP requests. Those of `plus-*` can be used from many threads;
  your own externs must be made so;
- share state in a `Plus.Shared.Cell`, which changes in steps, one at a time.

What it does not give: an order of the requests, as pure handlers have. Two handlers that both read a file and then
write it can lose a change, as in any other language; use a `Cell` or a database transaction for that.

A handler that fails an `expect` answers `500` to its request, and the reason goes to standard error with the method and path;
the server goes on. For a failure inside C# code, the line also has the methods it came through. That answer has none of the headers that middleware adds. `ServeWhile` returns when the last
handler has returned, so one that never ends keeps it from returning.

**With your own loop**, `Accept` hands out requests that were already received in full, and `Reply` does not wait
for the client to read. Your code handles them one at a time.

## Behaviour worth knowing

- `Local(port)` is `127.0.0.1`, plain HTTP, 1 MiB per body, 30 s to receive it, 1000 requests at a time. `host` is an address or a
  name, `"*"` for all addresses.
- Bodies above `maxBodyBytes` get `413`; requests above `maxRequests` at the same time get `503`. Neither reaches the
  program. Bodies are held in memory: reading one takes up to `2 * maxBodyBytes`, and what the program does with it comes on top. A form with a file has the
  file once more, a database makes copies of its own, and .NET gives memory back late: count with 5 times the size of all bodies at one time, and measure. For large
  files use [`Plus.Http.Transfer`](Transfer.md), which has a piece at a time.
- A request takes one of the `maxRequests` places while its body is being received. Clients that send slowly on
  purpose can therefore cause `503` for others, each for `bodyTimeoutMilliseconds` at most (then `408`). The number of open
  connections is not limited. Against hostile traffic, put a reverse proxy with limits per client in front.
- A status below 200 or a header that HTTP does not allow becomes `500`, with the reason on standard error.
- `Content-Length: +5` is read as 5: Kestrel does that.
- **A handler's running time is not limited**: one that is slow on large input occupies a processor for that long.
  Requests whose client has left are skipped if their handler has not started. A client that closes its sending side
  early (half-close) counts as gone.
- Kestrel's own limits also apply: 32 KiB and 100 lines of headers, 30 s to send them, at least 240 bytes per second
  of body after 5 s.
- `Request.client` is the IP address of the other side: of the client, or of your proxy (`RateLimit.ClientBehind`).
- `path` and `query` are exactly what the client sent, not decoded and not normalized: `/a/../b` arrives as such.
- `Content-Length` is computed from the body. Statuses outside 200..999, and headers HTTP does not allow (a line break
  in a value), become `500`. `HEAD` requests and 204, 205 and 304 responses go out without a body.
- Any `Host` header is accepted. A server on `127.0.0.1` that must not be reachable from web pages in the user's
  browser (DNS rebinding) has to check it: [`Middleware.OnlyHosts`](Middleware.md).
- `Stop` lets requests in progress finish, for 5 seconds at most. Call it before the program ends: responses handed
  to `Reply` may still be on their way.
- `Serve`, `ServeWith` and `ServeHandler` end well on SIGTERM and Ctrl-C: they stop listening, answer the requests in progress
  that they get done within 30 seconds, wait for the handlers of the others (so that none still runs when the next line does) and return `Stopped`, so the program can close its database and exit with 0. A second signal ends the process at once, as
  does the first one for `ServeWhile` and your own loop. `Running.WaitForSignal()` and `Finish()` do the same for `Start`.
- The certificate is read when the server starts; restart to load a renewed one.
- Handlers run on threads with 64 MiB of stack. Recursion deeper than that ends the whole process, as in any Dafny
  program: keep recursion over client data (a body of `maxBodyBytes`) shallow, or in a loop.
- `datatype Error = AddressInUse | PermissionDenied | InvalidAddress | InvalidCertificate(message) | Stopped |
  AlreadyAnswered | ConnectionLost | BodyTooLarge | BodyTooSlow | Other(message)`.

No trusted contracts beyond the declared types. **Not verified**: that the externs deliver requests faithfully, and
the concurrency described above.

Tested by `tests/ServerTests.dfy` and `tests/LiveTests.dfy` (a real client and server in one process) and end to end by
`examples/http-notes` in `scripts/check.sh` (HTTP, HTTPS, stalled clients, parallel requests).
