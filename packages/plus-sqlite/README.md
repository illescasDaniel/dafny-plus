<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-sqlite</h1>

<p align="center"><b>A database in one file, or in memory, without a server.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-db, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--db%2C%20plus--sys%2C%20plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/drivers.svg" alt="Your program uses plus-db, which works with plus-sqlite, plus-postgres or plus-mysql. The program is the same for all three." width="880"></p>

One method, `Open`, and the C# behind it, over `Microsoft.Data.Sqlite`. Everything else is in [plus-db](../plus-db/README.md), so changing the database
means changing this line:

```dafny
var db :- Sqlite.Open("notes.db");
var _ :- Db.Migrate(db, [Db.Migration("notes", [CreateStatement(Notes())])]);
var note :- Db.Insert(db, Notes(), Note(0, "Buy milk", None));            // with its new id
```

## Good to know

- **Set for you:** many can read while one writes, foreign keys count, and columns take only values of their type.
- **For tests:** `Sqlite.OpenMemory()` is an empty database that is gone afterwards.
- **In the executable:** with `libsqlite3-dev` installed when you build, SQLite is part of the one file. Otherwise a library is put next to it.
- **After a power cut** the last transactions may be missing. The file is not damaged.
- **Not on a network drive.**

All details: [Sqlite](src/Sqlite.md). Why each database has a package of its own: [the decision](../../docs/decisions/databases.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
