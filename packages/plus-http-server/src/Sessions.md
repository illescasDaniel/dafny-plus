# Plus.Http.Sessions

Remembers who a browser is, from one request to the next. Package `plus-http-server`.

```dafny
var store := new Sessions.Memory();
var sessions := new Sessions.Sessions(store);

var r := sessions.Begin(request, response, "user 7");     // after a login: the response with a cookie
var who := sessions.Current(request);                     // Success(Some("user 7")), Success(None)
var r := sessions.End(request, response);                 // a logout
```

- The browser gets a cookie with 256 random bits. The data (`"user 7"`, or some JSON) stays on the server; `Change(request, data)` replaces it.
- The store gets only the SHA-256 digest of those bits. Whoever reads the store cannot use it to be somebody.
- `Begin` ends the session that the request came with, so nobody goes on with a cookie from before the login.
- `Policy(idleSeconds, mostSeconds, remember, secure, sameSite)`: 14 days without use, 90 in any case, also after the browser was closed, HTTPS
  only, `SameSite=Lax`. The cookie is called `__Host-session`, which browsers only take over HTTPS from this very host. Without HTTPS, while
  you try things out: `Policy(secure := false)`, and the name is `session`.
- **Cookies come with requests of other sites too.** `SameSite=Lax` prevents most of it; add `Middleware.OwnPagesOnly`, or let `Plus.Rest` do it: with
  `Api.tokenCookie := Some("__Host-session")`, `Identify(token)` asks `sessions.Of(token)`.

**Stores.** `Memory(most)` keeps sessions until the program ends, 100,000 at most; when more come, those go that were not used for a long time
(whoever was among the last 50,000 stays). For a store that
lasts, or that several servers share, implement `Store`: `Find`, `Save`, `Renew` (an `UPDATE`, which must not bring a session back that has ended) and `Forget`, on a table with the columns of `Stored(data, began, seen)`.
`StoreFailed(message)` is for your log. A store of your own should delete what is older than `mostSeconds` now and then.

Not proved: that the bits are random and the digest is one (`Plus.Random`, `Plus.Hash` are externs).

Tested by `tests/SessionTests.dfy`, and with a login form by `plus-rest/tests/FormApiTests.dfy`.
