# Plus.Http.RateLimit

So many requests in so much time for every client, and no more. Package `plus-http-server`.

```dafny
var limited := new RateLimit.Limited(RateLimit.PerMinute(100), app);     // 429 with Retry-After for the rest
var failure := Server.ServeHandler(config, limited);
```

- `PerSecond(n)`, `PerMinute(n)`, `PerHour(n)`, or `Limit(count, milliseconds)`: `count` at once, and then one more for every `count`-th
  part of the time. There is no moment at which everybody gets a new full amount.
- **Who counts as one client** is a function: `ClientOf` (the address; for IPv6 its first 64 bits, since one home has all of those), or
  your own. Behind a proxy all requests have its address: use `request => ClientBehind(1, request)`, where 1 is the number of your own
  proxies that add to `X-Forwarded-For`. With a wrong number, clients can choose who they are.
- **One endpoint of [`Plus.Web`](../../plus-web/src/Web.md)** has its own: `.Limited(PerMinute(5))`.
- For something else than whole handlers, such as five attempts to log in: `new Limiter(limit)` and `limiter.Ask(name)`, which is `Allowed` or
  `Refused(nanoseconds)`.
- 100,000 clients are remembered at most (`Limiter(limit, most)`). When that many are active within the time of the limit, new ones
  share one place and can get 429 because of each other.
- It is per process, and requests that are refused still cost a connection. It does not replace a proxy against an attack.

Proved about the rule (`Take`): `NotTooMany`, that in any stretch of time a client gets at most `count` requests and one more for every
`time / count` that passes; `MemoryHasALimit`.

Tested by `tests/SessionTests.dfy`.
