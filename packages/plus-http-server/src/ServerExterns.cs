// Externs of Plus.Http.Server (Server.dfy), over Kestrel (ASP.NET Core).
// No exception leaves this file.
//
// Threads: Kestrel receives requests and sends responses on the .NET thread pool, asynchronously.
// Between the two, each request is an Exchange in `Listener.waiting`, taken either by the program
// (Accept) or by Workers, the threads that run handlers. An Exchange holds copies of the request's data, so
// it stays usable after its response was sent.
// A live request (Server.Live) does not go there: it gets a thread of its own, which uses its HttpContext
// through a Stream or a Socket while Receive waits for the end of the handler.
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

    // The time of the file that is open, not of what has its name by now.
    public static void Modified(Plus.Files.ByteReader file, out bool known, out System.Numerics.BigInteger milliseconds) {
      try {
        var time = System.IO.File.GetLastWriteTimeUtc(((System.IO.FileStream)file.stream).SafeFileHandle);
        known = true;
        milliseconds = new System.DateTimeOffset(time, System.TimeSpan.Zero).ToUnixTimeMilliseconds();
      } catch (System.Exception) {
        known = false;
        milliseconds = System.Numerics.BigInteger.Zero;
      }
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
        System.Numerics.BigInteger maxRequests, bool isLive, System.Func<DRequest, bool, Plus.Http.Server._IFound> find) {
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
          // The resolver does not take "0.0.0.0" and "::", which mean every address.
          addresses = System.Net.IPAddress.TryParse(name, out var address) ? new[] { address } : System.Net.Dns.GetHostAddresses(name);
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
        listener.maxMessageBytes = maxBodyBytes > int.MaxValue ? int.MaxValue : (int)maxBodyBytes;
        listener.live = isLive ? new Live(listener, find) : null;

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
        if (isLive) {
          Microsoft.AspNetCore.Builder.WebSocketMiddlewareExtensions.UseWebSockets(
            app, new Microsoft.AspNetCore.Builder.WebSocketOptions { KeepAliveInterval = System.TimeSpan.FromSeconds(30) });
        }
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
        Plus.Http.Server.Listener listener, Plus.Http.Handling.Handler handler, System.Numerics.BigInteger threads) {
      var started = Work(listener, handler.Handle, threads > int.MaxValue ? int.MaxValue : (int)threads);
      if (started.is_Failure) { return started.dtor_error; }
      started.dtor_value.WaitForSignal();
      started.dtor_value.Finish();
      return Plus.Http.Server.Error.create_Stopped();
    }

    // An exception of `program` (a failed `expect`) ends the process, like anywhere else in a program.
    public static Std.Wrappers._IResult<T, Error> RunHandlerWhile<T>(
        Plus.Http.Server.Listener listener, Plus.Http.Handling.Handler handler, System.Numerics.BigInteger threads,
        Plus.Http.Server.Program<T> program) {
      var started = Work(listener, handler.Handle, threads > int.MaxValue ? int.MaxValue : (int)threads);
      if (started.is_Failure) { return Std.Wrappers.Result<T, Error>.create_Failure(started.dtor_error); }
      var result = program.Run();
      started.dtor_value.FinishSoon();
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

  // The threads that take exchanges from a listener and answer them with `handle`; they end when the listener stops.
  //
  // How many: two for each processor as soon as there are requests for them. More threads help only when handlers wait for
  // something, such as a database elsewhere; when they compute, more threads just take turns, and every answer is later. So while
  // requests are waiting, there is a look every 50 ms: when this program did not keep even half of the processors busy since the last
  // one, there are twice as many threads from then on, up to the limit.
  internal sealed class Workers {
    // Dafny functions recurse where C# would loop, so workers get more than the default 1.5 MB.
    // The memory is only used when the stack grows.
    private const int StackBytes = 64 * 1024 * 1024;

    private readonly Plus.Http.Server.Listener listener;
    private readonly System.Func<DRequest, DResponse> handle;
    private readonly int most, atOnce;
    private readonly System.Collections.Generic.List<System.Threading.Thread> threads =
      new System.Collections.Generic.List<System.Threading.Thread>();

    private const int Pause = 50;             // milliseconds
    private readonly System.Threading.Timer timer;
    private int isLooking;                    // 1: the timer is on
    private long timeBefore, computedBefore;  // milliseconds: at the last look, and what the processors did for this program until then

    public Workers(Plus.Http.Server.Listener listener, System.Func<DRequest, DResponse> handle, int most) {
      this.listener = listener;
      this.handle = handle;
      this.most = most;
      atOnce = System.Math.Min(most, 2 * System.Environment.ProcessorCount);
      timer = new System.Threading.Timer(_ => Look(), null, System.Threading.Timeout.Infinite, System.Threading.Timeout.Infinite);
      lock (threads) { Add(); }   // the new thread calls Grow at once
    }

    // Only while holding the lock on `threads`.
    private bool Add() {
      try {
        var thread = new System.Threading.Thread(Work, StackBytes) { IsBackground = true };
        thread.Start();
        threads.Add(thread);
        return true;
      } catch (System.Exception) when (threads.Count > 0) {   // the threads there are will do it
        return false;
      }
    }

    // Called after a request was added to `waiting`.
    public void Grow() {
      if (!TooFew(most)) { return; }
      if (threads.Count < atOnce) {
        lock (threads) { while (TooFew(atOnce) && Add()) { } }
      }
      if (TooFew(most) && System.Threading.Interlocked.Exchange(ref isLooking, 1) == 0) {
        Remember();
        timer.Change(Pause, System.Threading.Timeout.Infinite);
      }
    }

    private bool TooFew(int limit) {
      return threads.Count < limit && threads.Count < System.Threading.Volatile.Read(ref listener.unfinished)
        && !listener.waiting.IsCompleted;
    }

    private void Remember() {
      timeBefore = System.Environment.TickCount64;
      computedBefore = Computed();
    }

    private static long Computed() {
      try {
        using var self = System.Diagnostics.Process.GetCurrentProcess();
        return (long)self.TotalProcessorTime.TotalMilliseconds;
      } catch (System.Exception) {   // unknown: as if it did nothing
        return 0;
      }
    }

    private void Look() {
      long possible = (System.Environment.TickCount64 - timeBefore) * System.Environment.ProcessorCount;
      if (TooFew(most) && (Computed() - computedBefore) * 2 < possible) {
        lock (threads) {
          int wanted = System.Math.Min(most, 2 * threads.Count);
          while (threads.Count < wanted && Add()) { }
        }
      }
      if (TooFew(most)) {
        Remember();
        timer.Change(Pause, System.Threading.Timeout.Infinite);
      } else {
        System.Threading.Interlocked.Exchange(ref isLooking, 0);
        Grow();   // for a request that came since the line before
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

    // The methods in which an exception came up, without those of .NET itself: "Name.Space.Method; ...". A failed
    // `expect` has its file and line in the message; for anything else, this is what there is to go by.
    internal static string Origin(System.Exception e) {
      if (e is Dafny.HaltException || e.StackTrace == null) { return ""; }
      var places = new System.Collections.Generic.List<string>();
      foreach (var frame in e.StackTrace.Split('\n')) {
        var place = frame.Trim();
        if (!place.StartsWith("at ", System.StringComparison.Ordinal)
            || place.StartsWith("at System.", System.StringComparison.Ordinal)
            || place.StartsWith("at Microsoft.", System.StringComparison.Ordinal)) { continue; }
        places.Add(place);
        if (places.Count == 3) { break; }
      }
      return " (" + e.GetType().Name + (places.Count > 0 ? " " + string.Join("; ", places) : "") + ")";
    }

    // One line, so that nothing in it can pass for another one.
    internal static void Report(Plus.Http.Server.Exchange exchange, System.Exception e) {
      while (e is System.TypeInitializationException && e.InnerException != null) { e = e.InnerException; }   // a constant that halts
      Complain("a handler failed: " + exchange.Line + ": " + e.Message + Origin(e));
    }

    internal static void Complain(string line) {
      try {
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

  // The requests of live handlers: each has a thread of its own.
  internal sealed class Live {
    private const int StackBytes = 16 * 1024 * 1024;   // as for Workers; there can be many more of these

    private readonly Plus.Http.Server.Listener listener;
    private readonly System.Func<DRequest, bool, Plus.Http.Server._IFound> find;
    private readonly System.Collections.Generic.HashSet<System.Threading.Thread> threads =
      new System.Collections.Generic.HashSet<System.Threading.Thread>();
    private readonly System.Collections.Generic.HashSet<Plus.Http.WebSocket.Socket> sockets =
      new System.Collections.Generic.HashSet<Plus.Http.WebSocket.Socket>();
    private readonly System.Threading.CancellationTokenSource stopping = new System.Threading.CancellationTokenSource();

    public Live(Plus.Http.Server.Listener listener, System.Func<DRequest, bool, Plus.Http.Server._IFound> find) {
      this.listener = listener;
      this.find = find;
    }

    // How a handler ended: with an answer that is still to be sent, with one that was sent (null), or in the middle.
    private sealed class Broken : System.Exception { }

    // Handles the request if it is for a live handler, and returns when it is over. False: it is for somebody else.
    public async System.Threading.Tasks.Task<bool> Receive(Microsoft.AspNetCore.Http.HttpContext context) {
      var exchange = new Plus.Http.Server.Exchange(context, System.Array.Empty<byte>());
      var request = exchange.Request();
      var found = find(request, context.WebSockets.IsWebSocketRequest);
      if (found.is_Ordinary) { return false; }
      if (found.is_Refused) {
        await Plus.Http.Server.Exchange.Send(context, Plus.Http.Server.Answer.Of(found.dtor_response));
        return true;
      }
      var over = new System.Threading.Tasks.TaskCompletionSource<Plus.Http.Server.Answer>(
        System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
      System.Threading.Thread thread = null;
      thread = new System.Threading.Thread(() => {
        try {
          over.TrySetResult(found.is_ForStream ? Stream(context, exchange, request, found) : Talk(context, exchange, request, found));
        } catch (Broken e) {
          over.TrySetException(e);
        } catch (System.Exception e) {
          Workers.Report(exchange, e);
          over.TrySetResult(Plus.Http.Server.Answer.Text(500, "Internal Server Error\n", true));
        } finally {
          lock (threads) { threads.Remove(thread); }
        }
      }, StackBytes) { IsBackground = true };
      bool started = false;
      lock (threads) {
        if (!stopping.IsCancellationRequested) {
          try {
            thread.Start();
            threads.Add(thread);
            started = true;
          } catch (System.Exception) { }   // no memory for a thread
        }
      }
      if (!started) {
        await Plus.Http.Server.Exchange.Send(context, Plus.Http.Server.Answer.Text(503, "The server is stopping, or full\n", true));
        return true;
      }
      try {
        var answer = await over.Task;
        if (answer != null) { await Plus.Http.Server.Exchange.Send(context, answer); }
      } catch (Broken) {
        context.Abort();
      }
      return true;
    }

    private Plus.Http.Server.Answer Stream(
        Microsoft.AspNetCore.Http.HttpContext context, Plus.Http.Server.Exchange exchange, DRequest request,
        Plus.Http.Server._IFound found) {
      var stream = new Plus.Http.Server.Stream(
        context, listener.bodyTimeout, stopping.Token,
        found.dtor_maxBodyBytes.is_Some ? found.dtor_maxBodyBytes.dtor_value : (System.Numerics.BigInteger?)null);
      try {
        var response = found.dtor_streamHandler.Handle(request, found.dtor_parameters, stream);
        if (stream.Started && (response.is_None || stream.HeadOnly)) { return null; }
        if (response.is_None) {
          throw new System.InvalidOperationException("the handler of the stream gave no response");
        }
        if (stream.Started) { throw new Broken(); }
        return Plus.Http.Server.Answer.Of(response.dtor_value);
      } catch (System.Exception e) when (!(e is Broken) && stream.Started) {
        Workers.Report(exchange, e);
        throw new Broken();
      } finally {
        stream.End();
      }
    }

    private Plus.Http.Server.Answer Talk(
        Microsoft.AspNetCore.Http.HttpContext context, Plus.Http.Server.Exchange exchange, DRequest request,
        Plus.Http.Server._IFound found) {
      var refusal = found.dtor_socketHandler.Refuse(request, found.dtor_parameters);
      if (refusal.is_Some) { return Plus.Http.Server.Answer.Of(refusal.dtor_value); }
      System.Net.WebSockets.WebSocket accepted;
      try {
        accepted = context.WebSockets.AcceptWebSocketAsync().GetAwaiter().GetResult();
      } catch (System.Exception) {   // the client left, or its key is not one
        if (context.Response.HasStarted) { throw new Broken(); }
        return Plus.Http.Server.Answer.Text(400, "Bad Request\n", true);
      }
      var socket = new Plus.Http.WebSocket.Socket(accepted, listener.maxMessageBytes);
      lock (sockets) { sockets.Add(socket); }
      if (stopping.IsCancellationRequested) { socket.GoAway(); }
      try {
        found.dtor_socketHandler.Handle(request, found.dtor_parameters, socket);
        socket.Close(1000, "");
      } catch (System.Exception e) {
        Workers.Report(exchange, e);
        socket.Close(1011, "Internal Server Error");
      } finally {
        lock (sockets) { sockets.Remove(socket); }
      }
      return null;
    }

    // Tells everybody that the server stops, and does not wait for them.
    public void Stop() {
      lock (threads) { stopping.Cancel(); }
      Plus.Http.WebSocket.Socket[] all;
      lock (sockets) { all = System.Linq.Enumerable.ToArray(sockets); }
      foreach (var socket in all) { socket.GoAway(); }
    }

    // Returns when every handler has returned. Called after Stop.
    public void Join() {
      System.Threading.Thread[] all;
      lock (threads) { all = System.Linq.Enumerable.ToArray(threads); }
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
    // After a signal: as other servers for .NET, and as long as Kubernetes and Docker's tools wait before they end a process.
    private static readonly System.TimeSpan FinishTimeout = System.TimeSpan.FromSeconds(30);

    internal Microsoft.AspNetCore.Builder.WebApplication app;
    internal int maxRequests, bodyTimeout, maxMessageBytes;
    internal Plus.Http.Live live;              // null: there is nothing live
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
        if (live != null && await live.Receive(context)) { return; }
        byte[] body;
        try {
          body = await ReadBody(context);
        } catch (Microsoft.AspNetCore.Http.BadHttpRequestException e) when (e.StatusCode == 413) {
          await Exchange.Send(context, Answer.Text(413, "Payload Too Large\n", true));
          return;
        } catch (System.OperationCanceledException) when (!context.RequestAborted.IsCancellationRequested) {
          await Exchange.Send(context, Answer.Text(408, "Request Timeout\n", true));
          return;
        } catch (System.IO.IOException e) when (e is not Microsoft.AspNetCore.Http.BadHttpRequestException
                                                && !context.RequestAborted.IsCancellationRequested) {   // the size of a piece is no size
          await Exchange.Send(context, Answer.Text(400, "Bad Request\n", true));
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

    private const int FirstBody = 1 << 14;

    // Kestrel throws BadHttpRequestException (413) when the body exceeds MaxRequestBodySize.
    // Throws OperationCanceledException after bodyTimeout. The buffer grows with what arrives, not with
    // the announced Content-Length: announcing is free for the client.
    private async System.Threading.Tasks.Task<byte[]> ReadBody(HttpContext context) {
      // Most requests have no body, and a buffer for each of them would be a sixth of the time of a small one.
      var detection = context.Features.Get<Microsoft.AspNetCore.Http.Features.IHttpRequestBodyDetectionFeature>();
      if (context.Request.ContentLength == 0 || detection != null && !detection.CanHaveBody) { return System.Array.Empty<byte>(); }
      using (var deadline = System.Threading.CancellationTokenSource.CreateLinkedTokenSource(context.RequestAborted)) {
        deadline.CancelAfter(bodyTimeout);
        long expected = System.Math.Min(context.Request.ContentLength ?? long.MaxValue, System.Array.MaxLength);
        var all = new byte[System.Math.Min(expected, FirstBody)];
        int length = 0;
        while (true) {
          int count = await context.Request.Body.ReadAsync(new System.Memory<byte>(all, length, all.Length - length), deadline.Token);
          length += count;
          if (count == 0 || length == context.Request.ContentLength) { break; }
          if (length == System.Array.MaxLength) { throw new Microsoft.AspNetCore.Http.BadHttpRequestException("", 413); }
          // Never more than the announced length, if there is one: the last buffer is then the body, and not copied once more.
          if (length == all.Length) { System.Array.Resize(ref all, (int)System.Math.Min(expected, 4L * length)); }
        }
        if (length < all.Length) { System.Array.Resize(ref all, length); }
        return all;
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

    public void Stop() { StopWithin(StopTimeout); }
    internal void Finish() { StopWithin(FinishTimeout); }

    private void StopWithin(System.TimeSpan limit) {
      if (System.Threading.Interlocked.Exchange(ref stopping, 1) == 1) {
        Wait();
        return;
      }
      try {
        live?.Stop();
        if (workers == null) {   // nobody will accept these any more
          RefuseWaiting();
        }
        using (var timeout = new System.Threading.CancellationTokenSource(limit)) {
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
      listener?.Finish();
      Join();
    }
    // The program itself is done, and nobody else wants anything from it: no longer than Stop.
    internal void FinishSoon() {
      listener?.Stop();
      Join();
    }
    private void Join() {
      listener?.workers?.Join();
      listener?.live?.Join();
    }
  }

  internal sealed class Answer {
    public int Status;
    public System.Collections.Generic.List<System.Collections.Generic.KeyValuePair<string, string>> Headers =
      new System.Collections.Generic.List<System.Collections.Generic.KeyValuePair<string, string>>();
    public byte[] Body;
    public string Problem;   // why this is not what the handler wanted to send
    public bool Close;   // close the connection afterwards: the request was not read to its end

    public static Answer Of(System.Numerics.BigInteger status, Dafny.ISequence<DHeader> headers, DBytes body) {
      var answer = new Answer();
      bool final = status >= 200 && status <= 999;   // 1xx is not a final response
      answer.Status = final ? (int)status : 500;
      if (!final) { answer.Problem = status + " is no status to answer with"; }
      foreach (var header in Plus.Http.HttpInterop.Read(headers)) {
        var name = Plus.Http.HttpInterop.ToNet(header.dtor__0);
        // The framing headers are ours: the body is always sent with its exact length.
        if (name.Equals("Content-Length", System.StringComparison.OrdinalIgnoreCase)
            || name.Equals("Transfer-Encoding", System.StringComparison.OrdinalIgnoreCase)) { continue; }
        answer.Headers.Add(new System.Collections.Generic.KeyValuePair<string, string>(
          name, Plus.Http.HttpInterop.ToNet(header.dtor__1)));
      }
      answer.Body = Plus.Http.HttpInterop.Read(body);
      return answer;
    }

    public static Answer Of(Plus.Http.Message._IResponse response) {
      return Of(response.dtor_status, response.dtor_headers, response.dtor_body);
    }

    public static Answer Text(int status, string text, bool close = false) {
      var answer = new Answer { Status = status, Body = System.Text.Encoding.ASCII.GetBytes(text), Close = close };
      answer.Headers.Add(new System.Collections.Generic.KeyValuePair<string, string>("Content-Type", "text/plain"));
      return answer;
    }
  }

  public partial class Exchange {
    private readonly string verb, target, client;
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
      this.body = Plus.Http.HttpInterop.Own(body);
      aborted = context.RequestAborted;
      var address = context.Connection.RemoteIpAddress;
      client = address == null ? "" : (address.IsIPv4MappedToIPv6 ? address.MapToIPv4() : address).ToString();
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

    public DString Client() {
      return Plus.Http.HttpInterop.ToDafny(client);
    }

    // For a log: without the query, which can hold secrets.
    internal string Line { get { return LineOf(verb, target); } }
    private static string LineOf(string verb, string target) {
      int q = target.IndexOf('?');
      return verb + " " + (q < 0 ? target : target.Substring(0, q));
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
        var a = Answer.Of(status, responseHeaders, responseBody);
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
      } catch (System.Exception e) {   // a header name or value that HTTP does not allow
        response.Headers.Clear();
        answer = Answer.Text(500, "Internal Server Error\n");
        answer.Problem = e.Message;
        SetHead(response, answer);
      }
      if (answer.Problem != null) {
        Plus.Http.Workers.Complain("a response cannot be sent, so it is 500: " + LineOf(context.Request.Method, Target(context)) + ": " + answer.Problem);
      }
      int code = answer.Status;
      if (code == 204 || code == 304) { return; }
      response.ContentLength = code == 205 ? 0 : answer.Body.Length;
      if (code == 205 || context.Request.Method == "HEAD") { return; }
      await response.Body.WriteAsync(answer.Body, 0, answer.Body.Length, context.RequestAborted);
    }

    internal static void SetHead(Microsoft.AspNetCore.Http.HttpResponse response, Answer answer) {
      response.StatusCode = answer.Status;
      foreach (var header in answer.Headers) {
        Microsoft.AspNetCore.Http.HeaderDictionaryExtensions.Append(response.Headers, header.Key, header.Value);
      }
      if (answer.Close && response.HttpContext.Request.Protocol.StartsWith("HTTP/1", System.StringComparison.Ordinal)) {
        response.Headers["Connection"] = "close";
      }
    }
  }

  // The other half of the class Dafny generates for `Stream`. Used by the thread of its handler; a lock makes sure that
  // nothing uses the HttpContext after the handler returned, when Kestrel may give it to another request.
  public partial class Stream {
    private readonly HttpContext context;   // null for `new Stream` in a program
    private readonly int bodyTimeout;
    private readonly System.Threading.CancellationToken stopping;
    private readonly System.Threading.CancellationTokenSource ended = new System.Threading.CancellationTokenSource();
    private readonly object use = new object();
    private readonly byte[] piece = new byte[1 << 16];
    private bool over;

    internal bool Started { get; private set; }
    internal bool HeadOnly { get; }

    internal Stream(HttpContext context, int bodyTimeout, System.Threading.CancellationToken stopping,
                    System.Numerics.BigInteger? maxBodyBytes) {
      this.context = context;
      this.bodyTimeout = bodyTimeout;
      this.stopping = stopping;
      HeadOnly = context.Request.Method == "HEAD";
      if (maxBodyBytes != null) {
        var limit = context.Features.Get<Microsoft.AspNetCore.Http.Features.IHttpMaxRequestBodySizeFeature>();
        if (limit != null && !limit.IsReadOnly) {
          limit.MaxRequestBodySize = maxBodyBytes > long.MaxValue ? long.MaxValue : (long)maxBodyBytes;
        }
      }
    }

    internal void End() {
      ended.Cancel();
      lock (use) { over = true; }
    }

    private static Std.Wrappers._IResult<DBytes, _IError> NotRead(_IError error) {
      return Std.Wrappers.Result<DBytes, _IError>.create_Failure(error);
    }

    public void AlwaysSend(Dafny.ISequence<DHeader> headers) {
      lock (use) {
        if (over || context == null || context.Response.HasStarted) { return; }
        try {
          var response = context.Response;
          response.OnStarting(() => {
            // First what is missing, then add: a name that is there twice is added twice.
            var missing = new System.Collections.Generic.List<(string, string)>();
            foreach (var header in Plus.Http.HttpInterop.Read(headers)) {
              var name = Plus.Http.HttpInterop.ToNet(header.dtor__0);
              if (!response.Headers.ContainsKey(name)) { missing.Add((name, Plus.Http.HttpInterop.ToNet(header.dtor__1))); }
            }
            foreach (var (name, value) in missing) {
              try {
                Microsoft.AspNetCore.Http.HeaderDictionaryExtensions.Append(response.Headers, name, value);
              } catch (System.Exception) { }   // not a header that HTTP allows
            }
            return System.Threading.Tasks.Task.CompletedTask;
          });
        } catch (System.Exception) { }   // the response is on its way
      }
    }

    public bool IsHead() { return context != null && HeadOnly; }

    public Std.Wrappers._IResult<DBytes, _IError> Read() {
      lock (use) {
        if (over || context == null) { return NotRead(Error.create_ConnectionLost()); }
        try {
          using (var deadline = System.Threading.CancellationTokenSource.CreateLinkedTokenSource(context.RequestAborted)) {
            deadline.CancelAfter(bodyTimeout);
            int count = context.Request.Body.ReadAsync(piece, 0, piece.Length, deadline.Token).GetAwaiter().GetResult();
            var bytes = new byte[count];
            System.Array.Copy(piece, bytes, count);
            return Std.Wrappers.Result<DBytes, _IError>.create_Success(Plus.Http.HttpInterop.Own(bytes));
          }
        } catch (Microsoft.AspNetCore.Http.BadHttpRequestException e) when (e.StatusCode == 413) {
          return NotRead(Error.create_BodyTooLarge());
        } catch (Microsoft.AspNetCore.Http.BadHttpRequestException e) when (e.StatusCode == 408) {
          return NotRead(Error.create_BodyTooSlow());
        } catch (System.OperationCanceledException) when (!context.RequestAborted.IsCancellationRequested) {
          return NotRead(Error.create_BodyTooSlow());
        } catch (System.Exception) {
          return NotRead(Error.create_ConnectionLost());
        }
      }
    }

    private static Std.Wrappers._IResult<_System._ITuple0, _IError> Failed(_IError error) {
      return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(error);
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> StartRaw(
        System.Numerics.BigInteger status, Dafny.ISequence<DHeader> headers) {
      lock (use) {
        if (over || context == null) { return Failed(Error.create_ConnectionLost()); }
        if (Started) { return Failed(Error.create_AlreadyAnswered()); }
        try {
          var answer = Answer.Of(status, headers, Dafny.Sequence<byte>.Empty);
          try {
            Exchange.SetHead(context.Response, answer);
            foreach (var header in Plus.Http.HttpInterop.Read(headers)) {
              if (Plus.Http.HttpInterop.ToNet(header.dtor__0).Equals("Content-Length", System.StringComparison.OrdinalIgnoreCase)
                  && long.TryParse(Plus.Http.HttpInterop.ToNet(header.dtor__1), System.Globalization.NumberStyles.None,
                                   System.Globalization.CultureInfo.InvariantCulture, out var length)) {
                context.Response.ContentLength = length;
              }
            }
          } catch (System.Exception) {   // a header that HTTP does not allow: nothing was sent yet
            context.Response.Headers.Clear();
            context.Response.StatusCode = 200;
            return Failed(Error.create_Other(Plus.Http.HttpInterop.ToDafny("a header has a name or value that HTTP does not allow")));
          }
          Started = true;
          context.Response.StartAsync(context.RequestAborted).GetAwaiter().GetResult();
          context.Response.Body.FlushAsync(context.RequestAborted).GetAwaiter().GetResult();
          return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
        } catch (System.Exception) {
          return Failed(Error.create_ConnectionLost());
        }
      }
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Write(DBytes bytes) {
      lock (use) {
        if (over || context == null || HeadOnly && Started) { return Failed(Error.create_ConnectionLost()); }
        try {
          Started = true;
          var all = Plus.Http.HttpInterop.Read(bytes);
          context.Response.Body.WriteAsync(all, 0, all.Length, context.RequestAborted).GetAwaiter().GetResult();
          context.Response.Body.FlushAsync(context.RequestAborted).GetAwaiter().GetResult();
          return context.RequestAborted.IsCancellationRequested
            ? Failed(Error.create_ConnectionLost())
            : Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
        } catch (System.InvalidOperationException e) {   // more than the Content-Length, or a status without a body
          return Failed(Error.create_Other(Plus.Http.HttpInterop.ToDafny(e.Message)));
        } catch (System.Exception) {
          return Failed(Error.create_ConnectionLost());
        }
      }
    }

    private const int FilePiece = 1 << 18;

    public void SendFrom(Plus.Files.ByteReader file, System.Numerics.BigInteger from, System.Numerics.BigInteger count,
                         out Dafny.ISequence<Dafny.Rune> unread, out Std.Wrappers._IResult<_System._ITuple0, _IError> result) {
      unread = Dafny.Sequence<Dafny.Rune>.Empty;
      lock (use) {
        if (over || context == null || HeadOnly && Started) { result = Failed(Error.create_ConnectionLost()); return; }
        try {
          Started = true;
          var writer = context.Response.BodyWriter;
          long left = (long)count;
          lock (file) {   // as the methods of ByteReader
            try {
              if (!from.IsZero) { file.stream.Seek((long)from, System.IO.SeekOrigin.Begin); }
            } catch (System.Exception e) {
              unread = Plus.Http.HttpInterop.ToDafny(e.Message);
              result = Failed(Error.create_ConnectionLost());
              return;
            }
            while (left > 0) {
              // The buffer of the server itself: the bytes are not copied between the file and what sends them.
              var room = writer.GetSpan(FilePiece);
              int read;
              try {
                read = file.stream.Read(room.Slice(0, (int)System.Math.Min(left, room.Length)));
              } catch (System.Exception e) {
                unread = Plus.Http.HttpInterop.ToDafny(e.Message);
                result = Failed(Error.create_ConnectionLost());
                return;
              }
              if (read == 0) { result = Failed(Error.create_ConnectionLost()); return; }   // the file became shorter
              writer.Advance(read);
              left -= read;
              var flushed = writer.FlushAsync(context.RequestAborted).AsTask().GetAwaiter().GetResult();
              if (flushed.IsCanceled || flushed.IsCompleted) { result = Failed(Error.create_ConnectionLost()); return; }
            }
          }
          result = context.RequestAborted.IsCancellationRequested
            ? Failed(Error.create_ConnectionLost())
            : Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
        } catch (System.InvalidOperationException e) {   // more than the Content-Length, or a status without a body
          result = Failed(Error.create_Other(Plus.Http.HttpInterop.ToDafny(e.Message)));
        } catch (System.Exception) {
          result = Failed(Error.create_ConnectionLost());
        }
      }
    }

    public bool Wait(System.Numerics.BigInteger milliseconds) {
      try {
        System.Threading.CancellationToken aborted;
        lock (use) {
          if (over || context == null || HeadOnly && Started) { return false; }
          aborted = context.RequestAborted;
        }
        if (aborted.IsCancellationRequested || stopping.IsCancellationRequested) { return false; }
        int time = milliseconds > int.MaxValue ? int.MaxValue : (int)milliseconds;
        return System.Threading.WaitHandle.WaitTimeout == System.Threading.WaitHandle.WaitAny(
          new[] { aborted.WaitHandle, stopping.WaitHandle, ended.Token.WaitHandle }, time);
      } catch (System.Exception) {
        return false;
      }
    }
  }
}
