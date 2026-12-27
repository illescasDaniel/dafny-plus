// Plus.Mysql: databases on a MySQL server, version 8.0.17 or later. Everything to do with them is in Plus.Db.
module Plus.Mysql {
  import opened Std.Wrappers
  import Db

  // Connects to a server. `address` is one of
  //   mysql://user:password@host:3306/database?sslmode=verify-full
  //   Server=host;Port=3306;User ID=user;Password=password;Database=database;SSL Mode=VerifyFull
  // The second form takes the settings of MySqlConnector, such as "Maximum Pool Size" (100 connections).
  // Without a setting, TLS is used when the server has it, but its certificate is not checked:
  // sslmode=verify-full does that, and is right for any server on another machine.
  // MariaDB is another database by now, and is refused.
  method {:extern "Plus.MysqlExterns", "Open"} Open(address: string) returns (r: Result<Db.Database, Db.Error>)
}
