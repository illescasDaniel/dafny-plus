// Externs of Plus.Http.Server (Server.dfy), over System.Net.HttpListener.
// Every method catches all exceptions.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;
  using Error = Plus.Http.Server._IError;

  public static class ServerExterns {
    internal static Error Fail(System.Exception e) {
      for (var x = e; x != null; x = x.InnerException) {
        if (x is System.Net.Sockets.SocketException s) {
          if (s.SocketErrorCode == System.Net.Sockets.SocketError.AddressAlreadyInUse) {
            return Plus.Http.Server.Error.create_AddressInUse();
          }
          if (s.SocketErrorCode == System.Net.Sockets.SocketError.AccessDenied) {
            return Plus.Http.Server.Error.create_PermissionDenied();
          }
          if (s.SocketErrorCode == System.Net.Sockets.SocketError.AddressNotAvailable
              || s.SocketErrorCode == System.Net.Sockets.SocketError.HostNotFound) {
            return Plus.Http.Server.Error.create_InvalidAddress();
          }
        }
      }
      if (e is System.Net.HttpListenerException h) {
        // The managed listener reports these by errno-like codes: 98/48 in use, 13 denied.
        if (h.ErrorCode == 98 || h.ErrorCode == 48 || h.ErrorCode == 10048 || h.ErrorCode == 183) {
          return Plus.Http.Server.Error.create_AddressInUse();
        }
        if (h.ErrorCode == 13 || h.ErrorCode == 5 || h.ErrorCode == 10013) {
          return Plus.Http.Server.Error.create_PermissionDenied();
        }
        // 400 is the managed listener's code for a prefix it cannot register; the one case that
        // can only be told apart by its text is a prefix this process already listens on.
        if (h.ErrorCode == 400) {
          return h.Message.Contains("conflicts with an existing registration")
            ? Plus.Http.Server.Error.create_AddressInUse()
            : Plus.Http.Server.Error.create_InvalidAddress();
        }
      }
      if (e is System.ArgumentException || e is System.FormatException || e is System.OverflowException) {
        return Plus.Http.Server.Error.create_InvalidAddress();
      }
      return Plus.Http.Server.Error.create_Other(HttpInterop.ToDafny(e.Message));
    }

    public static Std.Wrappers._IResult<Plus.Http.Server.Listener, Error> Listen(
        DString host, System.Numerics.BigInteger port, System.Numerics.BigInteger maxBodyBytes) {
      try {
        if (port < 1 || port > 65535) {
          return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Failure(
            Plus.Http.Server.Error.create_InvalidAddress());
        }
        var h = HttpInterop.ToNet(host);
        if (h == "" || h == "*" || h == "0.0.0.0" || h == "::") { h = "+"; }
        else if (h.Contains(':') && !h.StartsWith('[')) { h = "[" + h + "]"; }   // IPv6 literal
        var listener = new System.Net.HttpListener();
        listener.Prefixes.Add("http://" + h + ":" + port.ToString() + "/");
        listener.Start();
        var result = new Plus.Http.Server.Listener();
        result.listener = listener;
        result.maxBodyBytes = maxBodyBytes > long.MaxValue ? long.MaxValue : (long)maxBodyBytes;
        return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Success(result);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Failure(Fail(e));
      }
    }
  }
}

// The other half of the classes Dafny generates for `Listener` and `Exchange` in module Plus.Http.Server.
namespace Plus.Http.Server {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;

  public partial class Listener {
    internal System.Net.HttpListener listener;
    internal long maxBodyBytes;

    public Std.Wrappers._IResult<Exchange, _IError> Accept() {
      while (true) {
        System.Net.HttpListenerContext context;
        try {
          context = listener.GetContext();
        } catch (System.Exception e) {
          bool stopped = true;
          try { stopped = !listener.IsListening; } catch (System.Exception) { }
          return Std.Wrappers.Result<Exchange, _IError>.create_Failure(
            stopped ? Error.create_Stopped() : Plus.Http.ServerExterns.Fail(e));
        }
        try {
          var body = ReadBody(context);
          if (body == null) {   // too large: answered here, the program never sees it
            Refuse(context, 413, "Payload Too Large\n");
            continue;
          }
          var exchange = new Exchange();
          exchange.context = context;
          exchange.body = Dafny.Sequence<byte>.FromArray(body);
          return Std.Wrappers.Result<Exchange, _IError>.create_Success(exchange);
        } catch (System.Exception) {
          // This client failed while sending its request: drop it and wait for the next one.
          try { context.Response.Abort(); } catch (System.Exception) { }
        }
      }
    }

    // The request body, or null when it is longer than maxBodyBytes.
    private byte[] ReadBody(System.Net.HttpListenerContext context) {
      var request = context.Request;
      if (!request.HasEntityBody) { return new byte[0]; }
      if (request.ContentLength64 > maxBodyBytes) { return null; }
      var all = new System.IO.MemoryStream();
      var chunk = new byte[1 << 14];
      int n;
      while ((n = request.InputStream.Read(chunk, 0, chunk.Length)) > 0) {
        if (all.Length + n > maxBodyBytes) { return null; }
        all.Write(chunk, 0, n);
      }
      return all.ToArray();
    }

    private static void Refuse(System.Net.HttpListenerContext context, int status, string text) {
      var bytes = System.Text.Encoding.ASCII.GetBytes(text);
      context.Response.StatusCode = status;
      context.Response.ContentType = "text/plain";
      context.Response.KeepAlive = false;
      context.Response.ContentLength64 = bytes.Length;
      context.Response.OutputStream.Write(bytes, 0, bytes.Length);
      context.Response.Close();
    }

    public void Stop() {
      try { listener.Close(); } catch (System.Exception) { }
    }
  }

  public partial class Exchange {
    internal System.Net.HttpListenerContext context;
    internal DBytes body;
    private bool answered;

    // RawUrl is what the client sent: "/path?query", still percent-encoded.
    private string Target() {
      var raw = context.Request.RawUrl ?? "/";
      if (!raw.StartsWith('/')) {   // absolute form, "http://host/path?query"
        System.Uri uri;
        if (System.Uri.TryCreate(raw, System.UriKind.Absolute, out uri)) { raw = uri.PathAndQuery; }
      }
      return raw;
    }

    public DString Verb() {
      try { return Plus.Http.HttpInterop.ToDafny(context.Request.HttpMethod); }
      catch (System.Exception) { return Plus.Http.HttpInterop.ToDafny(""); }
    }

    public DString Path() {
      try {
        var target = Target();
        int q = target.IndexOf('?');
        return Plus.Http.HttpInterop.ToDafny(q < 0 ? target : target.Substring(0, q));
      } catch (System.Exception) { return Plus.Http.HttpInterop.ToDafny("/"); }
    }

    public DString Query() {
      try {
        var target = Target();
        int q = target.IndexOf('?');
        return Plus.Http.HttpInterop.ToDafny(q < 0 ? "" : target.Substring(q + 1));
      } catch (System.Exception) { return Plus.Http.HttpInterop.ToDafny(""); }
    }

    public Dafny.ISequence<DHeader> Headers() {
      var headers = new System.Collections.Generic.List<DHeader>();
      try {
        var all = context.Request.Headers;
        foreach (string name in all.AllKeys) {
          if (name == null) { continue; }
          foreach (string value in all.GetValues(name) ?? new string[0]) {
            headers.Add(Plus.Http.HttpInterop.Header(name, value));
          }
        }
      } catch (System.Exception) { }
      return Plus.Http.HttpInterop.Headers(headers);
    }

    public DBytes Body() {
      return body;
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Respond(
        System.Numerics.BigInteger status, Dafny.ISequence<DHeader> headers, DBytes responseBody) {
      if (answered) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Error.create_AlreadyAnswered());
      }
      answered = true;
      try {
        var response = context.Response;
        int code = status < 100 || status > 999 ? 500 : (int)status;
        response.StatusCode = code;
        foreach (var header in headers.CloneAsArray()) {
          var name = Plus.Http.HttpInterop.ToNet(header.dtor__0);
          var value = Plus.Http.HttpInterop.ToNet(header.dtor__1);
          // The framing headers are ours: the body is always sent with its exact length.
          if (name.Equals("Content-Length", System.StringComparison.OrdinalIgnoreCase)
              || name.Equals("Transfer-Encoding", System.StringComparison.OrdinalIgnoreCase)) { continue; }
          response.Headers.Add(name, value);
        }
        var bytes = responseBody.CloneAsArray();
        bool noBody = context.Request.HttpMethod == "HEAD" || code == 204 || code == 304 || code < 200;
        if (noBody) {
          if (code != 204 && code != 304 && code >= 200) { response.ContentLength64 = bytes.Length; }
          else { response.ContentLength64 = 0; }
        } else {
          response.ContentLength64 = bytes.Length;
          response.OutputStream.Write(bytes, 0, bytes.Length);
        }
        response.Close();
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        try { context.Response.Abort(); } catch (System.Exception) { }
        _IError error = e is System.Net.HttpListenerException || e is System.IO.IOException
                        || e is System.ObjectDisposedException
          ? Error.create_ConnectionLost()
          : Plus.Http.ServerExterns.Fail(e);
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(error);
      }
    }
  }
}
