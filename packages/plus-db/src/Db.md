# Plus.Db

Works with a database. Package `plus-db`, with externs in `DbExterns.cs` over ADO.NET. Open a database with
[`Plus.Sqlite`](../../plus-sqlite/src/Sqlite.md) or [`Plus.Postgres`](../../plus-postgres/src/Postgres.md); the rest of
the program is the same for both.

```dafny
var db :- Sqlite.Open("notes.db");
var _ :- Migrate(db, [Migration("notes", [CreateStatement(Notes())])]);

var note :- Insert(db, Notes(), Note(0, "Buy milk", None));          // with its new id
var found :- All(db, From(Notes()).Where(Title.Contains("milk")));   // seq<Note>
var changed :- Change(db, Notes(), [Due.To(Some(now))], Id.Is(note.id));
```

| Method | |
|---|---|
| `All`, `First`, `Count`, `Exists` | run a query of [`Plus.Tables`](Tables.md) |
| `Insert` (returns the row), `InsertAll` (many, fast) | add rows |
| `Update(row)`, `Save(row)`, `Change(changes, condition)`, `Delete(condition)` | by key; insert or replace; many rows at once |
| `session.Run(statement)`, `session.Rows(statement)` | SQL of your own ([`Plus.Sql`](Sql.md)) |
| `Transact(db, work)`, `db.Begin()` with `Finish(keep)` | transactions |
| `Migrate(db, migrations)` | brings the tables up to date |

All take a `Session`: a `Database` (each statement on its own) or a `Transaction`. A `Database` can be used from many
threads, so an HTTP handler keeps one as a field.

## Transactions

```dafny
class Transfer extends Work<int> {
  ...
  method Do(session: Session) returns (r: Result<int, Error>) { ... }   // Failure: nothing is kept
}
var balance :- Transact(db, transfer);
```

A transaction sees the data as if it ran alone (`SERIALIZABLE` in PostgreSQL, one writer at a time in SQLite). When two
get in each other's way, one fails with `Conflict`, and `Transact` runs it again, up to five times in all. Waiting too long for
another one is a `Timeout`, which is not tried again. After an error nothing more can be done in a transaction, and it cannot be
kept.

- Finish every transaction that you `Begin`. A forgotten one is undone when .NET cleans up its memory, whenever that is, and
  may block others until then.
- Inside a transaction use its session, not `db`: in SQLite, `db` would wait for the transaction that is waiting for it.
- Do not run `BEGIN` or `COMMIT` yourself. `InsertAll` on a `Database` can fail halfway; in a transaction it is all or none.
- `Save` is for keys that the program chooses, not for `Generated()` ones.

## Migrations

A list that only grows. `Migrate` runs those that the database has not seen, in order and in one transaction, and
remembers their names and SQL in the table `plus_migrations`. It waits as long as it takes for other programs that do the
same, and for its own statements.

Never change one that was used: `Migrate` compares the SQL and fails with `WrongMigrations`. `CreateStatement(Notes())` in an
old migration changes when `Notes()` does, so once the table has users, add `AddColumnStatement(column)` in a new migration and
keep the old definition of the table for the old one, or its SQL.

`Pending` is the plan, and proved: what was done plus what is still to do is the whole list, unchanged and in order.

## Errors

`Duplicate`, `BrokenReference`, `NotAccepted`, `WrongStatement`, `OutOfRange`, `WrongData`, `Conflict`, `Timeout`,
`NoConnection`, `Closed`, `WrongMigrations`, `Refused` (for your own use in `Work`), `Other`. Their messages come from the
database: for a log, not for users.

There are no axioms: the externs promise nothing about the data that a proof could use. `Dialect()` is trusted to be the
same at every call.

Results are read into memory as a whole. For large tables, read in parts: `Where(Id.Above(last)).Limit(1000)`.
