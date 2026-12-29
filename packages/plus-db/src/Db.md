# Plus.Db

Works with a database. Package `plus-db`, with externs in `DbExterns.cs` over ADO.NET. Open a database with
[`Plus.Sqlite`](../../plus-sqlite/src/Sqlite.md), [`Plus.Postgres`](../../plus-postgres/src/Postgres.md) or
[`Plus.Mysql`](../../plus-mysql/src/Mysql.md); the rest of the program is the same for all three.

```dafny
var db :- Sqlite.Open("notes.db");
var _ :- Migrate(db, [Migration("notes", [CreateStatement(Notes)])]);

var note :- Insert(db, Notes, Note(0, "Buy milk", None));          // with its new id
var found :- All(db, Notes.Where(Title.Contains("milk")));   // seq<Note>
var changed :- Change(db, Notes, [Due.To(Some(now))], Id.Is(note.id));
```

| Method | |
|---|---|
| `All`, `First`, `Count`, `Exists` | run a query of [`Plus.Tables`](Tables.md). `Count` and `Exists` are about all its rows, whatever the limit and the offset |
| `Measured(session, query, measure)` | counts, sums, means of all rows of a query |
| `Read(session, query)` | a `Cursor`: the rows little by little |
| `Insert` (returns the row), `InsertAll` (many, fast) | add rows |
| `Update(row)`, `Save(row)`, `Change(changes, condition)`, `Delete(condition)` | by key; insert or replace; many rows at once |
| `session.Run(statement)`, `session.Rows(statement)` | SQL of your own ([`Plus.Sql`](Sql.md)) |
| `Transact(db, work)`, `db.Begin()` with `Finish(keep)` | transactions |
| `Migrate(db, migrations)` | brings the tables up to date |

All take a `Session`: a `Database` (each statement on its own) or a `Transaction`. A `Database` can be used from many
threads, so an HTTP handler keeps one as a field.

To write what happens as functions, and have it performed in one transaction, use [`Plus.Plans`](Plans.md). The methods here are what it stands on.
`Describe(error)` says in words what went wrong, for a log.

## Large results

`All` has all rows in memory. A `Cursor` has only those of the last `Next`:

```dafny
var notes :- Read(db, From(Notes));
while true decreases * {
  var some :- notes.Next(500);    // 1000 without a number; [] at the end
  if some == [] { break; }
  ...
}
```

It closes itself at the end and after an error; call `Close()` when you stop earlier. A second `Close()` does nothing.

- On a `Database` a cursor has a connection of its own, and sees the data as it was when `Read` was called.
- In a `Transaction`, everything but `Finish` fails with `Other` while a cursor is open. `Finish` closes it.
- Do not keep one open while waiting for people. With `OpenMemory()` everybody else waits for it, and in files and on servers the
  database keeps old versions of rows for it.
- Closing early in a transaction of PostgreSQL reads the rest of the rows and throws them away.
- A forgotten one is closed when .NET cleans up its memory, whenever that is.

`session.Open(statement)` is the same for SQL of your own, with a `Reader` and its `Take(most)`.

## Transactions

```dafny
class Transfer extends Work<int> {
  ...
  method Do(session: Session) returns (r: Result<int, Error>) { ... }   // Failure: nothing is kept
}
var balance :- Transact(db, transfer);
```

A transaction sees the data as if it ran alone (`SERIALIZABLE` in PostgreSQL and MySQL, one writer at a time in SQLite). When two
get in each other's way, one fails with `Conflict`, and `Transact` runs it again after a random pause of at most a
second, longer each time and on a slow database: up to ten times in all, and not after ten seconds. It happens less often when all
transactions change rows in the same order, such as by id: two that go in opposite directions block each other, and PostgreSQL takes a
second to notice that. Waiting too long for another one is a `Timeout`, which is not tried again. After an error nothing more can be done in a transaction, and it cannot be
kept.

- `db.Perform(job)` is the quick way to write from many threads, and what plans use. In SQLite, jobs that have to wait for each other share a transaction,
  each still kept or forgotten on its own: more than twice as many rows a second. A `Job` may run again, and on another thread, so for most programs
  `Transact` or a [plan](Plans.md) is easier to get right.
- Finish every transaction that you `Begin`. A forgotten one is undone when .NET cleans up its memory, whenever that is, and
  may block others until then.
- Inside a transaction use its session, not `db`: in SQLite, `db` would wait for the transaction that is waiting for it.
- Do not run `BEGIN`, `COMMIT` or `SAVEPOINT` on a `Database`, nor `BEGIN` or `COMMIT` in a transaction: that is a `WrongStatement`,
  also behind a comment or another statement: see [Opening](Opening.md). Write one statement in a text: SQLite runs several, and the others refuse them. `InsertAll` on a `Database` can fail halfway; in a transaction it is all or none.
- `Save` is for keys that the program chooses, not for `Generated()` ones, and fails for a table without a key.

## Migrations

A list that only grows. `Migrate` runs those that the database has not seen, in order and in one transaction, and
remembers their names and SQL in the table `plus_migrations`. It waits as long as it takes for other programs that do the
same, and for its own statements.

Never change one that was used: `Migrate` compares the SQL and fails with `WrongMigrations`. `CreateStatement(Notes)` in an
old migration changes when `Notes` does, so once the table has users, add `AddColumnStatement(column)` in a new migration and
keep the old definition of the table for the old one, or its SQL.

**In MySQL** a change of tables cannot be undone, so there it is not all or none: when a statement fails, those before it stay.
They are remembered in the table `plus_migration_steps`, and the next `Migrate` goes on with the one that failed, which may be
corrected, but those before it may not. When the program or the machine stops in the moment between a change of tables and
the note about it, the next `Migrate` runs that statement again, and it fails because the table is already there: then a person has
to undo that one change by hand, and run `Migrate` again.

`Pending` is the plan, and proved: what was done plus what is still to do is the whole list, unchanged and in order.

## Errors

`Duplicate`, `BrokenReference`, `NotAccepted`, `WrongStatement`, `OutOfRange`, `WrongData`, `Conflict`, `Timeout`,
`NoConnection`, `Closed`, `WrongMigrations`, `Refused` (for your own use in `Work`), `Other`. Their messages come from the
database: for a log, not for users.

After a server was started again, or closed connections that nobody used, the old ones are found and replaced: a connection that was not
used for a second is asked first whether it still works. Whoever is in the middle of something gets `NoConnection`.

There are no axioms: the externs promise nothing about the data that a proof could use. `Dialect()` is trusted to be the
same at every call.
