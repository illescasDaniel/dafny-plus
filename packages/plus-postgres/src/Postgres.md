# Plus.Postgres

PostgreSQL databases for [`Plus.Db`](../../plus-db/src/Db.md). Package `plus-postgres`; externs over Npgsql.

```dafny
var db :- Postgres.Open("postgres://user:password@db.example.com/notes?sslmode=verify-full");
```

`Open(address)` takes a URL as above, or the form of Npgsql (`Host=...;Username=...;Password=...;Database=...`) with all its
settings, also as parameters of the URL. Connections are kept and shared, 100 at most (`Maximum Pool Size`); statements
that are used often are prepared.

**Security.** With `sslmode=verify-full` the server must have a certificate for its name. Without it, a connection may
be encrypted without knowing who is at the other end. Keep the address, which has the password, in an environment
variable; errors never contain it.

Columns of types that `Plus.Sql` has no value for (UUID, dates, times, JSON) are read as text, and text is accepted for them.
Values that .NET cannot hold (the time `infinity`, `NaN`, numbers with more than 28 digits, intervals with months) and types that are
not known here (arrays, network addresses) are an error when they are read, never something similar: convert them in the
statement, `SELECT CAST(tags AS TEXT) ...`.

**Building.** `scripts/dafny-native.sh` adds the NuGet package. `lem test` and `lem run` need it in a
`Directory.Build.props`, like `packages/Directory.Build.props` here. The tests need a server: set `PLUS_TEST_POSTGRES` to
its address. Without it they are skipped, with a line that says so.
