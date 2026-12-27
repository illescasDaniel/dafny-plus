# Plus.Http.Cookies

Reads and makes cookies. Pure and verified.

```dafny
import Plus.Http.Cookies

var theme := Cookies.CookieValue(request, "theme");                                   // Option<string>
var set := Cookies.SetCookie(response, Cookies.Cookie("theme", "dark").For(3600));    // one more Set-Cookie header
var gone := Cookies.ForgetCookie(response, Cookies.Cookie("theme", ""));
```

- **The defaults are the careful ones**: until the browser is closed, for this host only, `Secure`, `HttpOnly`, `SameSite=Lax`.
  Change what you need: `Cookie("theme", "dark", httpOnly := false)`. Browsers take `Secure` cookies from `http://localhost` too,
  except Safari.
- Names and values are percent-encoded, so they can be any text. `CookieValue` decodes; a value that another program set
  and that is not encoded is returned as it is.
- `ForgetCookie` needs the same path and domain as the cookie had.
- For who a user is, take [`Plus.Http.Sessions`](../../plus-http-server/src/Sessions.md) instead of a cookie with a name in it.
- For clients: `Remembered(response, jar)` adds the cookies of a response to a `map<string, string>` and `CookieHeader(cookies)` is
  the header to send them back. That is enough for one server; it looks at neither path nor domain, and at no time other than
  `Max-Age=0`.

Proved: `ReadsBack`, that a cookie is read as the name and the value it was set with; `TextIsPlain`, that nothing in either
can end the cookie or its header.

Tested by `tests/FormsTests.dfy`.
