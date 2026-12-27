<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-postgres</h1>

<p align="center"><b>PostgreSQL, with connections that are kept and shared.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-db, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--db%2C%20plus--sys%2C%20plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/drivers.svg" alt="Your program uses plus-db, which works with plus-sqlite, plus-postgres or plus-mysql. The program is the same for all three." width="880"></p>

One method, `Open`, and the C# behind it, over Npgsql. Everything else is in [plus-db](../plus-db/README.md), so changing the database
means changing this line:

```dafny
var db :- Postgres.Open("postgres://user:password@db.example.com/notes?sslmode=verify-full");
var _ :- Db.Migrate(db, [Db.Migration("notes", [CreateStatement(Notes())])]);
var note :- Db.Insert(db, Notes(), Note(0, "Buy milk", None));            // with its new id
```

## Good to know

- **Use `sslmode=verify-full`** for a server on another machine: otherwise nobody checks who is at the other end.
- **Errors never contain the address**, which has the password.
- **Values that .NET cannot hold**, such as the time `infinity`, are an error when they are read, never something similar.
- **Two transactions in opposite order** wait for each other for a second, until PostgreSQL notices. Change rows in the same order.

All details: [Postgres](src/Postgres.md). Why each database has a package of its own: [the decision](../../docs/decisions/databases.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
