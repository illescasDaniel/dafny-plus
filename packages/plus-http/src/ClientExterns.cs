// Externs of Plus.Http.Client (Client.dfy), over System.Net.Http.HttpClient.
// Every method catches all exceptions.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;
  using Error = Plus.Http.Client._IError;
  using Reply = _System._ITuple3<System.Numerics.BigInteger,
                                 Dafny.ISequence<_System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>>,
                                 Dafny.ISequence<byte>>;

  public static class ClientExterns {
    // One client per redirect policy, shared by all requests (connection reuse). Timeouts are per request.
    private static readonly System.Lazy<System.Net.Http.HttpClient> following = new(() => Create(true)), notFollowing = new(() => Create(false));

    private static System.Net.Http.HttpClient ClientFor(bool followRedirects) {
      return (followRedirects ? following : notFollowing).Value;
    }

    private static System.Net.Http.HttpClient Create(bool followRedirects) {
      var handler = new System.Net.Http.SocketsHttpHandler();
      // As browsers and Plus.Http.Server do; .NET alone reads header values as Latin-1 and refuses to send others.
      handler.RequestHeaderEncodingSelector = (_, _) => System.Text.Encoding.UTF8;
      handler.ResponseHeaderEncodingSelector = (_, _) => System.Text.Encoding.UTF8;
      handler.AllowAutoRedirect = followRedirects;
      handler.AutomaticDecompression = System.Net.DecompressionMethods.All;
      var client = new System.Net.Http.HttpClient(handler);
      client.Timeout = System.Threading.Timeout.InfiniteTimeSpan;
      return client;
    }

    private static Error Fail(System.Exception e) {
      for (var x = e; x != null; x = x.InnerException) {
        if (x is System.Security.Authentication.AuthenticationException) {
          return Plus.Http.Client.Error.create_TlsFailed(HttpInterop.ToDafny(x.Message));
        }
      }
      if (e is System.OperationCanceledException) {
        return Plus.Http.Client.Error.create_Timeout();
      }
      if (e is System.Net.Http.HttpRequestException || e is System.IO.IOException
          || e is System.Net.Sockets.SocketException) {
        var message = e.InnerException != null ? e.Message + " (" + e.InnerException.Message + ")" : e.Message;
        return Plus.Http.Client.Error.create_ConnectionFailed(HttpInterop.ToDafny(message));
      }
      return Plus.Http.Client.Error.create_Other(HttpInterop.ToDafny(e.Message));
    }

    // Throws for a URL that is not one, or that is not http or https.
    private static System.Net.Http.HttpRequestMessage Request(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, System.Net.Http.HttpContent content) {
      if (!System.Uri.TryCreate(HttpInterop.ToNet(url), System.UriKind.Absolute, out var uri)
          || (uri.Scheme != "http" && uri.Scheme != "https")) {
        throw new System.UriFormatException();
      }
      var request = new System.Net.Http.HttpRequestMessage(new System.Net.Http.HttpMethod(HttpInterop.ToNet(verb)), uri);
      request.Content = content;
      foreach (var header in Plus.Http.HttpInterop.Read(headers)) {
        var name = HttpInterop.ToNet(header.dtor__0);
        var value = HttpInterop.ToNet(header.dtor__1);
        // .NET keeps entity headers (Content-Type, ...) on the content, the rest on the request.
        if (!request.Headers.TryAddWithoutValidation(name, value) && request.Content != null) {
          request.Content.Headers.TryAddWithoutValidation(name, value);
        }
      }
      return request;
    }

    private static System.Net.Http.HttpContent Content(DString verb, DBytes body) {
      var bytes = Plus.Http.HttpInterop.Read(body);
      var name = HttpInterop.ToNet(verb);
      return bytes.Length > 0 || name == "POST" || name == "PUT" ? new System.Net.Http.ByteArrayContent(bytes) : null;
    }

    internal static Error Fail(System.Exception e, DString url) {
      return e is System.UriFormatException ? Plus.Http.Client.Error.create_InvalidUrl(url) : Fail(e);
    }

    internal static int Milliseconds(System.Numerics.BigInteger n) {   // 0: no limit
      return n.Sign <= 0 ? System.Threading.Timeout.Infinite : n > int.MaxValue ? int.MaxValue : (int)n;
    }

    internal static Dafny.ISequence<DHeader> HeadersOf(System.Net.Http.HttpResponseMessage response) {
      var all = new System.Collections.Generic.List<DHeader>();
      // NonValidated: as received. The other view splits lists such as "Allow: GET, HEAD" into several headers.
      foreach (var header in response.Headers.NonValidated) {
        foreach (var value in header.Value) { all.Add(HttpInterop.Header(header.Key, value)); }
      }
      foreach (var header in response.Content.Headers.NonValidated) {
        foreach (var value in header.Value) { all.Add(HttpInterop.Header(header.Key, value)); }
      }
      return HttpInterop.Headers(all);
    }

    public static Std.Wrappers._IResult<Reply, Error> Send(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, DBytes body,
        System.Numerics.BigInteger timeoutMilliseconds, bool followRedirects) {
      try {
        using (var request = Request(verb, url, headers, Content(verb, body)))
        using (var cancel = new System.Threading.CancellationTokenSource(Milliseconds(timeoutMilliseconds)))
        using (var response = ClientFor(followRedirects).Send(
                 request, System.Net.Http.HttpCompletionOption.ResponseContentRead, cancel.Token)) {
          var content = new System.IO.MemoryStream();
          response.Content.ReadAsStream(cancel.Token).CopyTo(content);
          return Std.Wrappers.Result<Reply, Error>.create_Success(
            _System.Tuple3<System.Numerics.BigInteger, Dafny.ISequence<DHeader>, DBytes>.create(
              new System.Numerics.BigInteger((int)response.StatusCode), HeadersOf(response),
              Plus.Http.HttpInterop.Own(content.ToArray())));
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Reply, Error>.create_Failure(Fail(e, url));
      }
    }

    // ---- piece by piece

    public static Std.Wrappers._IResult<Plus.Http.Client.Incoming, Error> Open(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, DBytes body,
        System.Numerics.BigInteger timeoutMilliseconds, bool followRedirects) {
      try {
        using (var request = Request(verb, url, headers, Content(verb, body)))
        using (var cancel = new System.Threading.CancellationTokenSource(Milliseconds(timeoutMilliseconds))) {
          var response = ClientFor(followRedirects).Send(
            request, System.Net.Http.HttpCompletionOption.ResponseHeadersRead, cancel.Token);
          return Std.Wrappers.Result<Plus.Http.Client.Incoming, Error>.create_Success(
            new Plus.Http.Client.Incoming(response, Milliseconds(timeoutMilliseconds)));
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Http.Client.Incoming, Error>.create_Failure(Fail(e, url));
      }
    }

    public static Std.Wrappers._IResult<Plus.Http.Client.Outgoing, Error> Begin(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, System.Numerics.BigInteger timeoutMilliseconds) {
      try {
        var body = new LaterContent();
        return Std.Wrappers.Result<Plus.Http.Client.Outgoing, Error>.create_Success(
          new Plus.Http.Client.Outgoing(ClientFor(false), Request(verb, url, headers, body), body,
                                        Milliseconds(timeoutMilliseconds)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Http.Client.Outgoing, Error>.create_Failure(Fail(e, url));
      }
    }
  }

  // A body that the program writes while the request is under way: .NET asks for it by giving a stream to write to,
  // and takes it for complete when the task ends.
  internal sealed class LaterContent : System.Net.Http.HttpContent {
    internal readonly System.Threading.Tasks.TaskCompletionSource<System.IO.Stream> stream =
      new System.Threading.Tasks.TaskCompletionSource<System.IO.Stream>(
        System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
    internal readonly System.Threading.Tasks.TaskCompletionSource complete =
      new System.Threading.Tasks.TaskCompletionSource(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);

    protected override System.Threading.Tasks.Task SerializeToStreamAsync(
        System.IO.Stream target, System.Net.TransportContext context) {
      if (!stream.TrySetResult(target)) {
        throw new System.IO.IOException("the connection was lost, and the body cannot be sent again");
      }
      return complete.Task;
    }

    protected override bool TryComputeLength(out long length) { length = 0; return false; }   // sent in chunks
  }
}

// The other half of the classes Dafny generates for `Incoming` and `Outgoing`.
namespace Plus.Http.Client {
  using DBytes = Dafny.ISequence<byte>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;
  using Timer = System.Threading.CancellationTokenSource;

  public partial class Incoming {
    private readonly System.Net.Http.HttpResponseMessage response;   // null for `new Incoming` in a program
    private readonly int timeout;
    private readonly byte[] piece = new byte[1 << 16];
    private System.IO.Stream body;
    private volatile bool closed;

    internal Incoming(System.Net.Http.HttpResponseMessage response, int timeout) {
      this.response = response;
      this.timeout = timeout;
    }

    public System.Numerics.BigInteger Status() { return response == null ? 0 : (int)response.StatusCode; }

    public Dafny.ISequence<DHeader> Headers() {
      return response == null ? Dafny.Sequence<DHeader>.Empty : Plus.Http.ClientExterns.HeadersOf(response);
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<DBytes, _IError> Read() {
      if (closed || response == null) {
        return Std.Wrappers.Result<DBytes, _IError>.create_Failure(
          Error.create_ConnectionFailed(Plus.Http.HttpInterop.ToDafny("the response was closed")));
      }
      try {
        using (var timer = new Timer(timeout)) {
          body ??= response.Content.ReadAsStream(timer.Token);
          int count = body.ReadAsync(piece, 0, piece.Length, timer.Token).GetAwaiter().GetResult();
          var bytes = new byte[count];
          System.Array.Copy(piece, bytes, count);
          return Std.Wrappers.Result<DBytes, _IError>.create_Success(Plus.Http.HttpInterop.Own(bytes));
        }
      } catch (System.Exception e) {
        Close();   // what follows would have a gap
        return Std.Wrappers.Result<DBytes, _IError>.create_Failure(Plus.Http.ClientExterns.Fail(e, null));
      }
    }

    public void Close() {
      closed = true;
      try { response?.Dispose(); } catch (System.Exception) { }
    }
  }

  public partial class Outgoing {
    private readonly Plus.Http.LaterContent body;
    private readonly int timeout;
    private readonly Timer giveUp = new Timer();
    private readonly System.Threading.Tasks.Task<System.Net.Http.HttpResponseMessage> answer;
    private bool finished;

    public Outgoing() { finished = true; }   // for `new Outgoing` in a program

    internal Outgoing(System.Net.Http.HttpClient client, System.Net.Http.HttpRequestMessage request,
                      Plus.Http.LaterContent body, int timeout) {
      this.body = body;
      this.timeout = timeout;
      answer = client.SendAsync(request, System.Net.Http.HttpCompletionOption.ResponseHeadersRead, giveUp.Token);
      answer.ContinueWith(task => { var _ = task.Exception; });   // seen, if nobody asks for it
    }

    private static Std.Wrappers._IResult<_System._ITuple0, _IError> NotWritten(_IError error) {
      return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(error);
    }

    private static _IError Over() {
      return Error.create_ConnectionFailed(Plus.Http.HttpInterop.ToDafny("the request is over"));
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Write(DBytes bytes) {
      if (finished) { return NotWritten(Over()); }
      try {
        using (var timer = new Timer(timeout)) {
          // The stream is there once there is a connection; without one, there is an answer with the reason.
          System.Threading.Tasks.Task.WhenAny(body.stream.Task, answer).WaitAsync(timer.Token).GetAwaiter().GetResult();
          if (!body.stream.Task.IsCompleted || answer.IsCompleted) {
            if (answer.IsFaulted || answer.IsCanceled) { answer.GetAwaiter().GetResult(); }   // throws
            return NotWritten(Over());
          }
          var stream = body.stream.Task.Result;
          stream.WriteAsync(Plus.Http.HttpInterop.Read(bytes), timer.Token).AsTask().GetAwaiter().GetResult();
          stream.FlushAsync(timer.Token).GetAwaiter().GetResult();
        }
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        return NotWritten(Plus.Http.ClientExterns.Fail(e, null));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Incoming, _IError> Finish() {
      if (finished) { return Std.Wrappers.Result<Incoming, _IError>.create_Failure(Over()); }
      finished = true;
      try {
        body.complete.TrySetResult();
        using (var timer = new Timer(timeout)) {
          var response = answer.WaitAsync(timer.Token).GetAwaiter().GetResult();
          return Std.Wrappers.Result<Incoming, _IError>.create_Success(new Incoming(response, timeout));
        }
      } catch (System.Exception e) {
        giveUp.Cancel();
        return Std.Wrappers.Result<Incoming, _IError>.create_Failure(Plus.Http.ClientExterns.Fail(e, null));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public void Cancel() {
      if (finished) { return; }
      finished = true;
      try {
        giveUp.Cancel();
        body.complete.TrySetException(new System.IO.IOException("canceled"));
      } catch (System.Exception) { }
    }
  }
}
