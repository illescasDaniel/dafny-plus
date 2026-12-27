// Externs of Plus.Db (Db.dfy), over ADO.NET. What differs between databases is in a DbDriver: see
// SqliteExterns.cs and PostgresExterns.cs. Every method catches all exceptions and maps them to
// Plus.Db.Error.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Value = Plus.Sql._IValue;
  using Row = Dafny.ISequence<Plus.Sql._IValue>;
  using Statement = Dafny.ISequence<Plus.Sql._IPiece>;

  // A connection in use, with the statements that were prepared on it.
  internal sealed class DbLink {
    private const int MostPrepared = 200;
    private const int LongestPrepared = 4000;
    internal readonly System.Data.Common.DbConnection connection;
    private readonly System.Collections.Generic.Dictionary<string, System.Data.Common.DbCommand> prepared;

    // reuse: keep commands. For databases whose own library does not.
    internal DbLink(System.Data.Common.DbConnection connection, bool reuse) {
      this.connection = connection;
      prepared = reuse ? new System.Collections.Generic.Dictionary<string, System.Data.Common.DbCommand>() : null;
    }

    internal System.Data.Common.DbCommand Command(string text, out bool kept) {
      if (prepared != null && prepared.TryGetValue(text, out var known)) {
        known.Parameters.Clear();
        kept = true;
        return known;
      }
      var command = connection.CreateCommand();
      command.CommandText = text;
      kept = prepared != null && text.Length <= LongestPrepared;
      if (kept) {
        if (prepared.Count >= MostPrepared) { Forget(); }
        prepared[text] = command;
      }
      return command;
    }

    private void Forget() {
      foreach (var command in prepared.Values) { command.Dispose(); }
      prepared.Clear();
    }

    internal void Dispose() {
      try {
        if (prepared != null) { Forget(); }
        connection.Dispose();
      } catch (System.Exception) { }
    }
  }

  internal abstract class DbDriver {
    internal abstract Plus.Sql._IDialect Dialect { get; }
    internal abstract string BeginText { get; }

    // A connection for one user at a time.
    internal abstract DbLink Take();
    internal abstract void Return(DbLink link);
    internal abstract void Close();

    // Adds the next parameter.
    internal abstract void Bind(System.Data.Common.DbCommand command, int number, Value value);

    // The error for an exception that this database's own library throws, or null.
    internal abstract Error Explain(System.Exception e);

    internal Error Fail(System.Exception e) {
      var message = Interop.ToDafny(e.Message);
      try {
        var known = Explain(e);
        if (known != null) { return known; }
      } catch (System.Exception) { }
      for (var cause = e; cause != null; cause = cause.InnerException) {
        if (cause is System.TimeoutException) { return Plus.Db.Error.create_Timeout(message); }
        if (cause is System.Net.Sockets.SocketException || cause is System.IO.IOException) {
          return Plus.Db.Error.create_NoConnection(message);
        }
        if (cause is System.OverflowException) { return Plus.Db.Error.create_OutOfRange(message); }
      }
      if (e is System.ObjectDisposedException) { return Plus.Db.Error.create_Closed(); }
      return Plus.Db.Error.create_Other(message);
    }

    // ---------------------------------------------------------------- running

    private System.Data.Common.DbCommand Prepare(DbLink link, Statement statement, out bool kept) {
      var command = link.Command(Interop.ToNet(Plus.Sql.__default.ToText(statement, Dialect)), out kept);
      int number = 0;
      foreach (var value in Plus.Sql.__default.Arguments(statement).Elements) { Bind(command, ++number, value); }
      return command;
    }

    internal Std.Wrappers._IResult<System.Numerics.BigInteger, Error> Run(DbLink link, Statement statement) {
      var command = Prepare(link, statement, out var kept);
      try {
        // -1 for statements that do not change rows.
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Success(
          System.Math.Max(0, command.ExecuteNonQuery()));
      } finally {
        if (!kept) { command.Dispose(); }
      }
    }

    internal Std.Wrappers._IResult<Dafny.ISequence<Row>, Error> Rows(DbLink link, Statement statement) {
      var command = Prepare(link, statement, out var kept);
      try {
        var rows = new System.Collections.Generic.List<Row>();
        using (var reader = command.ExecuteReader()) {
          while (reader.Read()) {
            var row = new Value[reader.FieldCount];
            for (int i = 0; i < row.Length; i++) { row[i] = Read(reader, i); }
            rows.Add(Dafny.Sequence<Value>.FromArray(row));
          }
        }
        return Std.Wrappers.Result<Dafny.ISequence<Row>, Error>.create_Success(
          Dafny.Sequence<Row>.FromArray(rows.ToArray()));
      } finally {
        if (!kept) { command.Dispose(); }
      }
    }

    private static readonly Value Null = Plus.Sql.Value.create_Null();

    private static Value Text(string text) { return Plus.Sql.Value.create_Text(Interop.ToDafny(text)); }

    private static Value Read(System.Data.Common.DbDataReader reader, int i) {
      if (reader.IsDBNull(i)) { return Null; }
      var culture = System.Globalization.CultureInfo.InvariantCulture;
      switch (reader.GetValue(i)) {
        case long n: return Plus.Sql.Value.create_Int(n);
        case int n: return Plus.Sql.Value.create_Int(n);
        case short n: return Plus.Sql.Value.create_Int(n);
        case uint n: return Plus.Sql.Value.create_Int(n);
        case bool b: return Plus.Sql.Value.create_Bool(b);
        case string s: return Text(s);
        case char c: return Text(c.ToString());
        case byte[] bytes: return Plus.Sql.Value.create_Blob(Interop.ToDafny(bytes));
        case decimal d: return Number(d.ToString(culture));
        // The shortest text that is read back as the same number.
        case double d: return Number(d.ToString("R", culture));
        case float f: return Number(f.ToString("R", culture));
        case System.Guid id: return Text(id.ToString());
        case System.DateTime t: return Text(TimeText(t, reader.GetDataTypeName(i)));
        case System.DateTimeOffset t: return Text(t.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'", culture));
        case System.DateOnly d: return Text(d.ToString("yyyy-MM-dd", culture));
        case System.TimeOnly t: return Text(t.ToString("HH:mm:ss.FFFFFFF", culture));
        case System.TimeSpan t: return Text(t.ToString("c", culture));
        case var other: throw new System.NotSupportedException(
          "values of type " + reader.GetDataTypeName(i) + " (" + other.GetType().Name + ") are not supported: "
          + "convert column " + reader.GetName(i) + " to text in the statement");
      }
    }

    private static string TimeText(System.DateTime t, string type) {
      var culture = System.Globalization.CultureInfo.InvariantCulture;
      if (type == "date") { return t.ToString("yyyy-MM-dd", culture); }
      return t.ToString("yyyy-MM-dd'T'HH:mm:ss.FFFFFFF", culture) + (t.Kind == System.DateTimeKind.Utc ? "Z" : "");
    }

    // "-12.5", "1E+20": a decimal number. Not NaN or Infinity.
    private static Value Number(string text) {
      int e = text.IndexOf('E');
      var digits = e < 0 ? text : text.Substring(0, e);
      int exponent = e < 0 ? 0 : int.Parse(text.Substring(e + 1), System.Globalization.CultureInfo.InvariantCulture);
      int point = digits.IndexOf('.');
      if (point >= 0) {
        exponent -= digits.Length - point - 1;
        digits = digits.Remove(point, 1);
      }
      if (!System.Numerics.BigInteger.TryParse(digits, System.Globalization.NumberStyles.AllowLeadingSign,
                                               System.Globalization.CultureInfo.InvariantCulture, out var mantissa)) {
        throw new System.NotSupportedException("the number " + text + " is not supported");
      }
      return Plus.Sql.Value.create_Number(mantissa, exponent);
    }

    // For Bind: "125e-1", which databases read as a number.
    internal static string NumberText(System.Numerics.BigInteger mantissa, System.Numerics.BigInteger exponent) {
      return mantissa.ToString(System.Globalization.CultureInfo.InvariantCulture) + "e"
        + exponent.ToString(System.Globalization.CultureInfo.InvariantCulture);
    }
  }
}

namespace Plus.Db {
  using Statement = Dafny.ISequence<Plus.Sql._IPiece>;
  using Rows_ = Dafny.ISequence<Dafny.ISequence<Plus.Sql._IValue>>;

  public partial class Database : Session {
    internal Plus.DbDriver driver;

    public Plus.Sql._IDialect Dialect() {
      return driver == null ? Plus.Sql.Dialect.create_Sqlite() : driver.Dialect;
    }

    private Std.Wrappers._IResult<R, _IError> With<R>(
      System.Func<Plus.DbLink, Std.Wrappers._IResult<R, _IError>> work)
    {
      if (driver == null) { return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Closed()); }
      try {
        var link = driver.Take();
        try { return work(link); } finally { driver.Return(link); }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<R, _IError>.create_Failure(driver.Fail(e));
      }
    }

    public Std.Wrappers._IResult<System.Numerics.BigInteger, _IError> Run(Statement statement) {
      return With(link => driver.Run(link, statement));
    }

    public Std.Wrappers._IResult<Rows_, _IError> Rows(Statement statement) {
      return With(link => driver.Rows(link, statement));
    }

    public Std.Wrappers._IResult<Transaction, _IError> Begin() {
      if (driver == null) { return Std.Wrappers.Result<Transaction, _IError>.create_Failure(Error.create_Closed()); }
      try {
        var link = driver.Take();
        try {
          Transaction.Command(link, driver.BeginText);
        } catch (System.Exception) {
          driver.Return(link);
          throw;
        }
        return Std.Wrappers.Result<Transaction, _IError>.create_Success(new Transaction { driver = driver, link = link });
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Transaction, _IError>.create_Failure(driver.Fail(e));
      }
    }

    public void Close() {
      try { driver?.Close(); } catch (System.Exception) { }
    }
  }

  public partial class Transaction : Session {
    internal Plus.DbDriver driver;
    internal Plus.DbLink link;    // null when it is finished
    private bool failed;          // a statement failed: nothing can be kept
    private _IError reason;

    internal static void Command(Plus.DbLink link, string text) {
      using var command = link.connection.CreateCommand();
      command.CommandText = text;
      command.ExecuteNonQuery();
    }

    public Plus.Sql._IDialect Dialect() {
      return driver == null ? Plus.Sql.Dialect.create_Sqlite() : driver.Dialect;
    }

    private Std.Wrappers._IResult<R, _IError> With<R>(
      System.Func<Plus.DbLink, Std.Wrappers._IResult<R, _IError>> work)
    {
      lock (this) {
        if (link == null) { return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Closed()); }
        try {
          return work(link);
        } catch (System.Exception e) {
          var error = driver.Fail(e);
          // PostgreSQL accepts no more statements then. The same for every database.
          if (!failed) { failed = true; reason = error; }
          return Std.Wrappers.Result<R, _IError>.create_Failure(error);
        }
      }
    }

    public Std.Wrappers._IResult<System.Numerics.BigInteger, _IError> Run(Statement statement) {
      return With(link => failed ? Std.Wrappers.Result<System.Numerics.BigInteger, _IError>.create_Failure(reason)
                                 : driver.Run(link, statement));
    }

    public Std.Wrappers._IResult<Rows_, _IError> Rows(Statement statement) {
      return With(link => failed ? Std.Wrappers.Result<Rows_, _IError>.create_Failure(reason)
                                 : driver.Rows(link, statement));
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Finish(bool keep) {
      lock (this) {
        if (link == null) { return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Error.create_Closed()); }
        var used = link;
        link = null;
        System.GC.SuppressFinalize(this);
        try {
          Command(used, keep && !failed ? "COMMIT" : "ROLLBACK");
          driver.Return(used);
          return keep && failed
            ? Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(reason)
            : Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
        } catch (System.Exception e) {
          var error = driver.Fail(e);
          // Whatever state it is in, nobody else gets this connection.
          Abandon(driver, used);
          return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(error);
        }
      }
    }

    private static void Abandon(Plus.DbDriver driver, Plus.DbLink link) {
      try { Command(link, "ROLLBACK"); } catch (System.Exception) { }
      try { link.connection.Close(); } catch (System.Exception) { }
      try { driver.Return(link); } catch (System.Exception) { }
    }

    // A transaction that the program forgot to finish: its changes are forgotten, others can go on.
    ~Transaction() {
      var used = link;
      if (used != null) {
        var owner = driver;
        System.Threading.ThreadPool.QueueUserWorkItem(_ => Abandon(owner, used));
      }
    }
  }
}
