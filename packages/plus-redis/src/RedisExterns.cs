// Externs of Plus.Redis (Redis.dfy): the protocol of Redis (RESP 2) over the connections of Plus.Tcp. A connection belongs to one call at a time and goes back to a pool after it, so
// there are as many as there are threads that ask at the same moment.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Error = Plus.Redis.Error;
  using IError = Plus.Redis._IError;
  using Reply = Plus.Redis.Reply;
  using IReply = Plus.Redis._IReply;
  using System.Collections.Generic;

  // A failure with the words for it.
  internal sealed class RedisFailure : System.Exception {
    public readonly IError error;
    public RedisFailure(IError error) { this.error = error; }
  }

  // What the server says instead of a result. The connection is as good as before.
  internal sealed class RedisProblem {
    public readonly string text;
    public RedisProblem(string text) { this.text = text; }
  }

  // Where the server is, and who is asking.
  internal sealed class RedisPlace {
    public string host, user, password, authority;
    public int port, database;
    public bool encrypted;
    public const int Time = 5000;

    // redis://user:password@host:port/database?sslrootcert=file, with rediss:// for TLS
    public static RedisPlace Of(string address) {
      var url = new System.Uri(address);
      if ((url.Scheme != "redis" && url.Scheme != "rediss") || url.Host == "" || url.Fragment != "") { throw new System.FormatException(); }
      var place = new RedisPlace { host = url.Host.Trim('[', ']'), port = url.Port > 0 ? url.Port : 6379, encrypted = url.Scheme == "rediss" };
      var user = url.UserInfo.Split(':', 2);
      if (user[0] != "") { place.user = System.Uri.UnescapeDataString(user[0]); }
      if (user.Length > 1) { place.password = System.Uri.UnescapeDataString(user[1]); }
      if (place.user != null && place.password == null) { throw new System.FormatException(); }
      var number = url.AbsolutePath.Trim('/');
      if (number != "") { place.database = int.Parse(number, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture); }
      if (url.Query != "") {
        const string name = "?sslrootcert=";
        if (!url.Query.StartsWith(name) || !place.encrypted) { throw new System.FormatException(); }
        place.authority = System.Uri.UnescapeDataString(url.Query.Substring(name.Length));
      }
      return place;
    }

    // In at most so many milliseconds, and never more than 5 s for each of its steps.
    public RedisWire Connect(int milliseconds) {
      int time = milliseconds == 0 ? Time : System.Math.Min(milliseconds, Time);
      var r = TcpExterns.Connect(Interop.ToDafny(host), port, encrypted, authority != null, Interop.ToDafny(authority ?? ""), time);
      if (r.is_Failure) { throw new RedisFailure(Error.create_NoConnection(Plus.Tcp.__default.Describe(r.dtor_error))); }
      var wire = new RedisWire(r.dtor_value);
      try {
        if (password != null) {
          wire.Write(user != null ? new[] { "AUTH", user, password } : new[] { "AUTH", password });
          if (wire.Ask(time) is RedisProblem problem) { throw new RedisFailure(NotIn(problem)); }
        }
        if (database != 0) { Check(wire, time, "SELECT", database.ToString(System.Globalization.CultureInfo.InvariantCulture)); }
        return wire;
      } catch (System.Exception) { wire.Close(); throw; }
    }

    // What does not know AUTH may say it back, with the password in it.
    private static IError NotIn(RedisProblem problem) {
      foreach (var known in new[] { "WRONGPASS ", "NOAUTH ", "NOPERM ", "DENIED ", "LOADING ", "ERR AUTH ", "ERR invalid password", "ERR Client sent AUTH", "ERR max number of clients" }) {
        if (problem.text.StartsWith(known, System.StringComparison.Ordinal)) { return RedisExterns.Meaning(problem); }
      }
      return Error.create_NotAllowed(Interop.ToDafny("the server does not take the name and the password"));
    }

    public static void Check(RedisWire wire, int time, params string[] command) {
      wire.Write(command);
      if (wire.Ask(time) is RedisProblem problem) { throw new RedisFailure(RedisExterns.Meaning(problem)); }
    }
  }

  // One connection. After an exception it cannot be used any more.
  internal sealed class RedisWire {
    private readonly Plus.Tcp.Connection connection;
    private readonly System.IO.Stream stream;
    private readonly byte[] input = new byte[16384];
    private int from, until;                  // what has come and was not read yet
    private byte[] output = new byte[1024];
    private int length;                       // what is still to be sent
    private int time = -2;                    // what the connection waits for one read
    private long end = long.MaxValue;         // when the whole answer has to be here
    private int room;                         // what the answer may still take
    private System.Threading.Tasks.Task<int> coming;   // for Comes: into `input`

    // More than a server gives for one value (512 MB); what sends more is no server of ours.
    private const int Most = 1 << 30;

    public RedisWire(Plus.Tcp.Connection connection) { this.connection = connection; stream = connection.Inner; }

    public void Close() { connection.Close(); }

    // Between two calls nothing comes, except the end.
    public bool IsAlive() { return from == until && !connection.Socket.Poll(0, System.Net.Sockets.SelectMode.SelectRead); }

    // Whether there is something to read before the time is up. Not by asking the socket: with TLS, what has come may be in the stream already.
    public bool Comes(int milliseconds) {
      if (HasMore) { return true; }
      coming ??= stream.ReadAsync(input, 0, input.Length);
      if (System.Threading.Tasks.Task.WaitAny(new System.Threading.Tasks.Task[] { coming }, milliseconds) < 0) { return false; }
      int count = coming.GetAwaiter().GetResult();
      coming = null;
      from = 0;
      until = count;
      if (count <= 0) { until = 0; throw Ended(); }
      return true;
    }

    public void KeepAlive() {
      connection.Socket.SetSocketOption(System.Net.Sockets.SocketOptionLevel.Socket, System.Net.Sockets.SocketOptionName.KeepAlive, true);
      connection.Socket.SetSocketOption(System.Net.Sockets.SocketOptionLevel.Tcp, System.Net.Sockets.SocketOptionName.TcpKeepAliveTime, 30);
      connection.Socket.SetSocketOption(System.Net.Sockets.SocketOptionLevel.Tcp, System.Net.Sockets.SocketOptionName.TcpKeepAliveInterval, 10);
    }

    // ---- a command: how many parts, and each with its length, so nothing in it can end it

    private void Append(System.ReadOnlySpan<byte> bytes) {
      if (length > 0 && length + bytes.Length > 65536) { Send(); }
      if (bytes.Length > 65536) { stream.Write(bytes); return; }
      if (length + bytes.Length > output.Length) { System.Array.Resize(ref output, System.Math.Max(2 * output.Length, length + bytes.Length)); }
      bytes.CopyTo(System.MemoryExtensions.AsSpan(output, length));
      length += bytes.Length;
    }

    private void Head(byte kind, int n) {
      System.Span<byte> line = stackalloc byte[16];
      line[0] = kind;
      System.Buffers.Text.Utf8Formatter.TryFormat(n, line.Slice(1), out int digits);
      line[digits + 1] = 13; line[digits + 2] = 10;
      Append(line.Slice(0, digits + 3));
    }

    private void Part(System.ReadOnlySpan<byte> bytes) { Head((byte)'$', bytes.Length); Append(bytes); Append("\r\n"u8); }

    public void Write(params string[] command) {
      Head((byte)'*', command.Length);
      foreach (var part in command) { Part(Interop.LenientUtf8.GetBytes(part)); }
    }

    public void Write(DString[] command) {
      Head((byte)'*', command.Length);
      foreach (var part in command) { Part(Utf8Writer.Bytes(part)); }
    }

    public void Write(string name, byte[] key, byte[] value, string option, string number, string other) {
      Head((byte)'*', 2 + (value == null ? 0 : 1) + (option == null ? 0 : 1) + (number == null ? 0 : 1) + (other == null ? 0 : 1));
      Part(Interop.LenientUtf8.GetBytes(name));
      Part(key);
      if (value != null) { Part(value); }
      foreach (var part in new[] { option, number, other }) { if (part != null) { Part(Interop.LenientUtf8.GetBytes(part)); } }
    }

    private void Send() { stream.Write(output, 0, length); length = 0; if (output.Length > 65536) { output = new byte[1024]; } }

    // ---- an answer: null, long, byte[], object[] or RedisProblem

    // From now on there are so many milliseconds for all that is read, and for ever with 0.
    public void Within(int milliseconds) {
      end = milliseconds == 0 ? long.MaxValue : System.Environment.TickCount64 + milliseconds;
      Wait(milliseconds);
    }

    private void Wait(int milliseconds) {
      if (milliseconds == time) { return; }
      stream.ReadTimeout = milliseconds == 0 ? -1 : milliseconds;
      time = milliseconds;
    }

    // Before each read. The time of the connection is only changed when that makes a difference, as it is a call of the system.
    private void WaitForRest() {
      if (end == long.MaxValue) { return; }
      long left = end - System.Environment.TickCount64;
      if (left <= 0) { throw new RedisFailure(Error.create_Timeout(Interop.ToDafny("no answer in time"))); }
      if (left < time - time / 8) { Wait((int)left); }
    }

    public object Ask(int milliseconds) { Within(milliseconds); Send(); return Answer(); }

    public object Answer() { room = Most; return Read(0); }

    // Another one, with as much time again.
    public object Next(int milliseconds) { Within(milliseconds); return Answer(); }

    private void Take(long size) {
      if (size > room) { throw new RedisFailure(Error.create_Other(Interop.ToDafny("an answer of more than 1 GB"))); }
      room -= (int)size;
    }

    public bool HasMore => from < until;

    private static RedisFailure Ended() { return new RedisFailure(Error.create_NoConnection(Interop.ToDafny("the server has ended the connection"))); }

    private void Fill() {
      WaitForRest();
      from = until = 0;
      until = stream.Read(input, 0, input.Length);
      if (until <= 0) { until = 0; throw Ended(); }
    }

    private static RedisFailure Nonsense() { return new RedisFailure(Error.create_Other(Interop.ToDafny("what answers there does not speak the protocol of Redis"))); }

    // Up to the end of the line, which is not part of it.
    private System.ReadOnlySpan<byte> Line() {
      byte[] front = null;
      while (true) {
        int at = from < until ? System.Array.IndexOf(input, (byte)10, from, until - from) : -1;
        var some = new System.ReadOnlySpan<byte>(input, from, (at < 0 ? until : at) - from);
        if (at >= 0 && front == null) { from = at + 1; return Ended(some); }
        if (some.Length > 0) {
          int before = front == null ? 0 : front.Length;
          if (before > 65536) { throw Nonsense(); }
          System.Array.Resize(ref front, before + some.Length);
          some.CopyTo(System.MemoryExtensions.AsSpan(front, before));
        }
        if (at >= 0) { from = at + 1; return Ended(front); }
        Fill();
      }
    }

    private static System.ReadOnlySpan<byte> Ended(System.ReadOnlySpan<byte> line) {
      if (line.Length == 0 || line[line.Length - 1] != 13) { throw Nonsense(); }
      return line.Slice(0, line.Length - 1);
    }

    private long Number() {
      var line = Line();
      if (!System.Buffers.Text.Utf8Parser.TryParse(line, out long n, out int used) || used != line.Length) { throw Nonsense(); }
      return n;
    }

    private static readonly byte[] Ok = "OK"u8.ToArray();

    private object Read(int depth) {
      if (from == until) { Fill(); }
      Take(64);   // what a value takes here, even an empty one
      switch (input[from++]) {
        case (byte)'+': {
          var line = Line();
          return System.MemoryExtensions.SequenceEqual(line, Ok) ? Ok : line.ToArray();
        }
        case (byte)'-': return new RedisProblem(Interop.LenientUtf8.GetString(Line()));
        case (byte)':': return Number();
        case (byte)'$': {
          long n = Number();
          if (n == -1) { return null; }
          if (n < 0) { throw Nonsense(); }
          Take(n);
          return Bytes((int)n);
        }
        case (byte)'*': {
          long n = Number();
          if (n == -1) { return null; }
          if (n < 0 || depth > 100) { throw Nonsense(); }
          Take(8 * System.Math.Min(n, Most));
          // Room is made as they come.
          var items = new List<object>((int)System.Math.Min(n, 1024));
          for (long i = 0; i < n; i++) { items.Add(Read(depth + 1)); }
          return items.ToArray();
        }
        default: throw Nonsense();
      }
    }

    private byte[] Bytes(int n) {
      var bytes = new byte[System.Math.Min(n, 1 << 20)];
      int done = 0;
      while (done < n) {
        if (done == bytes.Length) { System.Array.Resize(ref bytes, (int)System.Math.Min(n, 2L * bytes.Length)); }
        if (from == until && bytes.Length - done >= input.Length) {
          WaitForRest();
          int some = stream.Read(bytes, done, bytes.Length - done);
          if (some <= 0) { Fill(); }
          done += some;
          continue;
        }
        if (from == until) { Fill(); }
        int count = System.Math.Min(until - from, bytes.Length - done);
        System.Buffer.BlockCopy(input, from, bytes, done, count);
        from += count;
        done += count;
      }
      if (Line().Length != 0) { throw Nonsense(); }
      return bytes;
    }
  }

  public static class RedisExterns {
    public static Std.Wrappers._IResult<Plus.Redis.Database, IError> Open(DString address) {
      RedisPlace place;
      try { place = RedisPlace.Of(Interop.ToNet(address)); }
      catch (System.Exception) {
        // Not the address: it may have the password.
        return Std.Wrappers.Result<Plus.Redis.Database, IError>.create_Failure(Error.create_NoConnection(Interop.ToDafny("the address of the server is not like redis://user:password@host:6379/0")));
      }
      var db = new Plus.Redis.Database { place = place };
      var r = db.With<bool>(RedisPlace.Time, wire => { RedisPlace.Check(wire, RedisPlace.Time, "PING"); return true; });
      if (r.is_Success) { return Std.Wrappers.Result<Plus.Redis.Database, IError>.create_Success(db); }
      db.Close();
      return Std.Wrappers.Result<Plus.Redis.Database, IError>.create_Failure(r.dtor_error);
    }

    internal static IError Fail(System.Exception e) {
      if (e is RedisFailure failure) { return failure.error; }
      var error = TcpExterns.ErrorOf(e);
      return error.is_Timeout ? Error.create_Timeout(Interop.ToDafny("no answer in time")) : Error.create_NoConnection(Plus.Tcp.__default.Describe(error));
    }

    internal static IError Meaning(RedisProblem problem) {
      var message = Interop.ToDafny(problem.text);
      switch (problem.text.Split(' ', 2)[0]) {
        case "NOAUTH": case "WRONGPASS": case "NOPERM": case "DENIED": return Error.create_NotAllowed(message);
        case "OOM": return Error.create_Full(message);
        case "LOADING": case "READONLY": case "MASTERDOWN": case "CLUSTERDOWN": case "TRYAGAIN": case "BUSY": case "MISCONF": case "NOREPLICAS": return Error.create_NoConnection(message);
        default:
          return problem.text.Contains("invalid password") ? Error.create_NotAllowed(message)
            : problem.text.StartsWith("ERR max number of clients") ? Error.create_NoConnection(message) : Error.create_WrongCommand(message);
      }
    }

    // ---- values

    internal static byte[] Bytes(DString text) { return Utf8Writer.Bytes(text); }

    // The first problem in an answer is the failure of it all.
    internal static IReply ToReply(object answer) {
      switch (answer) {
        case null: return Reply.create_Nothing();
        case long n: return Reply.create_Number(n);
        case byte[] bytes: return Reply.create_Text(Interop.ToText(bytes));
        case object[] items: return Reply.create_List(Interop.Own(System.Array.ConvertAll(items, ToReply)));
        default: throw new RedisFailure(Meaning((RedisProblem)answer));
      }
    }

    private static readonly HashSet<string> NotForOne = new HashSet<string>(System.StringComparer.OrdinalIgnoreCase) {
      "SUBSCRIBE", "PSUBSCRIBE", "SSUBSCRIBE", "UNSUBSCRIBE", "PUNSUBSCRIBE", "SUNSUBSCRIBE", "MULTI", "EXEC", "DISCARD", "WATCH", "UNWATCH", "SELECT", "AUTH", "HELLO", "MONITOR", "QUIT", "RESET",
      "SYNC", "PSYNC", "ASKING", "READONLY", "READWRITE" };

    // A command that would change the connection for whoever gets it next is refused.
    internal static DString[] Command(Dafny.ISequence<DString> command) {
      var parts = Interop.Read(command);
      var name = Interop.ToNet(parts[0]);
      var second = parts.Length > 1 ? Interop.ToNet(parts[1]).ToUpperInvariant() : "";
      if (NotForOne.Contains(name)
          || (name.Equals("CLIENT", System.StringComparison.OrdinalIgnoreCase) && second is not ("ID" or "INFO" or "LIST" or "GETNAME" or "KILL" or "PAUSE" or "UNPAUSE" or "UNBLOCK" or "HELP"))
          || (name.Equals("SCRIPT", System.StringComparison.OrdinalIgnoreCase) && second == "DEBUG")) {
        throw new RedisRefusal((name + " " + second).Trim() + " would change the connection for others");
      }
      return parts;
    }
  }

  // Nothing was sent.
  internal sealed class RedisRefusal : System.Exception { public RedisRefusal(string message) : base(message) { } }
}

namespace Plus.Redis {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using Externs = Plus.RedisExterns;
  using Nothing_ = _System._ITuple0;
  using Number_ = System.Numerics.BigInteger;
  using Seconds = Std.Wrappers._IOption<System.Numerics.BigInteger>;

  public partial class Database {
    internal Plus.RedisPlace place;       // null for `new Database` in a program
    private readonly System.Collections.Generic.Stack<Plus.RedisWire> free = new System.Collections.Generic.Stack<Plus.RedisWire>();
    private bool isClosed;
    private const int MostFree = 64;

    internal Plus.RedisWire Take(int milliseconds) {
      while (true) {
        Plus.RedisWire wire = null;
        lock (free) {
          if (isClosed || place == null) { throw new Plus.RedisFailure(Error.create_Closed()); }
          if (free.Count > 0) { wire = free.Pop(); }
        }
        if (wire == null) { return place.Connect(milliseconds); }
        // One that the server has ended meanwhile, because it was idle or began anew.
        if (wire.IsAlive()) { return wire; }
        wire.Close();
      }
    }

    private void Give(Plus.RedisWire wire) {
      lock (free) { if (!isClosed && free.Count < MostFree) { free.Push(wire); return; } }
      wire.Close();
    }

    internal Std.Wrappers._IResult<R, _IError> With<R>(int time, System.Func<Plus.RedisWire, R> work) {
      Plus.RedisWire wire = null;
      try {
        wire = Take(time);
        var r = work(wire);
        Give(wire);
        return Std.Wrappers.Result<R, _IError>.create_Success(r);
      } catch (System.Exception e) {
        wire?.Close();
        return Std.Wrappers.Result<R, _IError>.create_Failure(Externs.Fail(e));
      }
    }

    // One command and its answer. `write` puts the command on the wire, `read` makes a value of the answer: null, long, byte[] or object[].
    private Std.Wrappers._IResult<R, _IError> Ask<R>(System.Action<Plus.RedisWire> write, System.Func<object, R> read, int time = Plus.RedisPlace.Time) {
      Plus.RedisWire wire = null;
      object answer;
      try {
        wire = Take(time);
        write(wire);
        answer = wire.Ask(time);
      } catch (System.Exception e) {
        wire?.Close();
        return Std.Wrappers.Result<R, _IError>.create_Failure(Externs.Fail(e));
      }
      Give(wire);
      if (answer is Plus.RedisProblem problem) { return Std.Wrappers.Result<R, _IError>.create_Failure(Externs.Meaning(problem)); }
      try { return Std.Wrappers.Result<R, _IError>.create_Success(read(answer)); }
      catch (System.Exception e) { return Std.Wrappers.Result<R, _IError>.create_Failure(e is Plus.RedisFailure ? Externs.Fail(e) : Error.create_Other(Plus.Interop.ToDafny("the server answers something else than expected"))); }
    }

    private static string Text(Number_ n) { return n.ToString(System.Globalization.CultureInfo.InvariantCulture); }
    // 100 years are for ever.
    private static string Text(Seconds seconds) { return seconds.is_Some ? Text(Number_.Min(seconds.dtor_value, 3_155_760_000)) : null; }

    private static Std.Wrappers._IOption<DString> Text(object answer) {
      return answer == null ? Std.Wrappers.Option<DString>.create_None() : Std.Wrappers.Option<DString>.create_Some(Plus.Interop.ToText((byte[])answer));
    }
    private static bool IsOne(object answer) { return (long)answer == 1; }
    private static Number_ Whole(object answer) { return (long)answer; }
    private static Number_ Count(object answer) { return (long)answer >= 0 ? (long)answer : throw new System.FormatException(); }   // a nat

    public Std.Wrappers._IResult<Std.Wrappers._IOption<DString>, _IError> Get(DString key) { return Ask(wire => wire.Write("GET", Externs.Bytes(key), null, null, null, null), Text); }

    public Std.Wrappers._IResult<Std.Wrappers._IOption<Dafny.ISequence<byte>>, _IError> GetBytes(DString key) {
      return Ask(wire => wire.Write("GET", Externs.Bytes(key), null, null, null, null),
        answer => answer == null ? Std.Wrappers.Option<Dafny.ISequence<byte>>.create_None() : Std.Wrappers.Option<Dafny.ISequence<byte>>.create_Some(Plus.Interop.Own((byte[])answer)));
    }

    private static DString[] Named(string name, Dafny.ISequence<DString> keys) {
      var parts = new DString[keys.Count + 1];
      parts[0] = Plus.Interop.ToDafny(name);
      Plus.Interop.Read(keys).CopyTo(parts, 1);
      return parts;
    }

    public Std.Wrappers._IResult<Dafny.ISequence<Std.Wrappers._IOption<DString>>, _IError> GetAll(Dafny.ISequence<DString> keys) {
      if (keys.Count == 0) { return Std.Wrappers.Result<Dafny.ISequence<Std.Wrappers._IOption<DString>>, _IError>.create_Success(Plus.Interop.Own(new Std.Wrappers._IOption<DString>[0])); }
      return Ask(wire => wire.Write(Named("MGET", keys)), answer => {
        var items = (object[])answer;
        if (items.Length != keys.Count) { throw new System.FormatException(); }
        return Plus.Interop.Own(System.Array.ConvertAll(items, Text));
      });
    }

    private Std.Wrappers._IResult<R, _IError> Put<R>(DString key, byte[] value, Seconds seconds, string other, System.Func<object, R> read) {
      return Ask(wire => wire.Write("SET", Externs.Bytes(key), value, seconds.is_Some ? "EX" : null, Text(seconds), other), read);
    }
    public Std.Wrappers._IResult<Nothing_, _IError> Set(DString key, DString value, Seconds seconds) { return Put(key, Externs.Bytes(value), seconds, null, _ => _System.Tuple0.create()); }
    public Std.Wrappers._IResult<Nothing_, _IError> SetBytes(DString key, Dafny.ISequence<byte> value, Seconds seconds) { return Put(key, Plus.Interop.Read(value), seconds, null, _ => _System.Tuple0.create()); }
    public Std.Wrappers._IResult<bool, _IError> SetNew(DString key, DString value, Seconds seconds) { return Put(key, Externs.Bytes(value), seconds, "NX", answer => answer != null); }

    public Std.Wrappers._IResult<Number_, _IError> Delete(Dafny.ISequence<DString> keys) {
      if (keys.Count == 0) { return Std.Wrappers.Result<Number_, _IError>.create_Success(0); }
      return Ask(wire => wire.Write(Named("DEL", keys)), Count);
    }
    public Std.Wrappers._IResult<bool, _IError> Exists(DString key) { return Ask(wire => wire.Write("EXISTS", Externs.Bytes(key), null, null, null, null), IsOne); }
    public Std.Wrappers._IResult<bool, _IError> Expire(DString key, Number_ seconds) {
      return Ask(wire => wire.Write("EXPIRE", Externs.Bytes(key), null, Text(Std.Wrappers.Option<Number_>.create_Some(seconds)), null, null), IsOne);
    }

    private const string Counting = "local n = redis.call('INCRBY', KEYS[1], ARGV[1]) if redis.call('PTTL', KEYS[1]) < 0 then redis.call('EXPIRE', KEYS[1], ARGV[2]) end return n";
    public Std.Wrappers._IResult<Number_, _IError> Increase(DString key, Number_ by, Seconds seconds) {
      return Ask(wire => {
        if (seconds.is_None) { wire.Write("INCRBY", Externs.Bytes(key), null, Text(by), null, null); }
        else { wire.Write(new[] { Plus.Interop.ToDafny("EVAL"), Plus.Interop.ToDafny(Counting), Plus.Interop.ToDafny("1"), key, Plus.Interop.ToDafny(Text(by)), Plus.Interop.ToDafny(Text(seconds)) }); }
      }, Whole);
    }

    private static int Milliseconds(Number_ n) { return n > int.MaxValue ? 0 : (int)n; }

    public Std.Wrappers._IResult<_IReply, _IError> Do(Dafny.ISequence<DString> command, Number_ milliseconds) {
      DString[] parts;
      try { parts = Externs.Command(command); }
      catch (Plus.RedisRefusal e) { return Std.Wrappers.Result<_IReply, _IError>.create_Failure(Error.create_WrongCommand(Plus.Interop.ToDafny(e.Message))); }
      return Ask(wire => wire.Write(parts), Externs.ToReply, Milliseconds(milliseconds));
    }

    public Std.Wrappers._IResult<Dafny.ISequence<_IReply>, _IError> DoAll(Dafny.ISequence<Dafny.ISequence<DString>> commands, bool together, Number_ milliseconds) {
      DString[][] all;
      try { all = System.Array.ConvertAll(Plus.Interop.Read(commands), Externs.Command); }
      catch (Plus.RedisRefusal e) { return Std.Wrappers.Result<Dafny.ISequence<_IReply>, _IError>.create_Failure(Error.create_WrongCommand(Plus.Interop.ToDafny(e.Message))); }
      if (all.Length == 0) { return Std.Wrappers.Result<Dafny.ISequence<_IReply>, _IError>.create_Success(Plus.Interop.Own(new _IReply[0])); }
      int time = Milliseconds(milliseconds);
      var answers = With<object[]>(time, wire => {
        if (together) { wire.Write("MULTI"); }
        foreach (var command in all) { wire.Write(command); }
        if (together) { wire.Write("EXEC"); }
        // The server keeps the answers until they are read here, however many they are.
        var first = wire.Ask(time);
        var items = new object[all.Length];
        if (!together) {
          items[0] = first;
          for (int i = 1; i < items.Length; i++) { items[i] = wire.Next(time); }
          return items;
        }
        Plus.RedisProblem problem = first as Plus.RedisProblem;
        // All of them are read, also after a problem: they would be the answers for whoever gets the connection next.
        for (int i = 0; i < items.Length; i++) { var queued = wire.Next(time) as Plus.RedisProblem; problem ??= queued; }
        var done = wire.Next(time);
        problem ??= done as Plus.RedisProblem;
        return problem != null ? new object[] { problem } : (object[])done;
      });
      if (answers.is_Failure) { return Std.Wrappers.Result<Dafny.ISequence<_IReply>, _IError>.create_Failure(answers.dtor_error); }
      try { return Std.Wrappers.Result<Dafny.ISequence<_IReply>, _IError>.create_Success(Plus.Interop.Own(System.Array.ConvertAll(answers.dtor_value, Externs.ToReply))); }
      catch (System.Exception e) { return Std.Wrappers.Result<Dafny.ISequence<_IReply>, _IError>.create_Failure(Externs.Fail(e)); }
    }

    public Std.Wrappers._IResult<Number_, _IError> Publish(DString channel, DString text) { return Ask(wire => wire.Write("PUBLISH", Externs.Bytes(channel), Externs.Bytes(text), null, null, null), Count); }

    public Std.Wrappers._IResult<Subscription, _IError> Subscribe(DString channel, bool isPattern) {
      var subscription = new Subscription(this, channel, isPattern);
      try { subscription.Begin(); return Std.Wrappers.Result<Subscription, _IError>.create_Success(subscription); }
      catch (System.Exception e) { return Std.Wrappers.Result<Subscription, _IError>.create_Failure(Externs.Fail(e)); }
    }

    internal bool IsClosed { get { lock (free) { return isClosed || place == null; } } }

    public void Close() {
      lock (free) {
        isClosed = true;
        while (free.Count > 0) { free.Pop().Close(); }
      }
    }
  }

  // Has a connection of its own.
  public partial class Subscription {
    private readonly Database db;
    private readonly DString channel;
    private readonly bool isPattern;
    private Plus.RedisWire wire;      // null after it broke, until the next call
    private volatile bool isClosed;

    public Subscription() { isClosed = true; }
    internal Subscription(Database db, DString channel, bool isPattern) { this.db = db; this.channel = channel; this.isPattern = isPattern; }

    internal void Begin() {
      if (db.IsClosed) { throw new Plus.RedisFailure(Error.create_Closed()); }
      var fresh = db.place.Connect(0);
      try {
        fresh.KeepAlive();
        Plus.RedisPlace.Check(fresh, Plus.RedisPlace.Time, isPattern ? "PSUBSCRIBE" : "SUBSCRIBE", Plus.Interop.ToNet(channel));
        wire = fresh;
      } catch (System.Exception) { fresh.Close(); throw; }
    }

    public Std.Wrappers._IResult<Std.Wrappers._IOption<_IMessage>, _IError> Next(Number_ milliseconds) {
      lock (this) {
        if (isClosed || db.IsClosed) { wire?.Close(); wire = null; return Std.Wrappers.Result<Std.Wrappers._IOption<_IMessage>, _IError>.create_Failure(Error.create_Closed()); }
        try {
          if (wire == null) { Begin(); }
          if (isClosed) { throw new Plus.RedisFailure(Error.create_Closed()); }   // while it was connecting
          long end = System.Environment.TickCount64 + (long)Number_.Min(milliseconds, int.MaxValue);
          while (true) {
            if (!wire.HasMore) {
              long left = System.Math.Max(0, System.Math.Min(end - System.Environment.TickCount64, 2_000));
              if (!wire.Comes((int)left)) {
                if (isClosed) { wire.Close(); wire = null; return Std.Wrappers.Result<Std.Wrappers._IOption<_IMessage>, _IError>.create_Failure(Error.create_Closed()); }
                if (System.Environment.TickCount64 >= end) { return Std.Wrappers.Result<Std.Wrappers._IOption<_IMessage>, _IError>.create_Success(Std.Wrappers.Option<_IMessage>.create_None()); }
                continue;
              }
            }
            if (wire.Next(Plus.RedisPlace.Time) is object[] parts && parts.Length >= 3 && parts[^1] is byte[] text && parts[^2] is byte[] name) {
              return Std.Wrappers.Result<Std.Wrappers._IOption<_IMessage>, _IError>.create_Success(Std.Wrappers.Option<_IMessage>.create_Some(Message.create(Plus.Interop.ToText(name), Plus.Interop.ToText(text))));
            }
          }
        } catch (System.Exception e) {
          wire?.Close();
          wire = null;
          return Std.Wrappers.Result<Std.Wrappers._IOption<_IMessage>, _IError>.create_Failure(isClosed ? Error.create_Closed() : Externs.Fail(e));
        }
      }
    }

    // From another thread: Next ends within 2 s.
    public void Close() { isClosed = true; wire?.Close(); }
  }
}
