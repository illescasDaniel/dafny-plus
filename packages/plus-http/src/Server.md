# Plus.Http.Server

An HTTP/1.1 server. Externs in `ServerExterns.cs`, over .NET's `HttpListener`.

```dafny
import Plus.Http.Server

method Main() decreases * {
  // The only effect in the program. Returns only when listening fails or the listener breaks.
  var failure := Server.Serve(Server.Local(8080), Api(), initialState);
}
```

Two levels:

| Level | Use |
|---|---|
| `Serve(config, routes, initial)` | a routed, pure API (`Plus.Http.Router`) |
| `ServeWith(config, step, initial)` | any pure `(State, Request) -> (State, Response)` |
| `Listen(config)`, `Listener.Accept()`, `Exchange.Request()`, `Exchange.Reply(response)`, `Listener.Stop()` | your own loop, when handling a request needs effects |

```dafny
var listener :- Server.Listen(Server.Config("*", 8080, 1024 * 1024));
while true decreases * {
  var exchange :- listener.Accept();
  var request := exchange.Request();
  ...                                    // read files, call other services, ...
  var _ := exchange.Reply(response);
}
```

Behaviour worth knowing:

- **One request at a time**, in arrival order: that is what makes the pure state machine sound.
  A slow handler, or a client that sends its body slowly, delays everyone else.
- `Config(host, port, maxBodyBytes)`: `host` is an address or name, `"*"` for all; `Local(port)` is
  `127.0.0.1` with a 1 MiB body limit. Larger bodies get `413` and never reach the program.
- `Content-Length` is always computed from the body; a status outside 100..999 is sent as 500;
  `HEAD` requests and 204/304 responses go out without a body.
- A client that disconnects is skipped (`Accept`) or reported as `ConnectionLost` (`Reply`); `Serve`
  ignores the latter and keeps going.
- **Plain HTTP only.** `HttpListener` has no TLS on Linux; for HTTPS put a reverse proxy in front, or
  see the open question about Kestrel in PLAN.md.
- .NET adds `Server: Microsoft-NetCore/2.0` and `Date` headers.
- `datatype Error = AddressInUse | PermissionDenied | InvalidAddress | Stopped | AlreadyAnswered | ConnectionLost | Other(message)`.

No trusted contracts beyond the declared types. What is **not** verified is that the extern delivers
requests faithfully and in order; `Router.Run` is the model of `Serve`, connected to it by the
six-line loop in `ServeWith`, not by a proof.

Tested by `tests/HttpTests.dfy` (listen, stop, address in use) and end to end by `examples/http-notes`
in `scripts/check.sh`.
