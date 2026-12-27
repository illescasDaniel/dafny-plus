# Plus.Http.Origins

Which site a request comes from. Pure.

A browser sends a request that a page of **any** site asks for, along with the cookies that belong to your server. If a cookie is
how you know your users, a page elsewhere could delete their notes. Browsers say in the headers `Origin` and `Sec-Fetch-Site`
where a request comes from, and a page cannot change them.

- `IsFromElsewhere(request, origins)`: a page of another site made the browser send this. `origins` are the ones you trust, such as
  `"https://app.example.com"`; `"*"` is everybody. Programs that are no browsers send neither header, and are not from elsewhere.
- `IsReading(verb)`: `GET`, `HEAD` or `OPTIONS`, which must not change anything, so they need no check.
- `IsWelcome(request, origins)`: the same by `Origin` alone, for WebSockets.

These are used by `Middleware.OwnPagesOnly`, by `Plus.Rest` for tokens in cookies and by `Server.Sockets`; you only need them for
rules of your own.

A page on another port or subdomain counts as another site. Behind a proxy that changes `Host`, list your own address in `origins`.

Tested by `tests/FormsTests.dfy` and `plus-http-server/tests/SessionTests.dfy`.
