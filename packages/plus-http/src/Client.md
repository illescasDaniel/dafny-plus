# Plus.Http.Client

HTTP and HTTPS requests. Externs in `ClientExterns.cs`, over .NET's `HttpClient`.

```dafny
import opened Plus.Http.Message
import Plus.Http.Client

var response := Client.Get("https://example.com/");      // Result<Response, Client.Error>
var created := Client.Post(url, "application/json", Utf8.Encode("{\"a\":1}"));
var custom := Client.Send(PUT, url, [("Authorization", "Bearer ...")], body, Client.Options(5000, false));
```

- **Any status is a `Success`**: a 404 or 500 is a response. Errors mean no response was received.
- `Options(timeoutMilliseconds, followRedirects)`; the default is 30 s and following redirects, up to 20 of them. The
  timeout covers the whole exchange; 0 means no limit. Two more have a default of their own: `most := 1_000_000` is how many bytes a body may have in memory,
  counted after it is decompressed, else the answer is `TooLarge` (usually 2 GB, so give one for servers that you do not trust); with `decompress := false` a body is as it was sent.
- A body of more than 1 MiB waits until the server says that it wants it (`Expect: 100-continue`), for a second at most, as with `curl`. So a server that
  refuses it can say why, with `413`.
- **A redirect takes no secret elsewhere.** To another scheme, host or port go only headers that say nothing about who asks: `Accept`,
  `Accept-Encoding`, `Accept-Language`, `Content-Type`, `Content-Language`, `Content-Encoding`, `Content-Disposition`, `Range`, `User-Agent`, `Cache-Control`. `Authorization`, `Cookie`, `X-Api-Key` and whatever else you set stay with the server that
  you named. After `307` and `308` the body goes there as well, as with `curl`: when it holds a secret, turn redirects off. There is no way from
  `https` to `http`.
- **Cookies of answers are not kept**, also not from a redirect to where it leads. A request has the `Cookie` header that you give it: a [`Jar()`](Cookies.md) of your own, for one user,
  collects them and makes that header.
- A header that cannot be sent as it is, such as one with a line break in its value, is an error (`Other`), and nothing is sent.
- A `GET` or `HEAD` is sent again when the server closed the kept connection just then. Other methods are not: the program has to know whether twice is
  harmless.
- `http://name:password@host/` sends the name and the password (`Authorization: Basic`).
- `Send` reads the whole response body into memory; see below for the other way. Compressed responses are decompressed, unless `decompress := false`. Unless you send
  an `Accept-Encoding` of your own, the server is told that gzip, deflate and Brotli are welcome. A compressed body that ends too early is a `ConnectionFailed`, where curl and many
  other clients give what there was of it. If you want that, take it with `Read` before the failure comes, or the bytes as they were sent. Bytes after the end are ignored.
- Certificates are checked against the system store; `SSL_CERT_FILE` and the `HTTPS_PROXY` /
  `NO_PROXY` environment variables are honoured (that is .NET's behaviour).
- `datatype Error = InvalidUrl(url) | ConnectionFailed(message) | TlsFailed(message) | Timeout | TooLarge(limit) |
  Other(message)`.
- .NET normalizes the URL before sending (for example a stray `%` becomes `%25`).

## Piece by piece

For bodies that should not be in memory as a whole, or that come bit by bit:

```dafny
var incoming :- Client.Open(GET, url, [], []);        // as soon as the status and the headers are there
var head := incoming.Head();                          // a Response without its body
while true decreases * {
  var piece :- incoming.Read();                       // what there is, without waiting for more
  if piece == [] { break; }
  ...
}

var outgoing :- Client.Begin(PUT, url, [("Content-Type", "text/csv")]);
var _ := outgoing.Write(bytes);                       // as often as you like
var answer :- outgoing.Finish();                      // an Incoming
```

- `Incoming.ReadAll(limit)` reads the rest, up to a limit, and closes. `Close` an `Incoming` that you do not read to its
  end. An `Outgoing` needs a `Finish` or a `Cancel`; `Cancel` breaks the connection, so the server does not take half a body for a
  whole one.
- `timeoutMilliseconds` is here for the answer to begin and then for each `Read` and `Write`, not for all of it. A `Write` that runs out of time ends the
  request.
- A server that does not want the rest may end the connection in the middle: `Write` fails then, and `Finish` still gives the answer that says why, if you
  have given a `Content-Length`.
- The two directions work at the same time only as far as HTTP/1.1 lets them: the answer is there after `Finish`.
- Server-sent events: give what `Read` returns to [`Events.Reader.Feed`](Events.md). WebSockets: [`WebSocket.Connect`](WebSocket.md).

No trusted contracts beyond the declared types.

Tested by `tests/HttpTests.dfy` (invalid URL, connection refused, headers), by the streams of `plus-http-server/tests/LiveTests.dfy` and end to end by
`examples/http-get` against `examples/http-notes` in `scripts/check.sh`. HTTPS was checked by hand
against a public site (success, and an expired certificate giving `TlsFailed`); it is not in the
automated checks because they must not depend on the network.
