# Plus.Mysql

MySQL databases for [`Plus.Db`](../../plus-db/src/Db.md), version 8.0.17 or later. Package `plus-mysql`; externs over
MySqlConnector. MariaDB is refused: it differs in too many of the things below.

```dafny
var db :- Mysql.Open("mysql://user:password@db.example.com/notes?sslmode=verify-full");
```

`Open(address)` takes a URL as above, or the form of MySqlConnector (`Server=...;User ID=...;Password=...;Database=...`) with
its settings, also as parameters of the URL. Connections are kept and shared, 100 at most (`Maximum Pool Size`); statements with
values are prepared by the server, so that the values are not part of the SQL. In the rare case that the server cannot do that (more
than 1000 different statements in one transaction, for example) MySqlConnector writes them into it, escaped.

**Security.** With `sslmode=verify-full` the server must have a certificate for its name (`ssl-ca=file` for your own authority).
Without it, a connection may be encrypted without knowing who is at the other end. Keep the address, which has the
password, in an environment variable; errors never contain it.

**Settings of a connection.** Every connection gets the SQL mode `ANSI,TRADITIONAL,NO_BACKSLASH_ESCAPES,NO_AUTO_VALUE_ON_ZERO`,
`SERIALIZABLE` transactions, UTC, and the exact comparison of texts, before its first statement. The lemmas of
[`Plus.Sql`](../../plus-db/src/Sql.md) are only true with that mode: do not `SET` any of these yourself. Tables made by
`Plus.Tables` are InnoDB, `utf8mb4` with the collation `utf8mb4_0900_bin`. In tables made elsewhere, `Title.Is("a")` may also find
`"A"`.

## Weaker than the other databases

- **Migrations are not all or none**, because MySQL cannot undo a change of tables. See
  [Migrations](../../plus-db/src/Db.md#migrations).
- Changes of tables (`CREATE`, `ALTER`, `DROP`, `TRUNCATE`, ...) in a transaction would silently keep what was done before
  them. They fail with `WrongStatement` instead, as `COMMIT` does; only temporary tables are allowed. In a procedure that is
  called, nobody can see them, or a `COMMIT`, before it runs: then `Finish` fails with `WrongStatement`, but what was done before is kept. One that leaves a transaction open is undone, and a `WrongStatement`.
- A text with several statements is a `WrongStatement`, also when it has a comment that MySQL runs, `/*! ... */`.
- A key of four or more text columns is refused: 3072 bytes at most, and such a column needs 1024.
- Texts and blobs with `Key`, `Unique` or `References` have 255 characters or bytes at most: a longer one is `NotAccepted`, or
  `BrokenReference` when the column has a reference.
  For a longer one that must be unique, use `IndexStatement(..., unique := true)`, which compares a hash (SHA-256) of it.
- `Insert` is two statements, and a transaction when it is on a `Database`. In a table without
  a key it returns the row as it was written, not as it is in the table. `Save` is up to three: outside a transaction it fails
  with `Duplicate` when others add and delete the same row meanwhile.
- Reading in a transaction locks what was read, so conflicts are more frequent than in PostgreSQL. A transaction waits 5
  seconds for another one, then it is a `Timeout`.
- MySQL makes an index for every reference, and does not let you drop the last one that serves it.
- Names have 64 characters at most, and no space at the end. One statement takes 65535 values at most.

Columns of types that `Plus.Sql` has no value for (dates, times, JSON) are read as text, and text is accepted for them.
Numbers with more than 28 digits are an error when they are read: convert them in the statement, `SELECT CAST(total AS CHAR) ...`.

**Building.** `dafny-plus build` adds the NuGet package. `lem test` and `lem run` need it in a
`Directory.Build.props`, like `packages/Directory.Build.props` here. The tests need a server and an empty database: set
`PLUS_TEST_MYSQL` to its address, `mysql://...`. Without it they are skipped, with a line that says so.
