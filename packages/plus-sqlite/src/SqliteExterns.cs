// Externs of Plus.Sqlite (Sqlite.dfy), over Microsoft.Data.Sqlite.
// nuget: Microsoft.Data.Sqlite 8.0.11
// static: e_sqlite3 = libsqlite3.a -lm
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Done = Std.Wrappers._IResult<_System._ITuple0, Plus.Db._IError>;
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

    // Only if it is free.
    public bool TakeNow() {
      lock (line) { return !taken && (taken = true); }
    }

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

  // A job in the queue, and how it ended.
  internal sealed class Waiting {
    internal readonly Plus.Db.Job job;
    internal Done done;
    internal System.Runtime.ExceptionServices.ExceptionDispatchInfo thrown;
    internal bool isOver;
    internal readonly long since = System.Environment.TickCount64;
    internal Waiting(Plus.Db.Job job) { this.job = job; }

    internal void DoAlone(System.Func<Plus.Db.Job, Done> perform) {
      thrown = null;
      try { done = perform(job); } catch (System.Exception e) { thrown = System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(e); }
    }
  }

  // The jobs that found somebody else writing. A thread does them, as many as there are in one transaction: that needs one COMMIT, and no
  // thread has to be woken up between them. The thread ends when there was nothing to do for a while.
  internal sealed class Queue {
    private const int StackBytes = 64 * 1024 * 1024;   // as those that answer requests: plans are functions of Dafny
    private const int Pause = 1000, Longest = 5;       // milliseconds: until the thread ends; for one transaction, unless a job takes longer
    private readonly SqliteDriver driver;
    private readonly Turns writer;
    private readonly int limit;                        // milliseconds to wait for the turn
    private readonly System.Collections.Generic.LinkedList<Waiting> jobs = new System.Collections.Generic.LinkedList<Waiting>();
    private System.Threading.Thread thread;            // null when none is running

    internal Queue(SqliteDriver driver, Turns writer, int limit) {
      this.driver = driver;
      this.writer = writer;
      this.limit = limit;
    }

    // False if there is no thread to do it, or if this is that thread: a job that asks for another one would wait for itself.
    internal bool Perform(Waiting me) {
      System.Collections.Generic.LinkedListNode<Waiting> place;
      lock (jobs) {
        if (thread == System.Threading.Thread.CurrentThread) { return false; }
        if (thread == null) {
          var one = new System.Threading.Thread(Work, StackBytes) { IsBackground = true };
          try { one.Start(); } catch (System.Exception) { return false; }
          thread = one;
        }
        place = jobs.AddLast(me);
        if (jobs.Count == 1) { System.Threading.Monitor.Pulse(jobs); }
      }
      if (IsOver(me, limit)) { return true; }
      lock (jobs) {
        if (place.List != null) {   // one before it takes too long
          jobs.Remove(place);
          me.done = driver.NotKept(SqliteDriver.TooLate());
          return true;
        }
      }
      return IsOver(me, System.Threading.Timeout.Infinite);
    }

    private static bool IsOver(Waiting me, int milliseconds) {
      lock (me) {
        return me.isOver || System.Threading.Monitor.Wait(me, milliseconds) || me.isOver;
      }
    }

    // The first one, if it came by then.
    private Waiting Next(long latest = long.MaxValue) {
      lock (jobs) {
        if (jobs.Count == 0 || jobs.First.Value.since > latest) { return null; }
        var first = jobs.First.Value;
        jobs.RemoveFirst();
        return first;
      }
    }

    private void Work() {
      while (true) {
        long since;
        lock (jobs) {
          if (jobs.Count == 0) { System.Threading.Monitor.Wait(jobs, Pause); }
          if (jobs.Count == 0) {
            thread = null;
            return;
          }
          since = jobs.First.Value.since;
        }
        var some = new System.Collections.Generic.List<Waiting>();
        try {
          int left = (int)System.Math.Max(0, since + limit - System.Environment.TickCount64);
          if (!writer.Take(left)) { throw SqliteDriver.TooLate(); }
          var link = driver.BeginNow(false, since);
          long start = System.Environment.TickCount64;
          driver.PerformAll(link, some, () => some.Count > 0 && System.Environment.TickCount64 - start >= Longest ? null : Next());
        } catch (System.Exception e) {   // it did not begin. Who came later can still wait, unless it is something else than the time
          var latest = driver.Fail(e).is_Timeout ? System.Environment.TickCount64 - limit : long.MaxValue;
          for (var job = Next(latest); job != null; job = Next(latest)) {
            job.done = driver.NotKept(e);
            some.Add(job);
          }
        }
        foreach (var job in some) {
          lock (job) {
            job.isOver = true;
            System.Threading.Monitor.Pulse(job);
          }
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
    private readonly Queue queue;
    private bool closed;

    internal SqliteDriver(string file, bool memory) {
      this.memory = memory;
      queue = new Queue(this, writer, WaitSeconds * 1000);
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
          var link = new DbLink(connection, true);
          SQLitePCL.raw.sqlite3_set_authorizer(connection.Handle, Allow, new System.WeakReference<DbLink>(link));
          return link;
        } catch (System.Exception) {
          connection.Dispose();
          throw;
        }
      } catch (System.Exception) {
        if (memory) { onlyOne.Release(); }
        throw;
      }
    }

    // SQLite asks this about everything that a statement does, when it prepares it: so nothing begins or ends a transaction here but
    // this library, in whatever words, also in the second statement of a text.
    private static readonly SQLitePCL.strdelegate_authorizer Allow = (data, action, a, b, _, _) => {
      if (action != SQLitePCL.raw.SQLITE_TRANSACTION && action != SQLitePCL.raw.SQLITE_SAVEPOINT) { return SQLitePCL.raw.SQLITE_OK; }
      // Weak, because SQLite holds on to it: otherwise nobody would clean up the connections of a Database that was forgotten.
      if (!((System.WeakReference<DbLink>)data).TryGetTarget(out var link)) { return SQLitePCL.raw.SQLITE_DENY; }
      if (link.own) { return SQLitePCL.raw.SQLITE_OK; }
      if (action == SQLitePCL.raw.SQLITE_SAVEPOINT   // a: BEGIN, RELEASE or ROLLBACK; b: its name
          && !b.StartsWith("plus_db_", System.StringComparison.OrdinalIgnoreCase) && SQLitePCL.raw.sqlite3_get_autocommit(Handle(link)) == 0) {
        return SQLitePCL.raw.SQLITE_OK;
      }
      link.refused = true;
      return SQLitePCL.raw.SQLITE_DENY;
    };

    internal override bool Ended(DbLink link) { return SQLitePCL.raw.sqlite3_get_autocommit(Handle(link)) != 0; }

    // Some errors, such as a full disk, end a transaction.
    internal override void End(DbLink link, bool keep, Plus.Db._IError reason, bool patient) {
      if (reason == null || !Ended(link)) { base.End(link, keep, reason, patient); }
    }

    // It begins and ends a transaction itself, about which the library asks as well. No comments, and nothing behind it.
    private static readonly System.Text.RegularExpressions.Regex Vacuum = new System.Text.RegularExpressions.Regex(
      @"^\s*VACUUM\b(?!.*(--|/\*))([^;']|'[^']*')*;?\s*$", System.Text.RegularExpressions.RegexOptions.IgnoreCase
      | System.Text.RegularExpressions.RegexOptions.CultureInvariant | System.Text.RegularExpressions.RegexOptions.Singleline);

    internal override DbLink Begin(bool patient) {
      if (memory) { return base.Begin(patient); }   // the only connection is the turn
      long start = System.Environment.TickCount64;
      TakeTurn(patient);
      return BeginNow(patient, start);
    }

    // For who has the turn, which is over when this fails, or with Return.
    internal DbLink BeginNow(bool patient, long start) {
      DbLink link = null;
      try {
        link = Take(patient);
        // BEGIN as a command would sleep 150 ms each time that another program writes, and SQLite's own waiting is one second at a
        // time in the library that comes with the NuGet package.
        for (int pause = 1; ; pause = System.Math.Min(20, 2 * pause)) {
          link.own = true;
          int code = SQLitePCL.raw.sqlite3_exec(Handle(link), BeginText);
          link.own = false;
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

    // Whoever finds nobody writing does the job at once. The others leave it to `queue`.
    internal override Done Perform(Plus.Db.Job job) {
      if (memory) { return base.Perform(job); }
      if (!writer.TakeNow()) {
        var waiting = new Waiting(job);
        if (!queue.Perform(waiting)) { return base.Perform(job); }
        waiting.thrown?.Throw();
        return waiting.done;
      }
      DbLink link;
      try { link = BeginNow(false, System.Environment.TickCount64); } catch (System.Exception e) { return NotKept(e); }
      return Alone(job, link);
    }

    // Does jobs that had to wait, one after the other in the transaction that has begun here, and adds them to `some`; how each ended is in
    // there as well. Each has a savepoint, so that it can be forgotten without the others. When the transaction as a whole is lost, each
    // gets one of its own instead: who saw what others had changed must not have the last word about it.
    internal void PerformAll(DbLink link, System.Collections.Generic.List<Waiting> some, System.Func<Waiting> next) {
      bool isKept = false;
      try {
        for (var job = next(); job != null; job = next()) {
          some.Add(job);
          link.Do("SAVEPOINT plus_db_job", false);
          var part = Plus.Db.Transaction.Part(this, link);
          bool keep = false;
          job.done = Kept;
          try { keep = job.job.Do(part); } catch (System.Exception e) { job.thrown = System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(e); }
          if (!part.End() && keep) {
            keep = false;
            job.done = NotKept(part.Reason);
          }
          if (Usable(link)) { break; }   // some mistakes, such as a full disk, end a transaction
          if (!keep) { link.Do("ROLLBACK TO plus_db_job", false); }
          link.Do("RELEASE plus_db_job", false);
        }
        link.Do("COMMIT", false);
        isKept = true;
      } catch (System.Exception) {
        try { if (!Usable(link)) { link.Do("ROLLBACK", false); } } catch (System.Exception) { link.connection.Close(); }
      }
      Return(link);
      if (!isKept) { foreach (var job in some) { job.DoAlone(base.Perform); } }
    }

    private void TakeTurn(bool patient) {
      if (!writer.Take(patient ? -1 : WaitSeconds * 1000)) { throw TooLate(); }
    }

    internal static System.Exception TooLate() { return new System.TimeoutException("another transaction is writing to this database"); }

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

    // INSERT ... RETURNING, as Insert has it, and others like it. A SELECT that is taken for one of them only waits.
    private static readonly System.Text.RegularExpressions.Regex Reading = new System.Text.RegularExpressions.Regex(
      @"^\s*(SELECT|VALUES|EXPLAIN|PRAGMA)\b|^\s*WITH\b(?!.*\b(INSERT|UPDATE|DELETE|REPLACE)\b)",
      System.Text.RegularExpressions.RegexOptions.IgnoreCase | System.Text.RegularExpressions.RegexOptions.CultureInvariant
      | System.Text.RegularExpressions.RegexOptions.Singleline);

    internal override bool BeginWriting(DbLink link, string text, bool patient) {
      if (memory || link.writes || text.StartsWith("SELECT ", System.StringComparison.Ordinal) || Reading.IsMatch(text)) { return false; }
      TakeTurn(patient);
      return true;
    }

    internal override void EndWriting() { writer.Release(); }

    // What sqlite3_changes says is about an earlier statement when this one changed no rows.
    private static int Change(DbLink link, System.Data.Common.DbCommand command) {
      int before = SQLitePCL.raw.sqlite3_total_changes(Handle(link));
      int changed;
      link.own = Vacuum.IsMatch(command.CommandText);
      try { changed = command.ExecuteNonQuery(); } finally { link.own = false; }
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
        var close = double.Parse(NumberText(value.dtor_mantissa, value.dtor_exponent), System.Globalization.CultureInfo.InvariantCulture);
        if (double.IsInfinity(close)) { throw new System.OverflowException("a number that is too large for SQLite"); }
        plain = close;
      }
      else if (value.is_Text) { plain = Interop.ToNet(value.dtor_s); }
      else { plain = Interop.Read(value.dtor_bytes); }
      ((Microsoft.Data.Sqlite.SqliteCommand)command).Parameters.AddWithValue("?" + number, plain);
    }

    // The usual values come from SQLite itself: a reader of ADO.NET asks it several times for each of them, and makes a string for a text.
    internal override Dafny.ISequence<Plus.Sql._IValue> ReadRow(System.Data.Common.DbDataReader reader) {
      var row = new Plus.Sql._IValue[reader.FieldCount];
      var statement = ((Microsoft.Data.Sqlite.SqliteDataReader)reader).Handle;
      for (int i = 0; i < row.Length; i++) {
        switch (SQLitePCL.raw.sqlite3_column_type(statement, i)) {
          case SQLitePCL.raw.SQLITE_NULL: row[i] = Null; break;
          case SQLitePCL.raw.SQLITE_INTEGER: row[i] = Plus.Sql.Value.create_Int(SQLitePCL.raw.sqlite3_column_int64(statement, i)); break;
          case SQLitePCL.raw.SQLITE_TEXT:
            SQLitePCL.raw.sqlite3_column_text(statement, i);   // makes it UTF-8, which not every file has; the next one says how long it is
            row[i] = Plus.Sql.Value.create_Text(Interop.ToText(SQLitePCL.raw.sqlite3_column_blob(statement, i)));
            break;
          default: row[i] = Read(reader, i); break;
        }
      }
      return Interop.Own(row);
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
        case 23: return Plus.Db.Error.create_WrongStatement(Interop.ToDafny(NotYours));
        case 10: case 11: case 14: case 26: return Plus.Db.Error.create_NoConnection(message);
        // A number that no longer fits into 64 bits became one with a point.
        case 19 when error.Message.Contains("cannot store REAL value in INTEGER column"): return Plus.Db.Error.create_OutOfRange(message);
        case 19: case 20: return Plus.Db.Error.create_NotAccepted(message);
        default: return Plus.Db.Error.create_Other(message);
      }
    }
  }
}
