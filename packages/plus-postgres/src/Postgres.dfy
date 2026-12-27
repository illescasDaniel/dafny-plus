// Plus.Postgres: databases on a PostgreSQL server. Everything to do with them is in Plus.Db.
module Plus.Postgres {
  import opened Std.Wrappers
  import Db

  // Connects to a server. `address` is one of
  //   postgres://user:password@host:5432/database?sslmode=require
  //   Host=host;Port=5432;Username=user;Password=password;Database=database;SSL Mode=Require
  // The second form takes all settings of Npgsql, such as "Maximum Pool Size" (100 connections).
  // Without a setting, TLS is used when the server has it, but its certificate is not checked:
  // sslmode=verify-full does that, and is right for any server on another machine.
  method {:extern "Plus.PostgresExterns", "Open"} Open(address: string) returns (r: Result<Db.Database, Db.Error>)
}
