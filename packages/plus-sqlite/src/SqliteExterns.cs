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
        driver.Return(driver.Take(false));   // is it there, and a database?
        // For STRICT tables; RETURNING and NULLS FIRST are older. The library may be the one of the machine.
        if (SQLitePCL.raw.sqlite3_libversion_number() < 3037000) {
          driver.Close();
          return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(Plus.Db.Error.create_NoConnection(Interop.ToDafny(
            "this program was built with SQLite " + SQLitePCL.raw.sqlite3_libversion().utf8_to_string() + ", and needs 3.37 or later")));
        }
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Success(new Plus.Db.Database { driver = driver });
      } catch (System.Exception e) {
        driver.Close();
        return Std.Wrappers.Result<Plus.Db.Database, Error>.create_Failure(driver.Fail(e));
      }
    }
  }

  // One at a time. Who comes first goes first, but it takes time to wake a thread up: until then, one that is running can go
  // before it, unless the first in line has waited for `Patience` already. (As the mutex of Go does. A SemaphoreSlim has no
  // such limit: with many writers, some wait ten times as long as others.)
  internal sealed class Turns {
    private const int Patience = 10;   // milliseconds

    private sealed class Waiting {
      public readonly long Since = System.Environment.TickCount64;
      public bool IsCalled;   // look whether it is free
      public bool HasIt;
    }

    private readonly System.Collections.Generic.LinkedList<Waiting> line = new System.Collections.Generic.LinkedList<Waiting>();
    private bool taken;

    // False when it takes longer than this; -1: as long as it takes.
    public bool Take(int milliseconds) {
      Waiting me;
      lock (line) {
        if (!taken) { taken = true; return true; }
        me = new Waiting();
        line.AddLast(me);
      }
      while (true) {
        lock (me) {
          while (!me.IsCalled) {
            long left = milliseconds < 0 ? -1 : milliseconds - (System.Environment.TickCount64 - me.Since);
            if (milliseconds >= 0 && left <= 0) { break; }
            System.Threading.Monitor.Wait(me, (int)left);
          }
        }
        lock (line) {
          if (me.HasIt) { return true; }
          if (!taken) { taken = true; line.Remove(me); return true; }
          if (!me.IsCalled) { line.Remove(me); return false; }   // too late
          me.IsCalled = false;
        }
      }
    }

    public void Release() {
      Waiting first = null;
      lock (line) {
        taken = false;
        if (line.Count > 0) {
          first = line.First.Value;
          if (System.Environment.TickCount64 - first.Since >= Patience) {
            taken = first.HasIt = true;
            line.RemoveFirst();
          }
        }
      }
      if (first != null) {
        lock (first) {
          first.IsCalled = true;
          System.Threading.Monitor.Pulse(first);
        }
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
    // A file has one writer at a time. Those of this Database wait for their turn here; for others, such as another program, there is
    // only looking again and again whether the file is free.
    private readonly Turns writer = new Turns();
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

    internal override DbLink Take(bool patient) {
      if (memory && !onlyOne.Wait(patient ? -1 : WaitSeconds * 1000)) {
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
          command.CommandText = memory ? "PRAGMA foreign_keys"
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

    internal override DbLink Begin(bool patient) {
      if (memory) { return base.Begin(patient); }   // the only connection is the turn
      long start = System.Environment.TickCount64;
      TakeTurn(patient);
      DbLink link = null;
      try {
        link = Take(patient);
        // BEGIN as a command would sleep 150 ms each time that another program writes, and SQLite's own waiting is one second at a
        // time in the library that comes with the NuGet package.
        for (int pause = 1; ; pause = System.Math.Min(20, 2 * pause)) {
          int code = SQLitePCL.raw.sqlite3_exec(Handle(link), BeginText);
          bool late = !patient && System.Environment.TickCount64 - start >= WaitSeconds * 1000;
          if (code != SQLitePCL.raw.SQLITE_BUSY || late) {
            Microsoft.Data.Sqlite.SqliteException.ThrowExceptionForRC(code, Handle(link));
            break;
          }
          System.Threading.Thread.Sleep(pause);
        }
        link.writes = true;
        return link;
      } catch (System.Exception) {
        if (link != null) { Return(link); }
        writer.Release();
        throw;
      }
    }

    private void TakeTurn(bool patient) {
      if (!writer.Take(patient ? -1 : WaitSeconds * 1000)) {
        throw new System.TimeoutException("another transaction is writing to this database");
      }
    }

    private static SQLitePCL.sqlite3 Handle(DbLink link) {
      return ((Microsoft.Data.Sqlite.SqliteConnection)link.connection).Handle;
    }

    // Not in a transaction.
    internal override bool Usable(DbLink link) { return SQLitePCL.raw.sqlite3_get_autocommit(Handle(link)) != 0; }

    // Outside of a transaction, a statement that changes something is a writer like any other.
    internal override int Execute(DbLink link, System.Data.Common.DbCommand command) {
      if (memory || link.writes) { return Change(link, command); }
      TakeTurn(command.CommandTimeout == 0);
      try { return Change(link, command); } finally { writer.Release(); }
    }

    // What sqlite3_changes says is about an earlier statement when this one changed no rows.
    private static int Change(DbLink link, System.Data.Common.DbCommand command) {
      int before = SQLitePCL.raw.sqlite3_total_changes(Handle(link));
      int changed = command.ExecuteNonQuery();
      return SQLitePCL.raw.sqlite3_total_changes(Handle(link)) == before ? 0 : changed;
    }

    internal override void Return(DbLink link) {
      bool keep, wrote = link.writes;
      link.writes = false;
      lock (idle) {
        keep = !closed && link.connection.State == System.Data.ConnectionState.Open && idle.Count < MostIdle;
        if (keep) { idle.Push(link); }
        // The data of a database in memory is gone with its connection: better Closed than an empty one.
        else if (memory) { closed = true; }
      }
      if (!keep) { link.Dispose(); }
      if (memory) { onlyOne.Release(); }
      if (wrote) { writer.Release(); }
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
        case 517: return Plus.Db.Error.create_Conflict(message);   // the data changed since this transaction read it
        case 787: case 1811: return Plus.Db.Error.create_BrokenReference(message);
      }
      switch (error.SqliteErrorCode) {
        case 1:   // the sum of a column
          return error.Message.Contains("integer overflow") ? Plus.Db.Error.create_OutOfRange(message)
                                                            : Plus.Db.Error.create_WrongStatement(message);
        // Another one was writing all the time that we waited: trying again at once would not help.
        case 5: case 6: return Plus.Db.Error.create_Timeout(message);
        case 10: case 11: case 14: case 23: case 26: return Plus.Db.Error.create_NoConnection(message);
        case 19: case 20: return Plus.Db.Error.create_NotAccepted(message);
        default: return Plus.Db.Error.create_Other(message);
      }
    }
  }
}
