<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-mysql</h1>

<p align="center"><b>MySQL 8, set up so that it behaves like the other two.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-db, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--db%2C%20plus--sys%2C%20plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/drivers.svg" alt="Your program uses plus-db, which works with plus-sqlite, plus-postgres or plus-mysql. The program is the same for all three." width="880"></p>

One method, `Open`, and the C# behind it, over MySqlConnector. Everything else is in [plus-db](../plus-db/README.md), so changing the database
means changing this line:

```dafny
var db :- Mysql.Open("mysql://user:password@db.example.com/notes?sslmode=verify-full");
var _ :- Db.Migrate(db, [Db.Migration("notes", [CreateStatement(Notes())])]);
var note :- Db.Insert(db, Notes(), Note(0, "Buy milk", None));            // with its new id
```

## Good to know

- **Needs 8.0.17 or later.** MariaDB is refused: it differs in too much.
- **Every connection is set up first:** strict types, standard quotes, UTC and exact comparison of texts. The proofs about quoting rely on
  that, so do not change it.
- **Migrations are not all or none**, because MySQL cannot undo a change of tables. The next `Migrate` goes on where one stopped.
- **Texts with a key or a reference** have 255 characters at most.

All details: [Mysql](src/Mysql.md). Why each database has a package of its own: [the decision](../../docs/decisions/databases.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
