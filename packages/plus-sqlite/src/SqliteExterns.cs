// Externs of Plus.Sqlite (Sqlite.dfy), over Microsoft.Data.Sqlite.
// nuget: Microsoft.Data.Sqlite 8.0.11
// static: e_sqlite3 = libsqlite3.a -lm
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Opened = Std.Wrappers._IResult<Plus.Db.Database, Plus.Db._IError>;

  public static class SqliteExterns {
    public static Opened Open(DString path) {
      var file = Interop.ToNet(path);
      // ":memory:", "" and "file:..." have a meaning of their own in SQLite.
      return OpenWith(System.IO.Path.IsPathRooted(file) ? file : "./" + file, false, file == "" || file.Contains('\0'));
    }

    public static Opened OpenMemory() { return OpenWith(":memory:", true, false); }

    private static Opened OpenWith(string file, bool memory, bool wrong) {
      if (wrong) {
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(
          Plus.Db.Error.create_NoConnection(Interop.ToDafny("not the name of a file")));
      }
      var driver = new SqliteDriver(file, memory);
      try {
        driver.Return(driver.Take());   // is it there, and a database?
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Success(new Plus.Db.Database { driver = driver });
      } catch (System.Exception e) {
        driver.Close();
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(driver.Fail(e));
      }
    }
  }

  internal sealed class SqliteDriver : DbDriver {
    private const int WaitSeconds = 5;
    private const int MostIdle = 32;
    private readonly string settings;
    private readonly bool memory;
    private readonly System.Collections.Generic.Stack<DbLink> idle = new System.Collections.Generic.Stack<DbLink>();
    private readonly System.Threading.SemaphoreSlim onlyOne;    // for a database in memory
    private bool closed;

    internal SqliteDriver(string file, bool memory) {
      this.memory = memory;
      onlyOne = memory ? new System.Threading.SemaphoreSlim(1) : null;
      settings = new Microsoft.Data.Sqlite.SqliteConnectionStringBuilder {
        DataSource = file, Pooling = false, ForeignKeys = true, DefaultTimeout = WaitSeconds
      }.ToString();
    }

    internal override Plus.Sql._IDialect Dialect => Plus.Sql.Dialect.create_Sqlite();

    // IMMEDIATE: waits for other writers now, rather than failing in the middle.
    internal override string BeginText => "BEGIN IMMEDIATE";

    internal override DbLink Take() {
      if (memory && !onlyOne.Wait(WaitSeconds * 1000)) {
        throw new System.TimeoutException("another transaction is using this database in memory");
      }
      try {
        lock (idle) {
          if (closed) { throw new System.ObjectDisposedException("database"); }
          if (idle.Count > 0) { return idle.Pop(); }
        }
        var connection = new Microsoft.Data.Sqlite.SqliteConnection(settings);
        try {
          connection.Open();
          using var command = connection.CreateCommand();
          // WAL: readers and a writer do not wait for each other. With it, NORMAL is safe against
          // corruption; after a power cut, the last transactions may be missing.
          command.CommandText = memory ? "PRAGMA case_sensitive_like = 0"
                                       : "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL";
          command.ExecuteNonQuery();
          return new DbLink(connection, true);
        } catch (System.Exception) {
          connection.Dispose();
          throw;
        }
      } catch (System.Exception) {
        if (memory) { onlyOne.Release(); }
        throw;
      }
    }

    internal override void Return(DbLink link) {
      bool keep;
      lock (idle) {
        keep = !closed && link.connection.State == System.Data.ConnectionState.Open && idle.Count < MostIdle;
        if (keep) { idle.Push(link); }
      }
      if (!keep) { link.Dispose(); }
      if (memory) { onlyOne.Release(); }
    }

    internal override void Close() {
      DbLink[] unused;
      lock (idle) {
        closed = true;
        unused = idle.ToArray();
        idle.Clear();
      }
      foreach (var link in unused) { link.Dispose(); }
    }

    internal override void Bind(System.Data.Common.DbCommand command, int number, Plus.Sql._IValue value) {
      object plain;
      if (value.is_Null) { plain = System.DBNull.Value; }
      else if (value.is_Bool) { plain = value.dtor_b ? 1L : 0L; }
      else if (value.is_Int) { plain = (long)value.dtor_n; }
      else if (value.is_Number) {
        plain = double.Parse(NumberText(value.dtor_mantissa, value.dtor_exponent),
                             System.Globalization.CultureInfo.InvariantCulture);
      }
      else if (value.is_Text) { plain = Interop.ToNet(value.dtor_s); }
      else { plain = value.dtor_bytes.CloneAsArray(); }
      ((Microsoft.Data.Sqlite.SqliteCommand)command).Parameters.AddWithValue("?" + number, plain);
    }

    internal override Error Explain(System.Exception e) {
      if (e is not Microsoft.Data.Sqlite.SqliteException error) { return null; }
      var message = Interop.ToDafny(error.Message);
      switch (error.SqliteExtendedErrorCode) {
        case 1555: case 2067: case 2579: return Plus.Db.Error.create_Duplicate(message);
        case 787: case 1811: return Plus.Db.Error.create_BrokenReference(message);
      }
      switch (error.SqliteErrorCode) {
        case 1: return Plus.Db.Error.create_WrongStatement(message);
        case 5: case 6: return Plus.Db.Error.create_Conflict(message);
        case 10: case 11: case 14: case 23: case 26: return Plus.Db.Error.create_NoConnection(message);
        case 19: case 20: return Plus.Db.Error.create_NotAccepted(message);
        default: return Plus.Db.Error.create_Other(message);
      }
    }
  }
}
