// Externs of Plus.Postgres (Postgres.dfy), over Npgsql.
// nuget: Npgsql 8.0.6
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Opened = Std.Wrappers._IResult<Plus.Db.Database, Plus.Db._IError>;

  public static class PostgresExterns {
    static PostgresExterns() {
      // The time "infinity" is then an error when it is read, and not the first or last day that .NET knows.
      System.AppContext.SetSwitch("Npgsql.DisableDateTimeInfinityConversions", true);
      // Npgsql then leaves the text as it is, and the server refuses one with several statements.
      System.AppContext.SetSwitch("Npgsql.EnableSqlRewriting", false);
    }

    public static Opened Open(DString address) {
      PostgresDriver driver = null;
      try {
        driver = new PostgresDriver(Settings(Interop.ToNet(address)));
        driver.Return(driver.Take(false));   // can it be reached?
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Success(new Plus.Db.Database { driver = driver });
      } catch (System.Exception e) {
        driver?.Close();
        // Not the message of errors in the address: it may have the password.
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(
          driver != null ? driver.Fail(e)
                         : Plus.Db.Error.create_NoConnection(Interop.ToDafny("the address of the database is not valid")));
      }
    }

    private static Npgsql.NpgsqlConnectionStringBuilder Settings(string address) {
      Npgsql.NpgsqlConnectionStringBuilder settings;
      if (address.StartsWith("postgres://") || address.StartsWith("postgresql://")) {
        var url = new System.Uri(address);
        settings = new Npgsql.NpgsqlConnectionStringBuilder();
        if (url.Host != "") { settings.Host = url.Host.Trim('[', ']'); }
        if (url.Port > 0) { settings.Port = url.Port; }
        var user = url.UserInfo.Split(':', 2);
        if (user[0] != "") { settings.Username = System.Uri.UnescapeDataString(user[0]); }
        if (user.Length > 1) { settings.Password = System.Uri.UnescapeDataString(user[1]); }
        var database = System.Uri.UnescapeDataString(url.AbsolutePath.TrimStart('/'));
        if (database != "") { settings.Database = database; }
        foreach (var part in url.Query.TrimStart('?').Split('&', System.StringSplitOptions.RemoveEmptyEntries)) {
          var pair = part.Split('=', 2);
          var name = System.Uri.UnescapeDataString(pair[0]);
          var value = pair.Length > 1 ? System.Uri.UnescapeDataString(pair[1]) : "";
          switch (name) {
            case "sslmode": settings.SslMode = System.Enum.Parse<Npgsql.SslMode>(value.Replace("-", ""), true); break;
            case "sslrootcert": settings.RootCertificate = value; break;
            case "application_name": settings.ApplicationName = value; break;
            case "connect_timeout": settings.Timeout = int.Parse(value); break;
            default: settings[name] = value; break;
          }
        }
      } else {
        settings = new Npgsql.NpgsqlConnectionStringBuilder(address);
      }
      // Statements that are used often are prepared, unless the address says otherwise.
      if (settings.MaxAutoPrepare == 0 && !settings.ContainsKey("Max Auto Prepare")) { settings.MaxAutoPrepare = 100; }
      return settings;
    }
  }

  internal sealed class PostgresDriver : DbDriver {
    private readonly Npgsql.NpgsqlDataSource source;
    private readonly int most;   // so many connections at once

    internal PostgresDriver(Npgsql.NpgsqlConnectionStringBuilder settings) {
      var builder = new Npgsql.NpgsqlSlimDataSourceBuilder(settings.ToString());
      builder.EnableTransportSecurity();
      source = builder.Build();
      most = settings.MaxPoolSize;
    }

    internal override Plus.Sql._IDialect Dialect => Plus.Sql.Dialect.create_Postgres();
    // Each transaction sees the data as if it ran alone; otherwise one fails, with Conflict.
    internal override string BeginText => null;   // see Begin

    // Npgsql keeps connections, and does not know when the server was started again or something between the two has closed them. One that was
    // not used for a second is asked whether it still works. One that does not is out of the pool with that, so there is an end to it.
    private const long TrustedMilliseconds = 1_000;
    // When each was used, by its process in the server, as Npgsql shows no more of what it keeps.
    private readonly System.Collections.Concurrent.ConcurrentDictionary<int, long> used = new System.Collections.Concurrent.ConcurrentDictionary<int, long>();
    internal override DbLink Take(bool patient) {
      for (int tries = 0; ; tries++) {
        var connection = source.OpenConnection();
        int process = connection.ProcessID;
        if (used.TryGetValue(process, out long last) && System.Environment.TickCount64 - last < TrustedMilliseconds) {
          return new DbLink(connection, false);
        }
        try {
          using var command = new Npgsql.NpgsqlCommand("SELECT 1", connection);
          command.ExecuteNonQuery();
          return new DbLink(connection, false);
        } catch (System.Exception e) {
          used.TryRemove(process, out _);
          connection.Dispose();
          if (tries > most || !Fail(e).is_NoConnection) { throw; }
        }
      }
    }

    // With a transaction of Npgsql, which sends BEGIN together with the first statement, and knows whether the server is still in it.
    // So a server that went away less than a second ago shows only there, as NoConnection.
    internal override DbLink Begin(bool patient) {
      var link = Take(patient);
      try {
        link.transaction = ((Npgsql.NpgsqlConnection)link.connection).BeginTransaction(System.Data.IsolationLevel.Serializable);
        return link;
      } catch (System.Exception) {
        Return(link);
        throw;
      }
    }
    internal override bool Ended(DbLink link) {
      try {
        _ = link.transaction.IsolationLevel;   // only while it lasts
        return false;
      } catch (System.InvalidOperationException) {
        return true;
      }
    }
    internal override void End(DbLink link, bool keep, Plus.Db._IError reason, bool patient) {
      base.End(link, keep, reason, patient);
      link.transaction.Dispose();
    }

    internal override void Return(DbLink link) {
      if (link.connection.State == System.Data.ConnectionState.Open) {
        if (used.Count > 2 * most) { used.Clear(); }   // of processes that are gone
        used[((Npgsql.NpgsqlConnection)link.connection).ProcessID] = System.Environment.TickCount64;
      }
      link.Dispose();
    }
    internal override bool Usable(DbLink link) { return false; }   // there are others
    // A cancelled statement ends the transaction here.
    internal override bool CancelInTransaction => false;
    internal override void Close() { source.Dispose(); }

    internal override void Bind(System.Data.Common.DbCommand command, int number, Plus.Sql._IValue value) {
      // Without names: they are $1, $2 and so on.
      var parameter = new Npgsql.NpgsqlParameter();
      if (value.is_Bool) { parameter.Value = value.dtor_b; }
      else if (value.is_Int) { parameter.Value = (long)value.dtor_n; }
      else if (value.is_Blob) { parameter.Value = Interop.Read(value.dtor_bytes); }
      else if (value.is_Number && Exactly(value.dtor_mantissa, value.dtor_exponent) is decimal d) { parameter.Value = d; }
      else {
        // Unknown: the server takes the type from where the value is, so that text also works for
        // columns with dates, UUIDs, JSON and so on.
        parameter.NpgsqlDbType = NpgsqlTypes.NpgsqlDbType.Unknown;
        parameter.Value = value.is_Null ? System.DBNull.Value
          : value.is_Number ? NumberText(value.dtor_mantissa, value.dtor_exponent) : Interop.ToNet(value.dtor_s);
      }
      command.Parameters.Add(parameter);
    }

    internal override Error Explain(System.Exception e) {
      if (e is not Npgsql.PostgresException error) {
        // Npgsql says why in the exception below this one: DbDriver.Fail looks there.
        return e is not Npgsql.NpgsqlException || e.InnerException != null ? null
          : e.Message.Contains("parameters") ? Plus.Db.Error.create_WrongStatement(Interop.ToDafny(e.Message))
          : Plus.Db.Error.create_NoConnection(Interop.ToDafny(e.Message));
      }
      var message = Interop.ToDafny(error.MessageText);
      switch (error.SqlState) {
        case "23505": return Plus.Db.Error.create_Duplicate(message);
        case "23503": return Plus.Db.Error.create_BrokenReference(message);
        case "40001": case "40P01": case "55P03": return Plus.Db.Error.create_Conflict(message);
        case "57014": return Plus.Db.Error.create_Timeout(message);
        case "22003": return Plus.Db.Error.create_OutOfRange(message);
        case "08P01": return Plus.Db.Error.create_WrongStatement(message);   // such as a value that is missing
        case "54000": return Plus.Db.Error.create_NotAccepted(message);   // such as a text that is too long for an index
      }
      switch (error.SqlState.Substring(0, 2)) {
        case "22": case "23": return Plus.Db.Error.create_NotAccepted(message);
        case "42": return Plus.Db.Error.create_WrongStatement(message);
        case "08": case "28": case "3D": case "53": case "57": return Plus.Db.Error.create_NoConnection(message);
        default: return Plus.Db.Error.create_Other(message);
      }
    }
  }
}
