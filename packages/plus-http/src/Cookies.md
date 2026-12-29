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
  except Safari. With `sameSite := Always` a cookie is always `Secure`: browsers do not take it otherwise.
- Names and values are percent-encoded, so they can be any text. `CookieValue` decodes; a value that another program set
  and that is not encoded is returned as it is.
- `ForgetCookie` needs the same path and domain as the cookie had.
- For who a user is, take [`Plus.Http.Sessions`](../../plus-http-server/src/Sessions.md) instead of a cookie with a name in it.
- A name counts only as it is or exactly as this module encodes it: `__Host%2Dsession`, which a neighbour such as
  `other.example.com` could set, is not `__Host-session`.
- For clients: `Jar().After(response)` has the cookies of a response, `jar.Header()` is the header that sends them back, unchanged,
  and `jar.Value(name)` reads one. That is enough for one server; it looks at neither path nor domain, and at time only as far
  as servers use it to forget a cookie: a `Max-Age` of 0 or less, or `Expires` in 1970. `CookieHeader(cookies)` is for cookies that the program chooses itself.

Proved: `ReadsBack`, that a cookie is read as the name and the value it was set with; `TextIsPlain`, that nothing in either
can end the cookie or its header.

Tested by `tests/FormsTests.dfy`.
