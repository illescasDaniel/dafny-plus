// Externs of Plus.Http.Server (Server.dfy), over Kestrel (ASP.NET Core).
// No exception leaves this file.
//
// Threads: Kestrel receives requests and sends responses on the .NET thread pool, asynchronously.
// Between the two, each request is an Exchange in `Listener.waiting`, taken either by the program
// (Accept) or by Workers, the threads that run handlers. An Exchange holds copies of the request's data, so
// it stays usable after its response was sent.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DResponse = Plus.Http.Message._IResponse;
  using DRequest = Plus.Http.Message._IRequest;
  using Error = Plus.Http.Server._IError;
  using ListenResult = Std.Wrappers._IResult<Plus.Http.Server.Listener, Plus.Http.Server._IError>;

  internal sealed class CertificateException : System.Exception {
    public CertificateException(string message) : base(message) { }
  }

  // The default lifetime handles SIGINT and SIGTERM for the whole process. With this one they end it, as in any
  // other program, except while the program is in Listener.WaitForSignal.
  internal sealed class NoLifetime : Microsoft.Extensions.Hosting.IHostLifetime {
    public System.Threading.Tasks.Task WaitForStartAsync(System.Threading.CancellationToken token) {
      return System.Threading.Tasks.Task.CompletedTask;
    }
    public System.Threading.Tasks.Task StopAsync(System.Threading.CancellationToken token) {
      return System.Threading.Tasks.Task.CompletedTask;
    }
  }

  public static class ServerExterns {
    internal static Error Fail(System.Exception e) {
      for (var x = e; x != null; x = x.InnerException) {
        if (x is CertificateException) {
          return Plus.Http.Server.Error.create_InvalidCertificate(HttpInterop.ToDafny(x.Message));
        }
        if (x is System.Net.Sockets.SocketException s) {
          switch (s.SocketErrorCode) {
            case System.Net.Sockets.SocketError.AddressAlreadyInUse:
              return Plus.Http.Server.Error.create_AddressInUse();
            case System.Net.Sockets.SocketError.AccessDenied:
              return Plus.Http.Server.Error.create_PermissionDenied();
            case System.Net.Sockets.SocketError.AddressNotAvailable:
            case System.Net.Sockets.SocketError.AddressFamilyNotSupported:
            case System.Net.Sockets.SocketError.HostNotFound:
            case System.Net.Sockets.SocketError.NoData:
            case System.Net.Sockets.SocketError.TryAgain:
              return Plus.Http.Server.Error.create_InvalidAddress();
          }
        }
      }
      if (e is System.ArgumentException) {   // Dns: not a host name
        return Plus.Http.Server.Error.create_InvalidAddress();
      }
      return Plus.Http.Server.Error.create_Other(HttpInterop.ToDafny(e.Message));
    }

    private static Microsoft.AspNetCore.Server.Kestrel.Https.HttpsConnectionAdapterOptions LoadCertificate(
        string certificatePath, string keyPath) {
      try {
        var certificate = System.Security.Cryptography.X509Certificates.X509Certificate2.CreateFromPemFile(
          certificatePath, keyPath);
        if (System.OperatingSystem.IsWindows()) {   // Schannel cannot use a key that exists in memory only
          certificate = new System.Security.Cryptography.X509Certificates.X509Certificate2(
            certificate.Export(System.Security.Cryptography.X509Certificates.X509ContentType.Pkcs12));
        }
        var chain = new System.Security.Cryptography.X509Certificates.X509Certificate2Collection();
        chain.ImportFromPemFile(certificatePath);
        return new Microsoft.AspNetCore.Server.Kestrel.Https.HttpsConnectionAdapterOptions {
          ServerCertificate = certificate,
          ServerCertificateChain = chain,
        };
      } catch (System.Exception e) {
        throw new CertificateException(e.Message);
      }
    }

    public static ListenResult Listen(
        DString host, System.Numerics.BigInteger port, bool tls, DString certificatePath, DString keyPath,
        System.Numerics.BigInteger maxBodyBytes, System.Numerics.BigInteger bodyTimeoutMilliseconds,
        System.Numerics.BigInteger maxRequests) {
      Microsoft.AspNetCore.Builder.WebApplication app = null;
      try {
        if (port < 1 || port > 65535) {
          return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Failure(
            Plus.Http.Server.Error.create_InvalidAddress());
        }
        var name = HttpInterop.ToNet(host);
        System.Net.IPAddress[] addresses = null;   // null: every address
        // Kestrel's own "localhost" copes with machines that lack IPv4 or IPv6.
        bool localhost = name.Equals("localhost", System.StringComparison.OrdinalIgnoreCase);
        if (name != "" && name != "*" && !localhost) {
          addresses = System.Net.Dns.GetHostAddresses(name);
          if (addresses.Length == 0) {
            return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Failure(
              Plus.Http.Server.Error.create_InvalidAddress());
          }
        }
        var https = tls ? LoadCertificate(HttpInterop.ToNet(certificatePath), HttpInterop.ToNet(keyPath)) : null;

        var listener = new Plus.Http.Server.Listener();
        listener.bodyTimeout = bodyTimeoutMilliseconds.IsZero
          ? System.Threading.Timeout.Infinite
          : (int)System.Numerics.BigInteger.Min(bodyTimeoutMilliseconds, int.MaxValue);
        listener.maxRequests = maxRequests > int.MaxValue ? int.MaxValue : (int)maxRequests;

        // The empty builder reads no configuration files or environment variables and logs nothing.
        var builder = Microsoft.AspNetCore.Builder.WebApplication.CreateEmptyBuilder(
          new Microsoft.AspNetCore.Builder.WebApplicationOptions());
        Microsoft.Extensions.DependencyInjection.ServiceCollectionServiceExtensions
          .AddSingleton<Microsoft.Extensions.Hosting.IHostLifetime, NoLifetime>(builder.Services);
        var web = Microsoft.AspNetCore.Hosting.WebHostBuilderKestrelExtensions.UseKestrelCore(builder.WebHost);
        if (tls) { Microsoft.AspNetCore.Hosting.WebHostBuilderKestrelExtensions.UseKestrelHttpsConfiguration(web); }
        Microsoft.AspNetCore.Hosting.WebHostBuilderKestrelExtensions.ConfigureKestrel(web, options => {
          options.AddServerHeader = false;
          options.Limits.MaxRequestBodySize = maxBodyBytes > long.MaxValue ? long.MaxValue : (long)maxBodyBytes;
          options.ResponseHeaderEncodingSelector = _ => System.Text.Encoding.UTF8;   // as Kestrel reads requests
          System.Action<Microsoft.AspNetCore.Server.Kestrel.Core.ListenOptions> secure = endpoint => {
            if (https == null) { return; }
            try {
              Microsoft.AspNetCore.Hosting.ListenOptionsHttpsExtensions.UseHttps(endpoint, https);
            } catch (System.Exception e) {   // for example a certificate that is not for servers
              throw new CertificateException(e.Message);
            }
          };
          if (localhost) {
            options.ListenLocalhost((int)port, secure);
          } else if (addresses == null) {
            options.ListenAnyIP((int)port, secure);
          } else {
            foreach (var address in addresses) { options.Listen(address, (int)port, secure); }
          }
        });
        app = builder.Build();
        Microsoft.AspNetCore.Builder.RunExtensions.Run(app, listener.Receive);
        listener.app = app;
        app.StartAsync().GetAwaiter().GetResult();
        return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Success(listener);
      } catch (System.Exception e) {
        try { app?.DisposeAsync().AsTask().Wait(); } catch (System.Exception) { }
        return Std.Wrappers.Result<Plus.Http.Server.Listener, Error>.create_Failure(Fail(e));
      }
    }

    // One thread per processor at most: a pure step never waits for anything.
    public static Std.Wrappers._IResult<Plus.Http.Server.Running, Error> Run<State>(
        Plus.Http.Server.Listener listener,
        System.Func<State, DRequest, _System._ITuple2<State, DResponse>> step, State initial) {
      return Work(listener, new Machine<State>(step, initial).Handle, System.Environment.ProcessorCount);
    }

    public static Error RunHandler(
        Plus.Http.Server.Listener listener, Plus.Http.Server.Handler handler, System.Numerics.BigInteger threads) {
      var started = Work(listener, handler.Handle, threads > int.MaxValue ? int.MaxValue : (int)threads);
      if (started.is_Failure) { return started.dtor_error; }
      started.dtor_value.WaitForSignal();
      started.dtor_value.Finish();
      return Plus.Http.Server.Error.create_Stopped();
    }

    // An exception of `program` (a failed `expect`) ends the process, like anywhere else in a program.
    public static Std.Wrappers._IResult<T, Error> RunHandlerWhile<T>(
        Plus.Http.Server.Listener listener, Plus.Http.Server.Handler handler, System.Numerics.BigInteger threads,
        Plus.Http.Server.Program<T> program) {
      var started = Work(listener, handler.Handle, threads > int.MaxValue ? int.MaxValue : (int)threads);
      if (started.is_Failure) { return Std.Wrappers.Result<T, Error>.create_Failure(started.dtor_error); }
      var result = program.Run();
      started.dtor_value.Finish();
      return Std.Wrappers.Result<T, Error>.create_Success(result);
    }

    private static Std.Wrappers._IResult<Plus.Http.Server.Running, Error> Work(
        Plus.Http.Server.Listener listener, System.Func<DRequest, DResponse> handle, int mostThreads) {
      try {
        listener.workers = new Workers(listener, handle, System.Math.Max(1, mostThreads));
        return Std.Wrappers.Result<Plus.Http.Server.Running, Error>.create_Success(
          new Plus.Http.Server.Running { listener = listener });
      } catch (System.Exception e) {   // no thread at all
        listener.Stop();
        return Std.Wrappers.Result<Plus.Http.Server.Running, Error>.create_Failure(Fail(e));
      }
    }
  }

  // The threads that take exchanges from a listener and answer them with `handle`. A thread is added
  // whenever there are more requests than threads, up to a limit; they end when the listener stops.
  internal sealed class Workers {
    // Dafny functions recurse where C# would loop, so workers get more than the default 1.5 MB.
    // The memory is only used when the stack grows.
    private const int StackBytes = 64 * 1024 * 1024;

    private readonly Plus.Http.Server.Listener listener;
    private readonly System.Func<DRequest, DResponse> handle;
    private readonly int most;
    private readonly System.Collections.Generic.List<System.Threading.Thread> threads =
      new System.Collections.Generic.List<System.Threading.Thread>();

    public Workers(Plus.Http.Server.Listener listener, System.Func<DRequest, DResponse> handle, int most) {
      this.listener = listener;
      this.handle = handle;
      this.most = most;
      lock (threads) { Add(); }   // the new thread calls Grow at once
    }

    // Only while holding the lock on `threads`.
    private void Add() {
      var thread = new System.Threading.Thread(Work, StackBytes) { IsBackground = true };
      thread.Start();
      threads.Add(thread);
    }

    // Called after a request was added to `waiting`.
    public void Grow() {
      if (System.Threading.Volatile.Read(ref listener.unfinished) <= threads.Count || threads.Count >= most) { return; }
      lock (threads) {
        try {
          while (threads.Count < most && threads.Count < System.Threading.Volatile.Read(ref listener.unfinished)) { Add(); }
        } catch (System.Exception) { }   // the threads there are will do it
      }
    }

    private void Work() {
      Grow();   // for what arrived before there were workers
      foreach (var exchange in listener.waiting.GetConsumingEnumerable()) {
        try {
          if (exchange.ClientLeft) {   // nobody would see the result
            exchange.Refuse(500, "");
          } else {
            exchange.Reply(handle(exchange.Request()));
          }
        } catch (System.Exception e) {   // a failed `expect`, out of memory: this request fails, the server goes on
          exchange.Refuse(500, "Internal Server Error\n");
          Report(exchange, e);
        } finally {
          System.Threading.Interlocked.Decrement(ref listener.unfinished);
        }
      }
    }

    // One line, so that nothing in it can pass for another one.
    private static void Report(Plus.Http.Server.Exchange exchange, System.Exception e) {
      try {
        var line = "a handler failed: " + exchange.Line + ": " + e.Message;
        var text = new System.Text.StringBuilder(line.Length + 1);
        foreach (char c in line) { text.Append(char.IsControl(c) ? '?' : c); }
        System.Console.Error.Write(text.Append('\n').ToString());
      } catch (System.Exception) { }   // standard error is closed
    }

    // Returns when every handler has returned. Called after the listener stopped.
    public void Join() {
      System.Threading.Thread[] all;
      lock (threads) { all = threads.ToArray(); }
      foreach (var thread in all) { thread.Join(); }
    }
  }

  // The state of a server and its pure step function, called from any number of threads.
  //
  // `step` is evaluated on a snapshot of the state. If it does not change the state, its response is
  // correct at the moment the snapshot was read. If it does, the new state is stored only when the
  // snapshot is still the current state; otherwise `step` is evaluated again, now holding the lock.
  // So requests take effect one at a time, each between its arrival and its answer.
  internal sealed class Machine<State> {
    private sealed class Snapshot {
      public readonly State State;
      public Snapshot(State state) { State = state; }
    }

    private readonly System.Func<State, Plus.Http.Message._IRequest, _System._ITuple2<State, Plus.Http.Message._IResponse>> step;
    private readonly object writing = new object();
    private volatile Snapshot current;

    public Machine(
        System.Func<State, Plus.Http.Message._IRequest, _System._ITuple2<State, Plus.Http.Message._IResponse>> step,
        State initial) {
      this.step = step;
      this.current = new Snapshot(initial);
    }

    // May answer false for equal states (comparing them could be slow); that only costs the lock.
    private static bool Same(State a, State b) {
      return typeof(State).IsValueType
        ? System.Collections.Generic.EqualityComparer<State>.Default.Equals(a, b)
        : object.ReferenceEquals(a, b);
    }

    public Plus.Http.Message._IResponse Handle(Plus.Http.Message._IRequest request) {
      var before = current;
      var result = step(before.State, request);
      if (Same(before.State, result.dtor__0)) { return result.dtor__1; }
      lock (writing) {
        if (current != before) { result = step(current.State, request); }
        current = new Snapshot(result.dtor__0);
        return result.dtor__1;
      }
    }
  }
}

// The other half of the classes Dafny generates for `Listener`, `Exchange` and `Running`.
namespace Plus.Http.Server {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;
  using HttpContext = Microsoft.AspNetCore.Http.HttpContext;

  public partial class Listener {
    private static readonly System.TimeSpan StopTimeout = System.TimeSpan.FromSeconds(5);

    internal Microsoft.AspNetCore.Builder.WebApplication app;
    internal int maxRequests, bodyTimeout;
    internal volatile Plus.Http.Workers workers;   // null: the program calls Accept
    internal int unfinished;   // requests waiting for a worker or being handled by one
    internal readonly System.Collections.Concurrent.BlockingCollection<Exchange> waiting =
      new System.Collections.Concurrent.BlockingCollection<Exchange>();
    private readonly System.Threading.ManualResetEventSlim stopped = new System.Threading.ManualResetEventSlim();
    private int held;       // requests between Receive's first and last line
    private int stopping;   // 1 once Stop was called

    // Handles one request from its headers to the end of its response; runs on the thread pool, for
    // many requests at the same time. An exception that leaves it (a client that breaks the protocol
    // or goes away) ends that request only: Kestrel answers with the matching 4xx or closes.
    internal async System.Threading.Tasks.Task Receive(HttpContext context) {
      try {
        if (System.Threading.Interlocked.Increment(ref held) > maxRequests) {
          await Exchange.Send(context, Answer.Text(503, "Too many requests at the same time\n", true));
          return;
        }
        byte[] body;
        try {
          body = await ReadBody(context);
        } catch (Microsoft.AspNetCore.Http.BadHttpRequestException e) when (e.StatusCode == 413) {
          await Exchange.Send(context, Answer.Text(413, "Payload Too Large\n", true));
          return;
        } catch (System.OperationCanceledException) when (!context.RequestAborted.IsCancellationRequested) {
          await Exchange.Send(context, Answer.Text(408, "Request Timeout\n", true));
          return;
        }
        var exchange = new Exchange(context, body);
        if (!Offer(exchange)) {
          exchange.Refuse(503, "The server is stopping\n");
        }
        await Exchange.Send(context, await exchange.answer.Task);
      } finally {
        System.Threading.Interlocked.Decrement(ref held);
      }
    }

    private bool Offer(Exchange exchange) {
      try {
        System.Threading.Interlocked.Increment(ref unfinished);
        waiting.Add(exchange);
        workers?.Grow();
        return true;
      } catch (System.InvalidOperationException) {   // CompleteAdding was called
        return false;
      }
    }

    // Kestrel throws BadHttpRequestException (413) when the body exceeds MaxRequestBodySize.
    // Throws OperationCanceledException after bodyTimeout. The buffer grows with what arrives, not with
    // the announced Content-Length: announcing is free for the client.
    private async System.Threading.Tasks.Task<byte[]> ReadBody(HttpContext context) {
      if (context.Request.ContentLength == 0) { return System.Array.Empty<byte>(); }
      using (var deadline = System.Threading.CancellationTokenSource.CreateLinkedTokenSource(context.RequestAborted)) {
        deadline.CancelAfter(bodyTimeout);
        var all = new System.IO.MemoryStream();
        await context.Request.Body.CopyToAsync(all, deadline.Token);
        return all.ToArray();
      }
    }

    public Std.Wrappers._IResult<Exchange, _IError> Accept() {
      try {
        Exchange exchange;
        if (waiting.TryTake(out exchange, System.Threading.Timeout.Infinite)) {
          return Std.Wrappers.Result<Exchange, _IError>.create_Success(exchange);
        }
        return Std.Wrappers.Result<Exchange, _IError>.create_Failure(Error.create_Stopped());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Exchange, _IError>.create_Failure(Plus.Http.ServerExterns.Fail(e));
      }
    }

    public void Stop() {
      if (System.Threading.Interlocked.Exchange(ref stopping, 1) == 1) {
        Wait();
        return;
      }
      try {
        if (workers == null) {   // nobody will accept these any more
          RefuseWaiting();
        }
        using (var timeout = new System.Threading.CancellationTokenSource(StopTimeout)) {
          app.StopAsync(timeout.Token).GetAwaiter().GetResult();
        }
      } catch (System.Exception) { }
      RefuseWaiting();   // what is left after the timeout; the workers end now
      try { app.DisposeAsync().AsTask().Wait(StopTimeout); } catch (System.Exception) { }
      stopped.Set();
    }

    private void RefuseWaiting() {
      waiting.CompleteAdding();
      Exchange exchange;
      while (waiting.TryTake(out exchange)) { exchange.Refuse(503, "The server is stopping\n"); }
    }

    internal void Wait() {
      stopped.Wait();
    }

    internal void WaitForSignal() {
      using (var asked = new System.Threading.ManualResetEvent(false)) {
        var signals = new System.Collections.Generic.List<System.Runtime.InteropServices.PosixSignalRegistration>();
        System.Action<System.Runtime.InteropServices.PosixSignalContext> ask = context => {
          context.Cancel = true;   // the signal does not end the process
          try { asked.Set(); } catch (System.ObjectDisposedException) { }
        };
        try {
          signals.Add(System.Runtime.InteropServices.PosixSignalRegistration.Create(
            System.Runtime.InteropServices.PosixSignal.SIGTERM, ask));
          signals.Add(System.Runtime.InteropServices.PosixSignalRegistration.Create(
            System.Runtime.InteropServices.PosixSignal.SIGINT, ask));
        } catch (System.Exception) { }   // no such signals here: they do what they always do
        System.Threading.WaitHandle.WaitAny(new[] { stopped.WaitHandle, asked });
        foreach (var signal in signals) { signal.Dispose(); }   // from now on, a signal ends the process
      }
    }
  }

  public partial class Running {
    internal Listener listener;
    // `listener` is null when the program wrote `new Server.Running` instead of calling Start.
    public void Stop() { listener?.Stop(); }
    public void Wait() { listener?.Wait(); }
    public void WaitForSignal() { listener?.WaitForSignal(); }
    public void Finish() {
      Stop();
      listener?.workers?.Join();
    }
  }

  internal sealed class Answer {
    public int Status;
    public System.Collections.Generic.List<System.Collections.Generic.KeyValuePair<string, string>> Headers =
      new System.Collections.Generic.List<System.Collections.Generic.KeyValuePair<string, string>>();
    public byte[] Body;
    public bool Close;   // close the connection afterwards: the request was not read to its end

    public static Answer Text(int status, string text, bool close = false) {
      var answer = new Answer { Status = status, Body = System.Text.Encoding.ASCII.GetBytes(text), Close = close };
      answer.Headers.Add(new System.Collections.Generic.KeyValuePair<string, string>("Content-Type", "text/plain"));
      return answer;
    }
  }

  public partial class Exchange {
    private readonly string verb, target;
    private readonly System.Collections.Generic.List<DHeader> headers;
    private readonly DBytes body;
    private readonly System.Threading.CancellationToken aborted;
    // Continuations run on the thread pool, never inside the program's call to Reply.
    internal readonly System.Threading.Tasks.TaskCompletionSource<Answer> answer =
      new System.Threading.Tasks.TaskCompletionSource<Answer>(
        System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);

    internal Exchange(HttpContext context, byte[] body) {
      verb = context.Request.Method;
      target = Target(context);
      headers = new System.Collections.Generic.List<DHeader>();
      foreach (var header in context.Request.Headers) {
        foreach (var value in header.Value) { headers.Add(Plus.Http.HttpInterop.Header(header.Key, value)); }
      }
      this.body = Dafny.Sequence<byte>.FromArray(body);
      aborted = context.RequestAborted;
    }

    // "/path?query" exactly as the client sent it: still percent-encoded, nothing normalized.
    private static string Target(HttpContext context) {
      var raw = context.Features.Get<Microsoft.AspNetCore.Http.Features.IHttpRequestFeature>()?.RawTarget;
      if (string.IsNullOrEmpty(raw)) { return "/"; }
      int scheme = raw.StartsWith('/') ? -1 : raw.IndexOf("://", System.StringComparison.Ordinal);
      if (scheme < 0) { return raw; }
      int path = raw.IndexOfAny(new[] { '/', '?' }, scheme + 3);   // absolute form, "http://host/path?query"
      if (path < 0) { return "/"; }
      return raw[path] == '/' ? raw.Substring(path) : "/" + raw.Substring(path);
    }

    public DString Verb() {
      return Plus.Http.HttpInterop.ToDafny(verb);
    }

    public DString Path() {
      int q = target.IndexOf('?');
      return Plus.Http.HttpInterop.ToDafny(q < 0 ? target : target.Substring(0, q));
    }

    public DString Query() {
      int q = target.IndexOf('?');
      return Plus.Http.HttpInterop.ToDafny(q < 0 ? "" : target.Substring(q + 1));
    }

    public Dafny.ISequence<DHeader> Headers() {
      return Plus.Http.HttpInterop.Headers(headers);
    }

    public DBytes Body() {
      return body;
    }

    // For a log: without the query, which can hold secrets.
    internal string Line {
      get {
        int q = target.IndexOf('?');
        return verb + " " + (q < 0 ? target : target.Substring(0, q));
      }
    }

    internal bool ClientLeft {
      get { return aborted.IsCancellationRequested; }
    }

    internal void Refuse(int status, string text) {
      answer.TrySetResult(Answer.Text(status, text));
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Respond(
        System.Numerics.BigInteger status, Dafny.ISequence<DHeader> responseHeaders, DBytes responseBody) {
      try {
        var a = new Answer();
        a.Status = status < 200 || status > 999 ? 500 : (int)status;   // 1xx is not a final response
        foreach (var header in responseHeaders.CloneAsArray()) {
          var name = Plus.Http.HttpInterop.ToNet(header.dtor__0);
          // The framing headers are ours: the body is always sent with its exact length.
          if (name.Equals("Content-Length", System.StringComparison.OrdinalIgnoreCase)
              || name.Equals("Transfer-Encoding", System.StringComparison.OrdinalIgnoreCase)) { continue; }
          a.Headers.Add(new System.Collections.Generic.KeyValuePair<string, string>(
            name, Plus.Http.HttpInterop.ToNet(header.dtor__1)));
        }
        a.Body = responseBody.CloneAsArray();
        bool lost = ClientLeft;   // asked first: a client may well leave once it has the response
        if (!answer.TrySetResult(a)) {
          return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Error.create_AlreadyAnswered());
        }
        return lost
          ? Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Error.create_ConnectionLost())
          : Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        Refuse(500, "Internal Server Error\n");   // the client must not wait for ever
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.Http.ServerExterns.Fail(e));
      }
    }

    internal static async System.Threading.Tasks.Task Send(HttpContext context, Answer answer) {
      var response = context.Response;
      try {
        SetHead(response, answer);
      } catch (System.Exception) {   // a header name or value that HTTP does not allow
        response.Headers.Clear();
        answer = Answer.Text(500, "Internal Server Error\n");
        SetHead(response, answer);
      }
      int code = answer.Status;
      if (code == 204 || code == 304) { return; }
      response.ContentLength = code == 205 ? 0 : answer.Body.Length;
      if (code == 205 || context.Request.Method == "HEAD") { return; }
      await response.Body.WriteAsync(answer.Body, 0, answer.Body.Length, context.RequestAborted);
    }

    private static void SetHead(Microsoft.AspNetCore.Http.HttpResponse response, Answer answer) {
      response.StatusCode = answer.Status;
      foreach (var header in answer.Headers) {
        Microsoft.AspNetCore.Http.HeaderDictionaryExtensions.Append(response.Headers, header.Key, header.Value);
      }
      if (answer.Close && response.HttpContext.Request.Protocol.StartsWith("HTTP/1", System.StringComparison.Ordinal)) {
        response.Headers["Connection"] = "close";
      }
    }
  }
}
