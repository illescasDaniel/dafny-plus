// Externs of Plus.Postgres (Postgres.dfy), over Npgsql.
// nuget: Npgsql 8.0.6
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Opened = Std.Wrappers._IResult<Plus.Db.Database, Plus.Db._IError>;

  public static class PostgresExterns {
    // The time "infinity" is then an error when it is read, and not the first or last day that .NET knows.
    static PostgresExterns() { System.AppContext.SetSwitch("Npgsql.DisableDateTimeInfinityConversions", true); }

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

    internal PostgresDriver(Npgsql.NpgsqlConnectionStringBuilder settings) {
      var builder = new Npgsql.NpgsqlSlimDataSourceBuilder(settings.ToString());
      builder.EnableTransportSecurity();
      source = builder.Build();
    }

    internal override Plus.Sql._IDialect Dialect => Plus.Sql.Dialect.create_Postgres();
    // Each transaction sees the data as if it ran alone; otherwise one fails, with Conflict.
    internal override string BeginText => "BEGIN ISOLATION LEVEL SERIALIZABLE";
    internal override DbLink Take(bool patient) { return new DbLink(source.OpenConnection(), false); }
    internal override void Return(DbLink link) { link.Dispose(); }
    internal override bool Usable(DbLink link) { return false; }   // there are others
    internal override void Close() { source.Dispose(); }

    internal override void Bind(System.Data.Common.DbCommand command, int number, Plus.Sql._IValue value) {
      // Without names: they are $1, $2 and so on.
      var parameter = new Npgsql.NpgsqlParameter();
      if (value.is_Bool) { parameter.Value = value.dtor_b; }
      else if (value.is_Int) { parameter.Value = (long)value.dtor_n; }
      else if (value.is_Blob) { parameter.Value = value.dtor_bytes.CloneAsArray(); }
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

    // The number as a .NET decimal, if it is one: at most 96 bits, and 28 digits after the point.
    private static decimal? Exactly(System.Numerics.BigInteger mantissa, System.Numerics.BigInteger exponent) {
      if (exponent > 0 && exponent <= 28) {
        mantissa *= System.Numerics.BigInteger.Pow(10, (int)exponent);
        exponent = 0;
      }
      if (exponent > 0 || exponent < -28 || System.Numerics.BigInteger.Abs(mantissa) > new System.Numerics.BigInteger(decimal.MaxValue)) {
        return null;
      }
      var bits = decimal.GetBits((decimal)System.Numerics.BigInteger.Abs(mantissa));
      return new decimal(bits[0], bits[1], bits[2], mantissa.Sign < 0, (byte)-(int)exponent);
    }

    internal override Error Explain(System.Exception e) {
      if (e is not Npgsql.PostgresException error) {
        // Npgsql says why in the exception below this one: DbDriver.Fail looks there.
        return e is Npgsql.NpgsqlException && e.InnerException == null
          ? Plus.Db.Error.create_NoConnection(Interop.ToDafny(e.Message)) : null;
      }
      var message = Interop.ToDafny(error.MessageText);
      switch (error.SqlState) {
        case "23505": return Plus.Db.Error.create_Duplicate(message);
        case "23503": return Plus.Db.Error.create_BrokenReference(message);
        case "40001": case "40P01": case "55P03": return Plus.Db.Error.create_Conflict(message);
        case "57014": return Plus.Db.Error.create_Timeout(message);
        case "22003": return Plus.Db.Error.create_OutOfRange(message);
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
