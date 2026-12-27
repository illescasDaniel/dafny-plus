// Plus.Sqlite: databases in one file, without a server. Everything to do with them is in Plus.Db.
module Plus.Sqlite {
  import opened Std.Wrappers
  import Db

  // Opens the database in this file, which is created when it does not exist (its folder must).
  // Several threads and programs can use one file: many read at the same time, one writes, and the
  // others wait for it, at most 5 seconds. Foreign keys are checked.
  method {:extern "Plus.SqliteExterns", "Open"} Open(path: string) returns (r: Result<Db.Database, Db.Error>)

  // A new, empty database in memory, gone after Close: for tests. It has one connection: during a
  // transaction, everything else waits.
  method {:extern "Plus.SqliteExterns", "OpenMemory"} OpenMemory() returns (r: Result<Db.Database, Db.Error>)
}
