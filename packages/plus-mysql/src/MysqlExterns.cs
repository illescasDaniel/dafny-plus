// Externs of Plus.Mysql (Mysql.dfy), over MySqlConnector.
// nuget: MySqlConnector 2.6.2
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Opened = Std.Wrappers._IResult<Plus.Db.Database, Plus.Db._IError>;

  public static class MysqlExterns {
    public static Opened Open(DString address) {
      MysqlDriver driver = null;
      try {
        driver = new MysqlDriver(Settings(Interop.ToNet(address)));
        var link = driver.Take(false);   // can it be reached?
        var version = ((MySqlConnector.MySqlConnection)link.connection).ServerVersion;
        driver.Return(link);
        if (!Supported(version)) {
          driver.Close();
          return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(Plus.Db.Error.create_NoConnection(
            Interop.ToDafny("this is version " + version + ": MySQL 8.0.17 or later is needed")));
        }
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Success(new Plus.Db.Database { driver = driver });
      } catch (System.Exception e) {
        driver?.Close();
        // Not the message of errors in the address: it may have the password.
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(
          driver != null ? driver.Fail(e)
                         : Plus.Db.Error.create_NoConnection(Interop.ToDafny("the address of the database is not valid")));
      }
    }

    // "8.0.46-0ubuntu0.24.04.6", "8.4.3"; "11.4.2-MariaDB".
    private static bool Supported(string text) {
      int end = 0;
      while (end < text.Length && (char.IsAsciiDigit(text[end]) || text[end] == '.')) { end++; }
      return !text.Contains("MariaDB", System.StringComparison.OrdinalIgnoreCase)
        && System.Version.TryParse(text.Substring(0, end), out var version) && version >= new System.Version(8, 0, 17);
    }

    private static MySqlConnector.MySqlConnectionStringBuilder Settings(string address) {
      MySqlConnector.MySqlConnectionStringBuilder settings;
      if (address.StartsWith("mysql://")) {
        var url = new System.Uri(address);
        settings = new MySqlConnector.MySqlConnectionStringBuilder();
        if (url.Host != "") { settings.Server = url.Host.Trim('[', ']'); }
        if (url.Port > 0) { settings.Port = (uint)url.Port; }
        var user = url.UserInfo.Split(':', 2);
        if (user[0] != "") { settings.UserID = System.Uri.UnescapeDataString(user[0]); }
        if (user.Length > 1) { settings.Password = System.Uri.UnescapeDataString(user[1]); }
        settings.Database = System.Uri.UnescapeDataString(url.AbsolutePath.TrimStart('/'));
        foreach (var part in url.Query.TrimStart('?').Split('&', System.StringSplitOptions.RemoveEmptyEntries)) {
          var pair = part.Split('=', 2);
          var name = System.Uri.UnescapeDataString(pair[0]);
          var value = pair.Length > 1 ? System.Uri.UnescapeDataString(pair[1]) : "";
          switch (name) {
            // The words of the mysql program, and those of PostgreSQL.
            case "sslmode": case "ssl-mode": settings.SslMode = SslMode(value.Replace("-", "").Replace("_", "").ToLowerInvariant()); break;
            case "sslrootcert": case "ssl-ca": settings.SslCa = value; break;
            case "connect_timeout": settings.ConnectionTimeout = uint.Parse(value); break;
            default: settings[name] = value; break;
          }
        }
      } else {
        settings = new MySqlConnector.MySqlConnectionStringBuilder(address);
      }
      // Migrations and their lock are for one database, and tables are in it.
      if (settings.Server == "" || settings.Database == "") { throw new System.ArgumentException("no server or database"); }
      return settings;
    }

    private static MySqlConnector.MySqlSslMode SslMode(string word) {
      switch (word) {
        case "disable": case "disabled": case "none": return MySqlConnector.MySqlSslMode.None;
        case "prefer": case "preferred": return MySqlConnector.MySqlSslMode.Preferred;
        case "require": case "required": return MySqlConnector.MySqlSslMode.Required;
        case "verifyca": return MySqlConnector.MySqlSslMode.VerifyCA;
        case "verifyfull": case "verifyidentity": return MySqlConnector.MySqlSslMode.VerifyFull;
        default: throw new System.ArgumentException("sslmode");
      }
    }
  }

  internal sealed class MysqlDriver : DbDriver {
    private const int MostAtServer = 100;          // prepared statements of a connection: then it is closed after use,
    private const int MostInOneTransaction = 1000; // which is the only way that MySqlConnector has to forget them
    private const long IdleMilliseconds = 300_000;
    private const long TrustedMilliseconds = 1_000;

    // What this library relies on:
    // ANSI: names in double quotes, || for texts, GROUP BY as in the standard. TRADITIONAL: wrong values are errors.
    // NO_BACKSLASH_ESCAPES: a \ in a text is a \. NO_AUTO_VALUE_ON_ZERO: 0 is a key like any other.
    // Texts are equal when they have the same characters. Times are UTC, as in the other databases.
    // Nobody waits longer than 5 seconds for a row that another transaction has; but a program may take its time
    // to read what it asked for.
    private const string Setup = "SET SESSION sql_mode = 'ANSI,TRADITIONAL,NO_BACKSLASH_ESCAPES,NO_AUTO_VALUE_ON_ZERO', "
      + "collation_connection = 'utf8mb4_0900_bin', time_zone = '+00:00', innodb_lock_wait_timeout = 5, net_write_timeout = 3600, "
      + "transaction_isolation = 'SERIALIZABLE'";

    private readonly string settings;
    private readonly int wait;
    private readonly System.Threading.SemaphoreSlim free;
    // The one that was used last is at the end, and is the next to be used.
    private readonly System.Collections.Generic.List<DbLink> idle = new System.Collections.Generic.List<DbLink>();
    private bool closed;

    // The connections are kept here and not by MySqlConnector: when it resets one, it forgets neither the SQL mode
    // nor its prepared statements, but the server does.
    internal MysqlDriver(MySqlConnector.MySqlConnectionStringBuilder settings) {
      free = new System.Threading.SemaphoreSlim((int)System.Math.Max(1, settings.MaximumPoolSize));
      wait = (int)System.Math.Min(settings.ConnectionTimeout == 0 ? int.MaxValue : settings.ConnectionTimeout * 1000L, int.MaxValue);
      settings.Pooling = false;
      settings.NoBackslashEscapes = true;    // as Setup says to the server
      settings.AllowUserVariables = true;
      settings.UseAffectedRows = false;      // rows that were found, also when nothing changed in them
      settings.TreatTinyAsBoolean = false;   // it may have other numbers
      settings.GuidFormat = MySqlConnector.MySqlGuidFormat.None;
      this.settings = settings.ConnectionString;
    }

    internal override Plus.Sql._IDialect Dialect => Plus.Sql.Dialect.create_MySql();

    // MySqlConnector does not show whether the server is in a transaction. But a savepoint is gone with the transaction that it was made in:
    // when the one of the beginning is not there at the end, the transaction is another one, or none.
    internal override string BeginText => "START TRANSACTION; SAVEPOINT plus_db_begin";
    internal override void End(DbLink link, bool keep, Plus.Db._IError reason, bool patient) {
      try {   // the second one does not run when the first one fails
        link.Do(keep ? "RELEASE SAVEPOINT plus_db_begin; COMMIT" : "ROLLBACK TO SAVEPOINT plus_db_begin; ROLLBACK", patient);
      } catch (MySqlConnector.MySqlException e) when (e.Number == NoSavepoint) {
        // After a deadlock the server has undone everything itself.
        if (reason == null || !(reason.is_Conflict || reason.is_Timeout)) { throw new WrongStatement(EndedMessage); }
        link.Do("ROLLBACK", patient);
      }
    }
    private const int NoSavepoint = 1305;

    // CALL, for one: a procedure can begin a transaction, or turn autocommit off, and end.
    private static readonly System.Text.RegularExpressions.Regex Harmless = new System.Text.RegularExpressions.Regex(
      @"^\s*(SELECT|INSERT|UPDATE|DELETE|REPLACE|WITH|VALUES|TABLE|SHOW)\b",
      System.Text.RegularExpressions.RegexOptions.IgnoreCase | System.Text.RegularExpressions.RegexOptions.CultureInvariant);
    internal override bool IsDoubtful(string text) { return !Harmless.IsMatch(text); }

    // A savepoint outside of a transaction is not kept, and then it cannot be released.
    internal override void Settle(DbLink link) {
      if (!link.doubtful) { return; }
      link.doubtful = false;
      if (link.onlyOnce) { return; }
      try {
        link.Do("SAVEPOINT plus_db_end; RELEASE SAVEPOINT plus_db_end", false);
      } catch (MySqlConnector.MySqlException e) when (e.Number == NoSavepoint) {
        return;
      } catch (System.Exception) {   // what it did is done, but nobody knows about this connection
        link.onlyOnce = true;
        return;
      }
      link.onlyOnce = true;   // closing it is a rollback
      throw new WrongStatement("this statement has left a transaction open: what it did in there is undone");
    }

    internal override bool StepsOnly => true;
    internal override bool TimeIncludesReading => true;

    internal override DbLink Take(bool patient) {
      if (!free.Wait(patient ? -1 : wait)) { throw new System.TimeoutException("all connections to the database are in use"); }
      try {
        var link = TakeIdle() ?? Connect();
        if (patient) {
          link.onlyOnce = true;
          Set(link, "SET SESSION innodb_lock_wait_timeout = 1073741824");
        }
        return link;
      } catch (System.Exception) {
        free.Release();
        throw;
      }
    }

    private DbLink TakeIdle() {
      while (true) {
        DbLink link;
        lock (idle) {
          if (closed) { throw new System.ObjectDisposedException("database"); }
          if (idle.Count == 0) { return null; }
          link = idle[idle.Count - 1];
          idle.RemoveAt(idle.Count - 1);
        }
        // The server closes connections that were idle for long, or was started again.
        if (System.Environment.TickCount64 - link.idleSince < TrustedMilliseconds
            || ((MySqlConnector.MySqlConnection)link.connection).Ping()) { return link; }
        link.Dispose();
      }
    }

    private DbLink Connect() {
      var connection = new MySqlConnector.MySqlConnection(settings);
      try {
        connection.Open();
        var link = new DbLink(connection, true);
        Set(link, Setup);
        return link;
      } catch (System.Exception) {
        connection.Dispose();
        throw;
      }
    }

    private static void Set(DbLink link, string text) {
      using var command = link.connection.CreateCommand();
      command.CommandText = text;
      command.ExecuteNonQuery();
    }

    internal override void Return(DbLink link) {
      try { Settle(link); } catch (WrongStatement) { }   // it is closed now; who could be told was told
      try {
        var old = new System.Collections.Generic.List<DbLink>();
        link.idleSince = System.Environment.TickCount64;
        lock (idle) {
          if (closed || link.onlyOnce || link.atServer.Count >= MostAtServer
              || link.connection.State != System.Data.ConnectionState.Open) { old.Add(link); } else { idle.Add(link); }
          while (idle.Count > 0 && link.idleSince - idle[0].idleSince > IdleMilliseconds) {
            old.Add(idle[0]);
            idle.RemoveAt(0);
          }
        }
        foreach (var one in old) { one.Dispose(); }
      } finally {
        free.Release();
      }
    }

    // Closing it is a rollback for certain.
    internal override bool Usable(DbLink link) { return false; }

    internal override void Close() {
      DbLink[] all;
      lock (idle) {
        closed = true;
        all = idle.ToArray();
        idle.Clear();
      }
      foreach (var link in all) { link.Dispose(); }
    }

    internal override void Bind(System.Data.Common.DbCommand command, int number, Plus.Sql._IValue value) {
      // Without a name: they are ? and ? and so on.
      var parameter = new MySqlConnector.MySqlParameter();
      if (value.is_Null) { parameter.Value = System.DBNull.Value; }
      else if (value.is_Bool) { parameter.Value = value.dtor_b; }
      else if (value.is_Int) { parameter.Value = (long)value.dtor_n; }
      else if (value.is_Blob) { parameter.Value = Interop.Read(value.dtor_bytes); }
      else if (value.is_Text) { parameter.Value = Interop.ToNet(value.dtor_s); }
      else if (Exactly(value.dtor_mantissa, value.dtor_exponent) is decimal d) { parameter.Value = d; }
      else { parameter.Value = NumberText(value.dtor_mantissa, value.dtor_exponent); }
      command.Parameters.Add(parameter);
    }

    // The server gets the values apart from the SQL. There are statements that it cannot prepare, and it can be
    // full: then the values are in the text, as MySqlConnector writes them, which the SQL mode above makes safe too.
    internal override void Ready(DbLink link, System.Data.Common.DbCommand command) {
      if (command.Parameters.Count == 0) { return; }
      if (!link.atServer.Contains(command.CommandText)) {
        if (link.atServer.Count >= MostInOneTransaction) { return; }
        link.atServer.Add(command.CommandText);
      }
      try {
        command.Prepare();   // does nothing when this connection has it already
      } catch (MySqlConnector.MySqlException e) when (e.Number == 1295 || e.Number == 1461 || e.Number == 1390) { }
    }

    // A change of a table counts the rows that MySQL copied for it.
    internal override int Execute(DbLink link, System.Data.Common.DbCommand command) {
      int changed = command.ExecuteNonQuery();
      return link.effect.is_Commits || link.effect.is_Ends ? 0 : changed;
    }

    internal override Error Explain(System.Exception e) {
      if (e is not MySqlConnector.MySqlException error) { return null; }
      var message = Interop.ToDafny(error.Message);
      switch (error.Number) {
        case 1062: case 1169: case 1586: return Plus.Db.Error.create_Duplicate(message);
        case 1216: case 1217: case 1451: case 1452: case 1834: case 3730: return Plus.Db.Error.create_BrokenReference(message);
        case 1213: case 3572: return Plus.Db.Error.create_Conflict(message);
        case -1: case 1205: case 1317: case 1969: case 3024: return Plus.Db.Error.create_Timeout(message);
        case 1264: case 1690: return Plus.Db.Error.create_OutOfRange(message);
        // Without a class of its own: a CHECK, a value of the wrong type, no value for a column.
        case 1364: case 1366: case 1265: case 3819: case 3140: return Plus.Db.Error.create_NotAccepted(message);
        case 1040: case 1042: case 1043: case 1044: case 1045: case 1049: case 1053: case 1129: case 1130: case 1203:
        case 1226: case 3118: case 4031: return Plus.Db.Error.create_NoConnection(message);
      }
      switch ((error.SqlState ?? "").PadRight(2).Substring(0, 2)) {
        case "22": case "23": return Plus.Db.Error.create_NotAccepted(message);
        case "42": return Plus.Db.Error.create_WrongStatement(message);
        case "08": case "28": return Plus.Db.Error.create_NoConnection(message);
        case "40": return Plus.Db.Error.create_Conflict(message);
        // Not from the server: MySqlConnector says why in the exception below this one, and DbDriver.Fail looks there.
        case "  ": return e.InnerException != null ? null
          : error.Message.StartsWith("Parameter ") ? Plus.Db.Error.create_WrongStatement(message) : Plus.Db.Error.create_NoConnection(message);
        default: return Plus.Db.Error.create_Other(message);
      }
    }
  }
}
