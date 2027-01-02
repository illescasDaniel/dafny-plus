// Externs of Plus.Tcp (Tcp.dfy).
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using TcpError = Plus.Tcp._IError;
  using System.Net.Security;
  using System.Net.Sockets;
  using System.Numerics;

  public static class TcpExterns {
    internal static Std.Wrappers._IResult<T, TcpError> Fine<T>(T value) { return Std.Wrappers.Result<T, TcpError>.create_Success(value); }
    internal static Std.Wrappers._IResult<T, TcpError> Failed<T>(TcpError error) { return Std.Wrappers.Result<T, TcpError>.create_Failure(error); }

    internal static int Milliseconds(BigInteger n) { return n > int.MaxValue ? 0 : (int)n; }

    // What went wrong. A time that ran out is a cancellation here, or a SocketException.
    internal static TcpError ErrorOf(System.Exception e) {
      for (var inner = e; inner != null; inner = inner.InnerException) {
        if (inner is SocketException { SocketErrorCode: SocketError.TimedOut } || inner is System.OperationCanceledException) { return Plus.Tcp.Error.create_Timeout(); }
        if (inner is System.Security.Authentication.AuthenticationException) { return Plus.Tcp.Error.create_NotTrusted(Interop.ToDafny(inner.Message)); }
        if (inner is SocketException { SocketErrorCode: SocketError.ConnectionReset or SocketError.ConnectionAborted or SocketError.Shutdown } || inner is System.ObjectDisposedException) { return Plus.Tcp.Error.create_Closed(); }
      }
      return Plus.Tcp.Error.create_Other(Interop.ToDafny(e.Message));
    }

    public static Std.Wrappers._IResult<Plus.Tcp.Connection, TcpError> Connect(DString host, BigInteger port, bool encrypted, bool hasAuthority, DString authority, BigInteger timeout) {
      if (port < 1 || port > 65535) { return Failed<Plus.Tcp.Connection>(Plus.Tcp.Error.create_ConnectionFailed(Interop.ToDafny("there is no such port"))); }
      int time = Milliseconds(timeout);
      var socket = new Socket(SocketType.Stream, ProtocolType.Tcp);
      try {
        socket.NoDelay = true;
        using (var limit = new System.Threading.CancellationTokenSource(time == 0 ? -1 : time)) {
          socket.ConnectAsync(Interop.ToNet(host), (int)port, limit.Token).AsTask().GetAwaiter().GetResult();
        }
      } catch (System.Exception e) {
        socket.Dispose();
        return Failed<Plus.Tcp.Connection>(e is System.OperationCanceledException ? Plus.Tcp.Error.create_Timeout() : Plus.Tcp.Error.create_ConnectionFailed(Interop.ToDafny(e.Message)));
      }
      var connection = new Plus.Tcp.Connection();
      connection.Begin(socket, time);
      if (encrypted) {
        var r = connection.Encrypt(host, hasAuthority, authority);
        if (r.is_Failure) { return Failed<Plus.Tcp.Connection>(r.dtor_error); }
      }
      return Fine(connection);
    }

    public static Std.Wrappers._IOption<DString> LanAddress() {
      try {
        // Nothing is sent: the system only says from which address it would. 192.0.2.1 is an address for examples, which nobody has.
        using var socket = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
        socket.Connect(new System.Net.IPAddress(new byte[] { 192, 0, 2, 1 }), 9);
        if (socket.LocalEndPoint is System.Net.IPEndPoint end && IsInNetwork(end.Address)) { return Found(end.Address); }
      } catch (System.Exception) { }   // no way out
      try {
        foreach (var card in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces()) {
          if (card.OperationalStatus != System.Net.NetworkInformation.OperationalStatus.Up) { continue; }
          foreach (var unicast in card.GetIPProperties().UnicastAddresses) {
            if (unicast.Address.AddressFamily == AddressFamily.InterNetwork && IsInNetwork(unicast.Address)) { return Found(unicast.Address); }
          }
        }
      } catch (System.Exception) { }
      return Std.Wrappers.Option<DString>.create_None();
    }

    // Not this machine only, and not one that a card gave to itself for want of a network.
    private static bool IsInNetwork(System.Net.IPAddress address) {
      var bytes = address.GetAddressBytes();
      return bytes[0] is not (0 or 127) && !(bytes[0] == 169 && bytes[1] == 254);
    }

    private static Std.Wrappers._IOption<DString> Found(System.Net.IPAddress address) => Std.Wrappers.Option<DString>.create_Some(Interop.ToDafny(address.ToString()));

    public static Std.Wrappers._IResult<Plus.Tcp.Listener, TcpError> Listen(BigInteger port, DString address) {
      try {
        var listener = new TcpListener(System.Net.IPAddress.Parse(Interop.ToNet(address)), port > 65535 ? 65536 : (int)port);
        listener.Start();
        var r = new Plus.Tcp.Listener();
        r.inner = listener;
        return Fine(r);
      } catch (System.Exception e) {
        return Failed<Plus.Tcp.Listener>(Plus.Tcp.Error.create_Other(Interop.ToDafny(e.Message)));
      }
    }
  }
}

// The other half of the classes that Dafny makes of `Connection` and `Listener`.
namespace Plus.Tcp {
  using DBytes = Dafny.ISequence<byte>;
  using DString = Dafny.ISequence<Dafny.Rune>;
  using System.Net.Security;
  using System.Net.Sockets;
  using System.Numerics;

  public partial class Listener {
    internal TcpListener inner;

    public Std.Wrappers._IResult<Connection, _IError> Accept(BigInteger timeout) {
      int time = TcpExterns.Milliseconds(timeout);
      try {
        using (var limit = new System.Threading.CancellationTokenSource(time == 0 ? -1 : time)) {
          var socket = inner.AcceptSocketAsync(limit.Token).AsTask().GetAwaiter().GetResult();
          socket.NoDelay = true;
          var r = new Connection();
          r.Begin(socket, time);
          return TcpExterns.Fine(r);
        }
      } catch (System.Exception e) {
        return TcpExterns.Failed<Connection>(TcpExterns.ErrorOf(e));
      }
    }

    public BigInteger Port() {
      try { return ((System.Net.IPEndPoint)inner.LocalEndpoint).Port; } catch (System.Exception) { return 0; }
    }

    public void Stop() {
      try { inner.Stop(); } catch (System.Exception) { }
    }
  }

  public partial class Connection {
    private System.IO.Stream stream;
    private int time;
    private readonly byte[] buffer = new byte[16384];
    private int from, until;     // what is in the buffer and was not read yet
    private bool isClosed;

    // For externs of other packages that speak over a connection themselves.
    internal System.IO.Stream Inner => stream;
    internal Socket Socket { get; private set; }

    internal void Begin(Socket socket, int milliseconds) {
      Socket = socket;
      time = milliseconds;
      stream = new NetworkStream(socket, true);
      stream.ReadTimeout = stream.WriteTimeout = time == 0 ? -1 : time;
    }

    // After a failure nobody knows how much of an answer is still to come, so the connection is of no use.
    private Std.Wrappers._IResult<T, _IError> End<T>(System.Exception e) {
      var error = isClosed ? Error.create_Closed() : TcpExterns.ErrorOf(e);
      Close();
      return TcpExterns.Failed<T>(error);
    }

    private Std.Wrappers._IResult<T, _IError> End<T>(_IError error) {
      Close();
      return TcpExterns.Failed<T>(error);
    }

    // Whether there is something in the buffer; false at the end.
    private bool Fill() {
      if (from < until) { return true; }
      from = 0;
      until = 0;
      until = stream.Read(buffer, 0, buffer.Length);
      return until > 0;
    }

    public Std.Wrappers._IResult<DBytes, _IError> ReadSome(BigInteger most) {
      if (isClosed) { return TcpExterns.Failed<DBytes>(Error.create_Closed()); }
      try {
        if (most.IsZero || !Fill()) { return TcpExterns.Fine(Dafny.Sequence<byte>.Empty); }
        int n = (int)BigInteger.Min(most, until - from);
        var some = buffer[from..(from + n)];
        from += n;
        return TcpExterns.Fine(Interop.Own(some));
      } catch (System.Exception e) { return End<DBytes>(e); }
    }

    public Std.Wrappers._IResult<DBytes, _IError> Read(BigInteger count) {
      if (isClosed) { return TcpExterns.Failed<DBytes>(Error.create_Closed()); }
      if (count > System.Array.MaxLength) { return End<DBytes>(Error.create_TooLong()); }
      try {
        // Room is made as bytes come: whoever only says that there will be a gigabyte does not get the memory for it.
        int all = (int)count, done = 0;
        var bytes = new byte[System.Math.Min(all, 1 << 20)];
        while (done < all) {
          if (done == bytes.Length) { System.Array.Resize(ref bytes, (int)System.Math.Min(all, 2L * bytes.Length)); }
          int n;
          if (from < until || bytes.Length - done < buffer.Length) {
            if (!Fill()) { return End<DBytes>(Error.create_Closed()); }
            n = System.Math.Min(until - from, bytes.Length - done);
            System.Buffer.BlockCopy(buffer, from, bytes, done, n);
            from += n;
          } else {
            n = stream.Read(bytes, done, bytes.Length - done);
            if (n == 0) { return End<DBytes>(Error.create_Closed()); }
          }
          done += n;
        }
        return TcpExterns.Fine(Interop.Own(bytes));
      } catch (System.Exception e) { return End<DBytes>(e); }
    }

    public Std.Wrappers._IResult<DBytes, _IError> ReadLine(BigInteger most) {
      if (isClosed) { return TcpExterns.Failed<DBytes>(Error.create_Closed()); }
      try {
        System.IO.MemoryStream front = null;
        long deadline = time == 0 ? long.MaxValue : System.Environment.TickCount64 + time;
        while (true) {
          if (!Fill()) { return End<DBytes>(Error.create_Closed()); }
          int at = System.Array.IndexOf(buffer, (byte)10, from, until - from);
          int end = at < 0 ? until : at;
          if ((front == null ? 0 : front.Length) + (end - from) > most + 1) { return End<DBytes>(Error.create_TooLong()); }
          if (at >= 0 && front == null) {
            var line = buffer[from..end];
            from = at + 1;
            return Line(line, most);
          }
          front ??= new System.IO.MemoryStream();
          front.Write(buffer, from, end - from);
          from = at < 0 ? until : at + 1;
          if (at >= 0) { return Line(front.ToArray(), most); }
          // For the whole line: otherwise somebody who sends a byte now and then would hold the program as long as they like.
          if (System.Environment.TickCount64 > deadline) { return End<DBytes>(Error.create_Timeout()); }
        }
      } catch (System.Exception e) { return End<DBytes>(e); }
    }

    private Std.Wrappers._IResult<DBytes, _IError> Line(byte[] line, BigInteger most) {
      if (line.Length > 0 && line[line.Length - 1] == 13) { System.Array.Resize(ref line, line.Length - 1); }
      return line.Length > most ? End<DBytes>(Error.create_TooLong()) : TcpExterns.Fine(Interop.Own(line));
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Write(DBytes bytes) {
      if (isClosed) { return TcpExterns.Failed<_System._ITuple0>(Error.create_Closed()); }
      try {
        var all = Interop.Read(bytes);
        stream.Write(all, 0, all.Length);
        stream.Flush();
        return TcpExterns.Fine(_System.Tuple0.create());
      } catch (System.Exception e) { return End<_System._ITuple0>(e); }
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Encrypt(DString host, bool hasAuthority, DString authority) {
      if (isClosed) { return TcpExterns.Failed<_System._ITuple0>(Error.create_Closed()); }
      if (from < until) { return End<_System._ITuple0>(Error.create_NotTrusted(Interop.ToDafny("something came before the encryption"))); }
      if (stream is SslStream) { return End<_System._ITuple0>(Error.create_Other(Interop.ToDafny("the connection is encrypted already"))); }
      SslStream secure = null;
      try {
        var options = new SslClientAuthenticationOptions {
          TargetHost = Interop.ToNet(host),
          EnabledSslProtocols = System.Security.Authentication.SslProtocols.Tls12 | System.Security.Authentication.SslProtocols.Tls13,
        };
        if (hasAuthority) {
          var own = new System.Security.Cryptography.X509Certificates.X509Certificate2Collection();
          try { own.ImportFromPemFile(FilesExterns.PathOf(authority)); }
          catch (System.Exception e) { return End<_System._ITuple0>(Error.create_Other(Interop.ToDafny("the file of the authority cannot be read: " + e.Message))); }
          if (own.Count == 0) { return End<_System._ITuple0>(Error.create_Other(Interop.ToDafny("there is no certificate in the file of the authority"))); }
          var chain = new System.Security.Cryptography.X509Certificates.X509ChainPolicy {
            TrustMode = System.Security.Cryptography.X509Certificates.X509ChainTrustMode.CustomRootTrust,
            RevocationMode = System.Security.Cryptography.X509Certificates.X509RevocationMode.NoCheck,
          };
          chain.CustomTrustStore.AddRange(own);
          options.CertificateChainPolicy = chain;
        }
        secure = new SslStream(stream, false);
        using (var limit = new System.Threading.CancellationTokenSource(time == 0 ? -1 : time)) {
          secure.AuthenticateAsClientAsync(options, limit.Token).GetAwaiter().GetResult();
        }
        stream = secure;
        stream.ReadTimeout = stream.WriteTimeout = time == 0 ? -1 : time;
        return TcpExterns.Fine(_System.Tuple0.create());
      } catch (System.Exception e) {
        // What is no TLS at all fails in many ways.
        var error = TcpExterns.ErrorOf(e);
        return End<_System._ITuple0>(error.is_Timeout || error.is_NotTrusted ? error : Error.create_NotTrusted(Interop.ToDafny(e.Message)));
      }
    }

    public bool IsEncrypted() { return stream is SslStream; }

    public void Close() {
      if (isClosed) { return; }
      isClosed = true;
      try { stream.Dispose(); } catch (System.Exception) { }
    }
  }
}
