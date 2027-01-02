<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-http-server</h1>

<p align="center"><b>A server for HTTP and HTTPS whose handlers run in parallel and cannot race on shared objects.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-http, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--http%2C%20plus--sys%2C%20plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-http-server.svg" alt="Kestrel receives a request; it goes through the layers that you choose, such as a log, allowed hosts, CORS and compression, to your handler." width="880"></p>

Kestrel, the web server of ASP.NET Core, moves the bytes. Your code gets a request as a value and returns a response as a value.

```dafny
class Site extends Server.Handler {
  constructor () {}

  method Handle(request: Request) returns (response: Response) {
    var read := Files.ReadBytes("site/index.html");
    return if read.Success? then BytesResponse(200, "text/html", read.value) else NotFoundResponse();
  }
}

method Main() decreases * {
  var site := new Site();
  var limited := new RateLimit.Limited(RateLimit.PerMinute(100), site);      // each layer is a handler too
  var logged := new Middleware.Logged(limited);
  var ended := Server.ServeHandler(Server.Local(8080), logged);              // until SIGTERM
}
```

For an API with typed inputs, take [plus-rest](../plus-rest/README.md) on top of this.

## Modules

| | |
|---|---|
| [Server](src/Server.md) | HTTP/1.1 and HTTP/2, TLS, pure or effectful handlers, streams, WebSockets, a clean end |
| [Middleware](src/Middleware.md) | a log, checks, allowed hosts, CORS; one gate before everything, streams and WebSockets too |
| [Sessions](src/Sessions.md) | who a browser is, with a cookie; the store never has the secret itself |
| [RateLimit](src/RateLimit.md) | so many requests in so much time for each client |
| [Compression](src/Compression.md) · [Transfer](src/Transfer.md) | gzip and Brotli; files larger than memory, up and down; downloads that go on after a break |

## Why it is like this

- **No data races, checked by Dafny.** `Handle` has no `modifies` clause, so a handler that changes an object it did not make is refused
  by the compiler. What has to be shared goes into a database or a [`Shared`](../plus-sys/src/Shared.md) value.
  [How that works](../../docs/decisions/parallel-handlers.md).
- **The rule of the rate limit is proved:** with 100 a minute, a client gets at most 100 requests in any stretch of time, and one more
  for each 0.6 s of it.
- **Safe by default:** `Local(port)` listens on this machine only, session cookies need HTTPS, bodies have a limit.
- **It needs a file next to your `lemmata.toml`** for `lem test`: `Directory.Build.props`, which the template for services has.
- **Not here:** HTTP/3. Rate limits and sessions in memory are per process.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
