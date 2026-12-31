# Plus.Logins

Who is logged in, kept in the database. The browser gets a cookie with 256 random bits, and the table only their SHA-256 digest. Every function
returns a [`Plan`](../../plus-db/src/Plans.md). Package `plus-web`; `examples/tasks-server` uses it.

```dafny
const Policy := Sessions.Policy()              // of Plus.Http.Sessions: 14 days without use, 90 in all, only over HTTPS

function WhoIs(token: string): Plan<Option<string>> { Logins.UserOf(token, Policy) }

function LogIn(name: string, password: string, before: Option<string>): Plan<string> {
  UserWith(name, password).Then((user: string) => Logins.Begin(user, Policy, before))      // UserWith is yours
}

Post("/session", FormField("name", Strings()).And(FormField("password", Strings())).And(Logins.TokenInput(Policy)).To(LogIn))
  .Responds(204, "", Logins.WithCookie(Policy)),
Delete("/session", Me(Strings()).And(Logins.TokenInput(Policy)).To((user: string, token: Option<string>) => Logins.End(token)))
  .Responds(204, "", Logins.WithoutCookie(Policy))

App(..., migrations := Logins.Migrations + ..., login := Some(WhoIs), cookie := Some(Logins.CookieName(Policy)))
```

| | |
|---|---|
| `Begin(user, policy, before)` | the token of a new login. The one that this browser had before ends |
| `UserOf(token, policy)` | whose it is, or `None` |
| `End(token)`, `EndAll(user)` | logs out; everywhere, for a new password |
| `Sweep(policy)` | forgets logins that nobody used for too long. `Begin` does that too, about one time in 64 |
| `TokenInput(policy)` | the token that the browser sent, as an input |
| `WithCookie(policy)`, `WithoutCookie(policy)` | responses that give the cookie and take it away |

Requests of other sites with this cookie are refused for everything but reading, at endpoints with `Me`. That is why logging out has it too:
`TokenInput` alone is a cookie like any other. See [`Plus.Rest`](../../plus-rest/src/Rest.md). For the
password use [Passwords](../../plus-crypto/src/Passwords.md), and for a second step [Codes](../../plus-crypto/src/Codes.md).
