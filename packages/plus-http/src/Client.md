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
- `Options(timeoutMilliseconds, followRedirects)`; the default is 30 s and following redirects. The
  timeout covers the whole exchange; 0 means no limit.
- The whole response body is read into memory. Compressed responses are decompressed.
- Certificates are checked against the system store; `SSL_CERT_FILE` and the `HTTPS_PROXY` /
  `NO_PROXY` environment variables are honoured (that is .NET's behaviour).
- `datatype Error = InvalidUrl(url) | ConnectionFailed(message) | TlsFailed(message) | Timeout | Other(message)`.
- .NET normalizes the URL before sending (for example a stray `%` becomes `%25`).

No trusted contracts beyond the declared types.

Tested by `tests/HttpTests.dfy` (invalid URL, connection refused) and end to end by
`examples/http-get` against `examples/http-notes` in `scripts/check.sh`. HTTPS was checked by hand
against a public site (success, and an expired certificate giving `TlsFailed`); it is not in the
automated checks because they must not depend on the network.
