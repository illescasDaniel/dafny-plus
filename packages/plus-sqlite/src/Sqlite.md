# Plus.Sqlite

SQLite databases for [`Plus.Db`](../../plus-db/src/Db.md): in one file, or in memory. No server. Package `plus-sqlite`;
externs over `Microsoft.Data.Sqlite`.

| Method | |
|---|---|
| `Open(path)` | the database in this file, made when it does not exist |
| `OpenMemory()` | an empty one in memory, for tests. It has one connection: a transaction makes everybody else wait |

Set for you: write-ahead log (many read while one writes), foreign keys, strict types in the tables that `Plus.Tables`
makes, and up to 5 seconds of waiting for another writer, then `Timeout`. SQLite lets one transaction at a time write. Those of one
`Database` take turns, about in the order they came, and [plans](../../plus-db/src/Plans.md) that have to wait share a transaction; against other programs with the same file it is luck, as always with SQLite. So `Open` a file once, and
share the `Database`. After a power cut the last transactions may be missing; the
file is not damaged. Next to `notes.db` there are `notes.db-wal` and `notes.db-shm` while it is open. Do not put the file
on a network drive.

A `Number` that is too large for a `REAL` column (about 1.8e308) is `OutOfRange`.

**Building.** `dafny-plus build` adds the NuGet package. If the machine has SQLite's static library
(`apt install libsqlite3-dev`), it goes into the executable, and must be version 3.37 or later (`Open` checks); otherwise `libe_sqlite3.so` is put next to it, and the two
must stay together. `lem test` and `lem run` need the package in a `Directory.Build.props`, like
`packages/Directory.Build.props` here.
