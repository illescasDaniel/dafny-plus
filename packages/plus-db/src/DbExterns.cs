// Externs of Plus.Db (Db.dfy), over ADO.NET. What differs between databases is in a DbDriver: see
// SqliteExterns.cs, PostgresExterns.cs and MysqlExterns.cs. Every method catches all exceptions and maps them to
// Plus.Db.Error.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Db._IError;
  using Value = Plus.Sql._IValue;
  using Row = Dafny.ISequence<Plus.Sql._IValue>;
  using Statement = Dafny.ISequence<Plus.Sql._IPiece>;
  using Done = Std.Wrappers._IResult<_System._ITuple0, Plus.Db._IError>;

  // A connection in use, with the statements that were prepared on it.
  internal sealed class DbLink {
    private const int MostPrepared = 200;
    private const int LongestPrepared = 4000;
    internal readonly System.Data.Common.DbConnection connection;
    private readonly System.Collections.Generic.Dictionary<string, System.Data.Common.DbCommand> prepared;
    // For drivers that keep connections themselves.
    internal bool onlyOnce;                  // close it after use
    internal long idleSince;
    internal bool writes;                    // for drivers that let one at a time write
    internal bool own;                       // the statement that runs is one of this library: see Do
    internal bool doubtful;                  // see DbDriver.IsDoubtful
    internal bool refused;                   // the database asked whether it may, and may not: see DbDriver.Run
    internal Plus.Opening._IEffect effect;   // of the statement that runs
    internal System.Data.Common.DbTransaction transaction;   // for drivers that know more with it
    internal readonly System.Collections.Generic.HashSet<string> atServer = new System.Collections.Generic.HashSet<string>();

    // reuse: keep commands. For databases whose own library does not.
    internal DbLink(System.Data.Common.DbConnection connection, bool reuse) {
      this.connection = connection;
      prepared = reuse ? new System.Collections.Generic.Dictionary<string, System.Data.Common.DbCommand>() : null;
    }

    // patient: with no limit to how long it takes.
    internal System.Data.Common.DbCommand Command(string text, bool patient, out bool kept) {
      if (patient) {
        var slow = connection.CreateCommand();
        slow.CommandText = text;
        slow.CommandTimeout = 0;
        kept = false;
        return slow;
      }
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

    // BEGIN, COMMIT, ROLLBACK.
    internal void Do(string text, bool patient) {
      var command = Command(text, patient, out var kept);
      own = true;
      try {
        command.ExecuteNonQuery();
      } finally {
        own = false;
        if (!kept) { command.Dispose(); }
      }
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

  // Found here and not by the database.
  internal sealed class WrongStatement : System.Exception {
    internal WrongStatement(string message) : base(message) { }
  }

  internal abstract class DbDriver {
    internal abstract Plus.Sql._IDialect Dialect { get; }
    internal abstract string BeginText { get; }

    // A connection for one user at a time. patient: waits for one as long as it takes.
    internal abstract DbLink Take(bool patient);
    // The same, for a transaction, which starts here.
    internal virtual DbLink Begin(bool patient) {
      for (bool again = false; ; again = true) {
        var link = Take(patient);
        try {
          link.Do(BeginText, patient);
          return link;
        } catch (System.Exception e) {
          Return(link);
          // The connection was from before the server was started again. Nothing was done with it, so another one can do it.
          if (again || !Fail(e).is_NoConnection) { throw; }
        }
      }
    }
    // See Plus.Db.Database.Perform. Only an exception of the job itself leaves this, after its changes are forgotten.
    internal virtual Done Perform(Plus.Db.Job job) {
      DbLink link;
      try { link = Begin(false); } catch (System.Exception e) { return NotKept(e); }
      return Alone(job, link);
    }

    internal Done NotKept(System.Exception e) { return NotKept(Fail(e)); }
    protected static Done NotKept(Error e) { return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(e); }

    // In a transaction of its own, which has begun on this connection.
    protected Done Alone(Plus.Db.Job job, DbLink link) {
      var transaction = new Plus.Db.Transaction(this, link, false, false);
      bool keep = false, isOver = false;
      try {
        keep = job.Do(transaction);
        isOver = true;
      } finally {
        if (!isOver) { transaction.Finish(false); }
      }
      var done = transaction.Finish(keep);
      // A job may have finished it itself.
      return keep || (done.is_Failure && done.dtor_error.is_WrongStatement) ? done : Kept;
    }

    protected static readonly Done Kept = Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());

    internal abstract void Return(DbLink link);
    // After a transaction that went wrong and a ROLLBACK: can somebody else use this connection?
    internal abstract bool Usable(DbLink link);
    internal abstract void Close();

    // Adds the next parameter.
    internal abstract void Bind(System.Data.Common.DbCommand command, int number, Value value);

    // For a command that is new on this connection and has its parameters.
    internal virtual void Ready(DbLink link, System.Data.Common.DbCommand command) { }

    // The first guard: the words that a statement begins with (Opening.dfy). In MySQL, also whether there is more than one; the others
    // see to that themselves. What gets past it, Ended and End find, or SQLite and PostgreSQL refuse: see Opening.md.
    private bool IsSeveral(string text, Plus.Opening._IEffect effect) {
      return Dialect.is_MySql && !(effect.is_Commits && Routine.IsMatch(text))
        && (text.Contains(';') || text.Contains("/*!") || text.Contains("/*M!")) && Plus.Opening.__default.HasSecond(Interop.ToDafny(text));
    }

    // Outside of a transaction, these would begin one on a connection that somebody else gets next.
    internal void RefuseTransactions(string text, Plus.Opening._IEffect effect) {
      if (effect.is_Ends || effect.is_Marks) { throw new WrongStatement("for a transaction there are Begin, Transact and Perform"); }
      if (IsSeveral(text, effect)) { throw new WrongStatement(OnlyOne); }
    }

    // In a transaction, what was done before would be kept, or only some of it undone.
    internal void RefuseEnding(string text, Plus.Opening._IEffect effect) {
      if (effect.is_Ends || effect.is_Commits) {
        throw new WrongStatement("this statement would end the transaction and keep what was done before");
      }
      if (effect.is_Marks && text.Contains("plus_db_", System.StringComparison.OrdinalIgnoreCase)) {
        throw new WrongStatement("names that begin with plus_db_ are for savepoints of Plus.Db");
      }
      if (IsSeveral(text, effect)) { throw new WrongStatement(OnlyOne); }
    }
    // A definition that has statements inside of it, behind spaces and comments. What comes after its end, nobody sees here: IsDoubtful.
    private static readonly System.Text.RegularExpressions.Regex Routine = new System.Text.RegularExpressions.Regex(
      @"^(\s|/\*(?!M?!).*?\*/|--\s[^\n]*\n|\#[^\n]*\n)*CREATE\s+(OR\s+REPLACE\s+)?(DEFINER\s*=\s*\S+\s+)?(AGGREGATE\s+)?(PROCEDURE|FUNCTION|TRIGGER|EVENT)\b",
      System.Text.RegularExpressions.RegexOptions.IgnoreCase | System.Text.RegularExpressions.RegexOptions.CultureInvariant
      | System.Text.RegularExpressions.RegexOptions.Singleline);
    private const string OnlyOne = "one statement at a time, please: this text has several";

    // Microsoft.Data.Sqlite says nothing when a statement behind the first one fails.
    internal const string NotYours = "this statement begins or ends a transaction, which is for Plus.Db";

    internal const string EndedMessage = "a statement ended the transaction: what was done before it may have been kept";

    // The second guard: has something ended the transaction on this connection? Asked after each statement, so without a word to the server.
    internal virtual bool Ended(DbLink link) { return false; }

    // Can this statement leave a transaction behind that it does not show? Then Settle looks for one, which throws a WrongStatement when there is.
    internal virtual bool IsDoubtful(string text) { return false; }
    internal virtual void Settle(DbLink link) { }

    // COMMIT or ROLLBACK. Throws a WrongStatement when something else has ended the transaction. reason: why it failed, or null.
    internal virtual void End(DbLink link, bool keep, Error reason, bool patient) { link.Do(keep ? "COMMIT" : "ROLLBACK", patient); }

    // Without a transaction, for Migrate.
    internal virtual bool StepsOnly => false;

    // Can a statement in a transaction be cancelled, and the transaction go on?
    internal virtual bool CancelInTransaction => true;

    // Is the time for a command also the time for reading all its rows?
    internal virtual bool TimeIncludesReading => false;

    // Runs a statement; how many rows it changed, or less than 0 when that means nothing.
    internal virtual int Execute(DbLink link, System.Data.Common.DbCommand command) { return command.ExecuteNonQuery(); }

    // For a statement that gives rows and may change something. When it is true, EndWriting comes after it.
    internal virtual bool BeginWriting(DbLink link, string text, bool patient) { return false; }
    internal virtual void EndWriting() { }

    // The error for an exception that this database's own library throws, or null.
    internal abstract Error Explain(System.Exception e);

    internal Error Fail(System.Exception e) {
      var message = Interop.ToDafny(e.Message);
      if (e is WrongStatement) { return Plus.Db.Error.create_WrongStatement(message); }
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

    internal string TextOf(Statement statement, out Plus.Opening._IEffect effect) {
      var text = Plus.Sql.__default.ToText(statement, Dialect);
      effect = Plus.Opening.__default.EffectOf(text, Dialect);
      return Interop.ToNet(text);
    }

    // text: of the statement.
    private System.Data.Common.DbCommand Prepare(DbLink link, Statement statement, string text, bool patient, out bool kept) {
      // SQLite would take the text to end there, and PostgreSQL has no such character.
      if (!Dialect.is_MySql && text.Contains('\0')) { throw new WrongStatement("a statement with the character U+0000"); }
      link.refused = false;
      var command = link.Command(text, patient, out kept);
      int number = 0;
      foreach (var value in Interop.Read(Plus.Sql.__default.Arguments(statement))) { Bind(command, ++number, value); }
      Ready(link, command);
      return command;
    }

    // What a Reader works with: `reader` and `command`, which is disposed of with it unless it is kept.
    internal System.Data.Common.DbDataReader Open(
      DbLink link, Statement statement, string text, bool patient, out System.Data.Common.DbCommand command, out bool kept)
    {
      command = Prepare(link, statement, text, patient || TimeIncludesReading, out kept);
      try {
        return command.ExecuteReader();
      } catch (System.Exception) {
        if (!kept) { command.Dispose(); }
        throw;
      }
    }

    internal virtual Row ReadRow(System.Data.Common.DbDataReader reader) {
      var row = new Value[reader.FieldCount];
      for (int i = 0; i < row.Length; i++) { row[i] = Read(reader, i); }
      return Plus.Interop.Own(row);
    }

    internal Std.Wrappers._IResult<System.Numerics.BigInteger, Error> Run(
      DbLink link, Statement statement, string text, bool patient = false)
    {
      var command = Prepare(link, statement, text, patient, out var kept);
      try {
        int changed = System.Math.Max(0, Execute(link, command));
        if (link.refused) { throw new WrongStatement(NotYours); }
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Success(changed);
      } finally {
        if (!kept) { command.Dispose(); }
      }
    }

    internal Std.Wrappers._IResult<Dafny.ISequence<Row>, Error> Rows(
      DbLink link, Statement statement, string text, bool patient = false)
    {
      var command = Prepare(link, statement, text, patient, out var kept);
      bool writes = false;
      try {
        writes = BeginWriting(link, text, patient);
        var rows = new System.Collections.Generic.List<Row>();
        using (var reader = command.ExecuteReader()) {
          while (reader.Read()) { rows.Add(ReadRow(reader)); }
        }
        if (link.refused) { throw new WrongStatement(NotYours); }
        return Std.Wrappers.Result<Dafny.ISequence<Row>, Error>.create_Success(
          Plus.Interop.Own(rows.ToArray()));
      } finally {
        if (writes) { EndWriting(); }
        if (!kept) { command.Dispose(); }
      }
    }

    protected static readonly Value Null = Plus.Sql.Value.create_Null();

    private static Value Text(string text) { return Plus.Sql.Value.create_Text(Interop.ToDafny(text)); }

    protected static Value Read(System.Data.Common.DbDataReader reader, int i) {
      if (reader.IsDBNull(i)) { return Null; }
      var culture = System.Globalization.CultureInfo.InvariantCulture;
      object value;
      try {
        value = reader.GetValue(i);
      } catch (System.Exception e) when (e is System.OverflowException || e is System.FormatException) {
        // A decimal number with more than 28 digits.
        throw new System.OverflowException(Unreadable(reader, i));
      } catch (System.Exception e) when (e is System.InvalidCastException || e is System.NotSupportedException) {
        throw new System.NotSupportedException(Unreadable(reader, i));
      }
      switch (value) {
        case long n: return Plus.Sql.Value.create_Int(n);
        case int n: return Plus.Sql.Value.create_Int(n);
        case short n: return Plus.Sql.Value.create_Int(n);
        case sbyte n: return Plus.Sql.Value.create_Int(n);
        case byte n: return Plus.Sql.Value.create_Int(n);
        case ushort n: return Plus.Sql.Value.create_Int(n);
        case ulong n: return Plus.Sql.Value.create_Int(n);
        case uint n: return Plus.Sql.Value.create_Int(n);
        case bool b: return Plus.Sql.Value.create_Bool(b);
        case string s: return Text(s);
        case char c: return Text(c.ToString());
        case byte[] bytes: return Plus.Sql.Value.create_Blob(Interop.Own(bytes));
        case decimal d: return Number(d.ToString(culture));
        // The shortest text that is read back as the same number.
        case double d when double.IsFinite(d): return Number(d.ToString("R", culture));
        case float f when float.IsFinite(f): return Number(f.ToString("R", culture));
        case System.Guid id: return Text(id.ToString());
        case System.DateTime t: return Text(TimeText(t, reader.GetDataTypeName(i)));
        case System.DateTimeOffset t when reader.GetDataTypeName(i) == "time with time zone":
          return Text(t.ToString("HH:mm:ss.FFFFFFFzzz", culture));
        case System.DateTimeOffset t: return Text(t.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'", culture));
        case System.DateOnly d: return Text(d.ToString("yyyy-MM-dd", culture));
        case System.TimeOnly t: return Text(t.ToString("HH:mm:ss.FFFFFFF", culture));
        case System.TimeSpan t: {
          var text = t.ToString("c", culture);   // "01:02:03", "1.02:03:04.5000000"
          return Text(text.LastIndexOf('.') > text.LastIndexOf(':') ? text.TrimEnd('0') : text);
        }
        default: throw new System.NotSupportedException(Unreadable(reader, i));
      }
    }

    private static string Unreadable(System.Data.Common.DbDataReader reader, int i) {
      return "this value of type " + reader.GetDataTypeName(i) + " cannot be read: convert column "
        + reader.GetName(i) + " to text in the statement";
    }

    private static string TimeText(System.DateTime t, string type) {
      var culture = System.Globalization.CultureInfo.InvariantCulture;
      if (type.Equals("date", System.StringComparison.OrdinalIgnoreCase)) { return t.ToString("yyyy-MM-dd", culture); }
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

    // For Bind: the number as a .NET decimal, if it is one: at most 96 bits, and 28 digits after the point.
    internal static decimal? Exactly(System.Numerics.BigInteger mantissa, System.Numerics.BigInteger exponent) {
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

    private Std.Wrappers._IResult<R, _IError> Alone<R>(
      Statement statement, System.Func<Plus.DbLink, string, Std.Wrappers._IResult<R, _IError>> work)
    {
      if (driver == null) { return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Closed()); }
      try {
        var text = driver.TextOf(statement, out var effect);
        driver.RefuseTransactions(text, effect);
        var link = driver.Take(false);
        link.effect = effect;
        link.doubtful = driver.IsDoubtful(text);
        try {
          var done = work(link, text);
          driver.Settle(link);
          return done;
        } finally {
          driver.Return(link);
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<R, _IError>.create_Failure(driver.Fail(e));
      }
    }

    public Std.Wrappers._IResult<System.Numerics.BigInteger, _IError> Run(Statement statement) {
      return Alone(statement, (link, text) => driver.Run(link, statement, text));
    }

    public Std.Wrappers._IResult<Rows_, _IError> Rows(Statement statement) {
      return Alone(statement, (link, text) => driver.Rows(link, statement, text));
    }

    public Std.Wrappers._IResult<Reader, _IError> Open(Statement statement) {
      if (driver == null) { return Std.Wrappers.Result<Reader, _IError>.create_Failure(Error.create_Closed()); }
      try {
        var text = driver.TextOf(statement, out var effect);
        driver.RefuseTransactions(text, effect);
        var link = driver.Take(false);
        link.effect = effect;
        link.doubtful = driver.IsDoubtful(text);
        try {
          return Std.Wrappers.Result<Reader, _IError>.create_Success(new Reader(driver, link, statement, text, false, null));
        } catch (System.Exception) {
          driver.Return(link);
          throw;
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Reader, _IError>.create_Failure(driver.Fail(e));
      }
    }

    public Std.Wrappers._IResult<Transaction, _IError> Begin(bool patient) { return Begin(patient, false); }

    public Std.Wrappers._IResult<Transaction, _IError> Connect() { return Begin(true, driver != null && driver.StepsOnly); }

    private Std.Wrappers._IResult<Transaction, _IError> Begin(bool patient, bool steps) {
      if (driver == null) { return Std.Wrappers.Result<Transaction, _IError>.create_Failure(Error.create_Closed()); }
      try {
        var link = steps ? driver.Take(patient) : driver.Begin(patient);
        return Std.Wrappers.Result<Transaction, _IError>.create_Success(new Transaction(driver, link, patient, steps));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Transaction, _IError>.create_Failure(driver.Fail(e));
      }
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Perform(Job job) {
      if (driver == null) { return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Error.create_Closed()); }
      return driver.Perform(job);
    }

    public void Close() {
      try { driver?.Close(); } catch (System.Exception) { }
    }
  }

  public partial class Transaction : Session {
    private Plus.DbDriver driver;
    private Plus.DbLink link;     // null when it is finished
    private bool patient;
    private bool steps;           // only a connection, not a transaction
    private bool failed;          // a statement failed: nothing can be kept
    private _IError reason;
    private bool ended;           // by a statement that got past the guards: something may have been kept
    private bool shared;          // with others, on the same connection: see End
    private Reader reader;        // the one that is open

    // Connections of transactions and readers. When the program forgets those, their finalizers need everything
    // that belongs to the connection, so it must not be cleaned up at the same time.
    internal static readonly System.Collections.Concurrent.ConcurrentDictionary<Plus.DbLink, object> Lent =
      new System.Collections.Concurrent.ConcurrentDictionary<Plus.DbLink, object>();

    public Transaction() { }   // for `new Transaction` in a program: it is finished

    internal Transaction(Plus.DbDriver driver, Plus.DbLink link, bool patient, bool steps) {
      this.driver = driver;
      this.link = link;
      this.patient = patient;
      this.steps = steps;
      Lent[link] = driver;
    }

    // One of several on this connection, for a driver that begins and finishes it. It needs an End.
    internal static Transaction Part(Plus.DbDriver driver, Plus.DbLink link) {
      var part = new Transaction { driver = driver, link = link, shared = true };
      System.GC.SuppressFinalize(part);
      return part;
    }

    // Was there no mistake? Nobody can use it any more.
    internal bool End() {
      lock (this) {
        reader?.Close();
        link = null;
        return !failed;
      }
    }

    // What went wrong, if anything did.
    internal _IError Reason => reason;

    public Plus.Sql._IDialect Dialect() {
      return driver == null ? Plus.Sql.Dialect.create_Sqlite() : driver.Dialect;
    }

    private Std.Wrappers._IResult<R, _IError> With<R>(
      System.Func<Plus.DbLink, Std.Wrappers._IResult<R, _IError>> work)
    {
      lock (this) {
        if (link == null) { return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Closed()); }
        if (failed) { return Std.Wrappers.Result<R, _IError>.create_Failure(reason); }
        if (reader != null) {
          return Std.Wrappers.Result<R, _IError>.create_Failure(Error.create_Other(Plus.Interop.ToDafny(
            "a cursor of this transaction is open: read it to its end, or close it")));
        }
        try {
          var done = work(link);
          if (!steps && driver.Ended(link)) {
            ended = true;
            throw new Plus.WrongStatement(Plus.DbDriver.EndedMessage);
          }
          return done;
        } catch (System.Exception e) {   // not asked here: a full disk ends a transaction too, and is what there is to say
          return Std.Wrappers.Result<R, _IError>.create_Failure(Failed(driver.Fail(e)));
        }
      }
    }

    // PostgreSQL accepts no more statements then. The same for every database.
    internal _IError Failed(_IError error) {
      if (!failed) { failed = true; reason = error; }
      return error;
    }

    internal void ReaderIsClosed() { reader = null; }

    // A mistake of the program, which the database would not report: what was done would be kept.
    private Std.Wrappers._IResult<R, _IError> Checked<R>(
      Statement statement, System.Func<Plus.DbLink, string, Std.Wrappers._IResult<R, _IError>> work)
    {
      return With(link => {
        var text = driver.TextOf(statement, out var effect);
        if (!steps) { driver.RefuseEnding(text, effect); }
        if (driver.IsDoubtful(text)) { link.doubtful = true; }
        link.effect = effect;
        return work(link, text);
      });
    }

    public Std.Wrappers._IResult<System.Numerics.BigInteger, _IError> Run(Statement statement) {
      return Checked(statement, (link, text) => driver.Run(link, statement, text, patient));
    }

    public Std.Wrappers._IResult<Rows_, _IError> Rows(Statement statement) {
      return Checked(statement, (link, text) => driver.Rows(link, statement, text, patient));
    }

    public Std.Wrappers._IResult<Reader, _IError> Open(Statement statement) {
      return Checked(statement, (link, text) => {
        reader = new Reader(driver, link, statement, text, patient, this);
        return Std.Wrappers.Result<Reader, _IError>.create_Success(reader);
      });
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Finish(bool keep) {
      lock (this) {
        if (link == null || shared) { return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Error.create_Closed()); }
        reader?.Close();
        var used = link;
        link = null;
        System.GC.SuppressFinalize(this);
        Lent.TryRemove(used, out _);
        try {
          if (!failed && !steps && driver.Ended(used)) { ended = true; }
          if (ended) { throw new Plus.WrongStatement(Plus.DbDriver.EndedMessage); }
          if (steps) { used.Do(keep && !failed ? "COMMIT" : "ROLLBACK", patient); } else { driver.End(used, keep && !failed, failed ? reason : null, patient); }
          driver.Return(used);
          return keep && failed
            ? Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(reason)
            : Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
        } catch (System.Exception e) {
          var error = driver.Fail(e);
          Abandon(driver, used);
          return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(error);
        }
      }
    }

    private static void Abandon(Plus.DbDriver driver, Plus.DbLink link) {
      try { link.Do("ROLLBACK", false); } catch (System.Exception) { }
      try { if (!driver.Usable(link)) { link.connection.Close(); } } catch (System.Exception) { }
      try { driver.Return(link); } catch (System.Exception) { }
    }

    // A transaction that the program forgot to finish: when the memory is cleaned up, some time later, its
    // changes are forgotten and others can go on.
    ~Transaction() {
      var used = link;
      if (used != null) {
        var owner = driver;
        var open = reader;
        System.Threading.ThreadPool.QueueUserWorkItem(_ => {
          try { open?.Close(); } catch (System.Exception) { }
          Abandon(owner, used);
          Lent.TryRemove(used, out object _);
        });
      }
    }
  }

  // The rows of a running statement: on a connection of its own, or on that of a transaction.
  public partial class Reader {
    private readonly Plus.DbDriver driver;
    private readonly Plus.DbLink link;
    private readonly Transaction transaction;   // null: the connection is only for this
    private readonly System.Data.Common.DbCommand command;
    private readonly bool kept;
    private System.Data.Common.DbDataReader rows;   // null: at the end, closed or failed
    private _IError reason;                         // why there are no more rows; null at the end
    private readonly object gate;

    public Reader() {   // for `new Reader` in a program
      gate = this;
      reason = Error.create_Closed();
    }

    internal Reader(Plus.DbDriver driver, Plus.DbLink link, Statement statement, string text, bool patient, Transaction transaction) {
      gate = transaction != null ? transaction : this;
      this.driver = driver;
      this.link = link;
      this.transaction = transaction;
      rows = driver.Open(link, statement, text, patient, out command, out kept);
      if (transaction == null) { Transaction.Lent[link] = (driver, command, rows); }
    }

    public Std.Wrappers._IResult<Rows_, _IError> Take(System.Numerics.BigInteger most) {
      lock (gate) {
        if (reason != null) { return Std.Wrappers.Result<Rows_, _IError>.create_Failure(reason); }
        var some = new System.Collections.Generic.List<Dafny.ISequence<Plus.Sql._IValue>>();
        try {
          while (rows != null && some.Count < most) {
            if (rows.Read()) { some.Add(driver.ReadRow(rows)); } else { Release(true); }
          }
        } catch (System.Exception e) {
          reason = driver.Fail(e);
          transaction?.Failed(reason);
          Release(false);
          return Std.Wrappers.Result<Rows_, _IError>.create_Failure(reason);
        }
        return Std.Wrappers.Result<Rows_, _IError>.create_Success(
          Plus.Interop.Own(some.ToArray()));
      }
    }

    public void Close() {
      lock (gate) {
        if (reason == null) { reason = Error.create_Closed(); }
        Release(false);
      }
    }

    // Gives the connection back, once.
    private void Release(bool atEnd) {
      var open = rows;
      if (open == null) { return; }
      rows = null;
      if (transaction == null) { System.GC.SuppressFinalize(this); }
      // Without this, the libraries of the databases read all the rest first.
      if (!atEnd && (transaction == null || driver.CancelInTransaction)) {
        try { command.Cancel(); } catch (System.Exception) { }
      }
      try { open.Dispose(); } catch (System.Exception) { }
      try { if (!kept) { command.Dispose(); } } catch (System.Exception) { }
      if (transaction != null) {
        transaction.ReaderIsClosed();
      } else {
        Transaction.Lent.TryRemove(link, out _);
        try { driver.Return(link); } catch (System.Exception) { }
      }
    }

    // A reader that the program forgot. Those of a transaction are closed with it.
    ~Reader() {
      if (rows != null && transaction == null) { System.Threading.ThreadPool.QueueUserWorkItem(_ => Close()); }
    }
  }
}
