// Externs of Plus.Http.WebSocket (WebSocket.dfy), over System.Net.WebSockets. No exception leaves this file.
//
// System.Net.WebSockets takes one send at a time. Here every socket has a queue, and one task that sends what is in it:
// so any thread can send, and a room does not wait for its slowest member.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;
  using Error = Plus.Http.WebSocket._IError;
  using Connected = Std.Wrappers._IResult<Plus.Http.WebSocket.Socket, Plus.Http.WebSocket._IError>;

  public static class WebSocketExterns {
    public static Plus.Http.WebSocket.Rooms NewRooms() { return new Plus.Http.WebSocket.Rooms(); }

    // Not a redirect: headers of the program, such as a token, would go with it to another server.
    private static readonly System.Lazy<System.Net.Http.HttpMessageInvoker> invoker =
      new(() => new System.Net.Http.HttpMessageInvoker(ClientExterns.Handler()));

    internal static int Limit(System.Numerics.BigInteger n) { return n > int.MaxValue ? int.MaxValue : (int)n; }

    public static Connected Connect(
        DString url, Dafny.ISequence<DHeader> headers, System.Numerics.BigInteger timeoutMilliseconds,
        System.Numerics.BigInteger maxMessageBytes) {
      var client = new System.Net.WebSockets.ClientWebSocket();
      try {
        if (!System.Uri.TryCreate(HttpInterop.ToNet(url), System.UriKind.Absolute, out var address)) {
          throw new System.UriFormatException("this is not an address");
        }
        if (address.Scheme is not ("ws" or "wss" or "http" or "https")) {
          throw new System.UriFormatException("the address begins with neither ws: nor wss:");
        }
        if (address.Scheme == "http" || address.Scheme == "https") {
          address = new System.UriBuilder(address) { Scheme = address.Scheme == "http" ? "ws" : "wss", Port = address.Port }.Uri;
        }
        client.Options.CollectHttpResponseDetails = true;
        foreach (var (name, value) in ClientExterns.Checked(headers)) { client.Options.SetRequestHeader(name, value); }
        using (var cancel = new System.Threading.CancellationTokenSource()) {
          if (timeoutMilliseconds.Sign > 0) { cancel.CancelAfter(Limit(timeoutMilliseconds)); }
          client.ConnectAsync(address, invoker.Value, cancel.Token).GetAwaiter().GetResult();
        }
        client.HttpResponseHeaders = null;   // nobody needs them any more
        return Std.Wrappers.Result<Plus.Http.WebSocket.Socket, Error>.create_Success(
          new Plus.Http.WebSocket.Socket(client, Limit(maxMessageBytes)));
      } catch (System.Exception e) {
        int status = (int)client.HttpStatusCode;
        try { client.Dispose(); } catch (System.Exception) { }
        var cause = ClientExterns.Innermost(e);
        if (cause.Contains("certificate")) { cause += ClientExterns.AboutCertificates(); }
        return Std.Wrappers.Result<Plus.Http.WebSocket.Socket, Error>.create_Failure(
          e is System.OperationCanceledException ? Plus.Http.WebSocket.Error.create_Timeout()
          : status != 0 ? Plus.Http.WebSocket.Error.create_Refused(status)
          : Plus.Http.WebSocket.Error.create_ConnectionFailed(HttpInterop.ToDafny(cause)));
      }
    }
  }
}

// The other half of the classes Dafny generates for `Socket` and `Rooms`.
namespace Plus.Http.WebSocket {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using WebSocketState = System.Net.WebSockets.WebSocketState;
  using Status = System.Net.WebSockets.WebSocketCloseStatus;
  using Type = System.Net.WebSockets.WebSocketMessageType;
  using Task = System.Threading.Tasks.Task;
  using Done = Std.Wrappers._IResult<_System._ITuple0, _IError>;
  using Received = Std.Wrappers._IResult<_IFrame, _IError>;

  // What waits to be sent. `sent` is null when nobody waits for it.
  internal sealed class Parcel {
    internal Type type;
    internal byte[] bytes;
    internal Status code;       // for Type.Close
    internal string reason;
    internal System.Threading.Tasks.TaskCompletionSource<bool> sent;
  }

  public partial class Socket {
    private const int MostWaiting = 1000;
    private const long MostWaitingBytes = 16 << 20;
    private static readonly System.TimeSpan Patience = System.TimeSpan.FromSeconds(30);   // for one message to be taken
    private static readonly System.TimeSpan Goodbye = System.TimeSpan.FromSeconds(3);
    private static readonly System.TimeSpan LastWord = System.TimeSpan.FromSeconds(5);

    private readonly System.Net.WebSockets.WebSocket socket;
    private readonly int mostBytes;
    private readonly object queueing = new object();
    private readonly System.Collections.Generic.Queue<Parcel> queue = new System.Collections.Generic.Queue<Parcel>();
    private long queuedBytes;
    private bool sending;            // a task is working on the queue
    private bool closing;            // a goodbye is in the queue, or was sent: nothing may follow it
    private readonly System.Threading.Tasks.TaskCompletionSource<bool> goodbye =   // set when it was sent, or could not be
      new System.Threading.Tasks.TaskCompletionSource<bool>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
    private readonly object receiving = new object();
    private System.Threading.Tasks.Task<Received> pending;   // a Receive that ran out of time goes on here
    private volatile _IError ended;  // why there will be no more messages

    public Socket() { }   // for `new Socket` in a program: it is closed

    internal Socket(System.Net.WebSockets.WebSocket socket, int mostBytes) {
      this.socket = socket;
      this.mostBytes = mostBytes;
    }

    private static Received NoFrame(_IError error) { return Std.Wrappers.Result<_IFrame, _IError>.create_Failure(error); }

    private static _IError ClosedWith(int code, string reason) {
      return Error.create_Closed(code, Plus.Http.HttpInterop.ToDafny(reason));
    }

    // ---- receiving

    public Received Receive(System.Numerics.BigInteger milliseconds) {
      if (socket == null) { return NoFrame(ClosedWith(1006, "")); }
      try {
        lock (receiving) {
          if (ended != null) { return NoFrame(ended); }
          pending ??= Task.Run(ReceiveAll);
          if (!pending.Wait(milliseconds.IsZero ? -1 : Plus.Http.WebSocketExterns.Limit(milliseconds))) {
            return NoFrame(Error.create_Timeout());
          }
          var result = pending.Result;
          pending = null;
          if (result.is_Failure) { ended = result.dtor_error; }
          return result;
        }
      } catch (System.Exception) {
        return NoFrame(ended ?? ClosedWith(1006, ""));
      }
    }

    private async System.Threading.Tasks.Task<Received> ReceiveAll() {
      try {
        var whole = new System.IO.MemoryStream();
        var piece = new byte[1 << 14];
        while (true) {
          var part = await socket.ReceiveAsync(new System.ArraySegment<byte>(piece), default);
          if (part.MessageType == Type.Close) {
            // Closed by the other side, or its answer to our own goodbye.
            if (socket.State == WebSocketState.CloseReceived) { SayGoodbye(Status.NormalClosure, ""); }
            return NoFrame(ClosedWith((int)(socket.CloseStatus ?? Status.Empty), socket.CloseStatusDescription));
          }
          if (whole.Length + part.Count > mostBytes) {
            SayGoodbye(Status.MessageTooBig, "");
            return NoFrame(ClosedWith(1009, "the message was too long"));
          }
          whole.Write(piece, 0, part.Count);
          if (part.EndOfMessage) {
            var bytes = whole.ToArray();
            return Std.Wrappers.Result<_IFrame, _IError>.create_Success(part.MessageType == Type.Text
              ? Frame.create_Text(Plus.Http.HttpInterop.ToDafny(System.Text.Encoding.UTF8.GetString(bytes)))
              : Frame.create_Binary(Plus.Http.HttpInterop.Own(bytes)));
          }
        }
      } catch (System.Exception) {
        return NoFrame(ended ?? ClosedWith(1006, ""));
      }
    }

    // ---- sending

    internal static Parcel Pack(_IFrame frame) {
      return frame.is_Text
        ? new Parcel { type = Type.Text, bytes = System.Text.Encoding.UTF8.GetBytes(Plus.Http.HttpInterop.ToNet(frame.dtor_text)) }
        : new Parcel { type = Type.Binary, bytes = Plus.Http.HttpInterop.Read(frame.dtor_bytes) };
    }

    // False when nothing can be sent any more.
    private bool Enqueue(Parcel parcel) {
      lock (queueing) {
        if (closing || socket == null || socket.State != WebSocketState.Open && parcel.type != Type.Close) { return false; }
        if (parcel.type == Type.Close) { closing = true; }
        queue.Enqueue(parcel);
        queuedBytes += parcel.bytes.Length;
        if (!sending) {
          sending = true;
          Task.Run(SendAll);
        }
        return true;
      }
    }

    // For rooms: false when the socket is of no use any more.
    internal bool Offer(Parcel parcel) {
      bool behind;
      lock (queueing) { behind = queue.Count >= MostWaiting || queuedBytes >= MostWaitingBytes; }
      if (!behind) { return Enqueue(parcel); }
      Abort(ClosedWith(1013, "the client is too slow"));
      return false;
    }

    private async Task SendAll() {
      while (true) {
        Parcel parcel;
        lock (queueing) {
          if (queue.Count == 0) { sending = false; return; }
          parcel = queue.Dequeue();
        }
        bool sent = false;
        try {
          using (var patience = new System.Threading.CancellationTokenSource(Patience)) {
            if (parcel.type == Type.Close) {
              await socket.CloseOutputAsync(parcel.code, parcel.reason, patience.Token);
            } else {
              await socket.SendAsync(new System.ArraySegment<byte>(parcel.bytes), parcel.type, true, patience.Token);
            }
          }
          sent = true;
        } catch (System.Exception) {   // the other side is gone, or does not read
          Abort(null);
        }
        lock (queueing) { queuedBytes -= parcel.bytes.Length; }
        parcel.sent?.TrySetResult(sent);
      }
    }

    public Done Send(_IFrame frame) {
      try {
        var parcel = Pack(frame);
        parcel.sent = new System.Threading.Tasks.TaskCompletionSource<bool>(
          System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
        if (Enqueue(parcel) && parcel.sent.Task.GetAwaiter().GetResult()) {
          return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
        }
      } catch (System.Exception) { }
      return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(ended ?? ClosedWith(1006, ""));
    }

    // ---- the end

    // Does nothing when another goodbye is on its way: that one counts.
    private void SayGoodbye(Status code, string reason) {
      Enqueue(new Parcel { type = Type.Close, bytes = System.Array.Empty<byte>(), code = code, reason = reason, sent = goodbye });
    }

    // Without a goodbye. Whoever waits in Receive or Send gets an error.
    internal void Abort(_IError why) {
      if (why != null) { ended ??= why; }
      try { socket?.Abort(); } catch (System.Exception) { }
    }

    public void Close(System.Numerics.BigInteger code, DString reason) {
      Close(code == 1000 || (code >= 3000 && code <= 4999) ? (int)code : 1000, Plus.Http.HttpInterop.ToNet(reason));
    }

    internal void Close(int code, string reason) {
      if (socket == null) { return; }
      try {
        while (System.Text.Encoding.UTF8.GetByteCount(reason) > 123) {
          reason = reason.Substring(0, reason.Length - (char.IsLowSurrogate(reason[reason.Length - 1]) ? 2 : 1));
        }
        SayGoodbye((Status)code, reason);
        goodbye.Task.Wait(Goodbye);   // also for one that Receive has queued, such as "too long"
        // Until the answer of the other side, whatever comes is for nobody any more; but it has to be read, or else the
        // system breaks the connection, and the goodbye is lost. A thread that waits in Receive gets the answer.
        var until = System.DateTime.UtcNow + Goodbye;
        if (System.Threading.Monitor.TryEnter(receiving, Goodbye)) {
          try { Drain(until); } finally { System.Threading.Monitor.Exit(receiving); }
        }
      } catch (System.Exception) { }
      ended ??= ClosedWith(code, reason);
      try { socket.Dispose(); } catch (System.Exception) { }
    }

    // Only while holding `receiving`.
    private void Drain(System.DateTime until) {
      var left = until - System.DateTime.UtcNow;
      if (left <= System.TimeSpan.Zero) { return; }
      if (pending != null) {
        if (!pending.Wait(left)) { return; }
        if (pending.Result.is_Failure) { ended ??= pending.Result.dtor_error; }
        pending = null;
      }
      var piece = new byte[1 << 14];
      using (var patience = new System.Threading.CancellationTokenSource(left)) {
        while (socket.State == WebSocketState.CloseSent) {
          socket.ReceiveAsync(new System.ArraySegment<byte>(piece), patience.Token).GetAwaiter().GetResult();
        }
      }
    }

    // The server stops: says so, and does not wait. A client that does not answer loses the connection a little later: the handler may be
    // waiting for its next message.
    internal void GoAway() {
      SayGoodbye(Status.EndpointUnavailable, "the server is stopping");
      Task.Delay(LastWord).ContinueWith(_ => Abort(null));
    }

    internal bool Gone {
      get { return ended != null || closing || socket == null || socket.State != WebSocketState.Open; }
    }
  }

  public partial class Rooms {
    // Under the lock on `rooms`: messages are only put into queues there, and all members get them in the same order.
    // A room is here as long as it has members.
    private readonly System.Collections.Generic.Dictionary<string, System.Collections.Generic.HashSet<Socket>> rooms =
      new System.Collections.Generic.Dictionary<string, System.Collections.Generic.HashSet<Socket>>();
    private int untilCleaning = 100;

    public void Send(_IFrame frame, Dafny.ISequence<Dafny.Rune> room) {
      try {
        var parcel = Socket.Pack(frame);
        lock (rooms) { Keep(room.ToVerbatimString(false), socket => socket.Offer(parcel)); }
      } catch (System.Exception) { }   // no memory for one more message
    }

    public void Join(Socket socket, Dafny.ISequence<Dafny.Rune> room) {
      lock (rooms) {
        // Sockets that ended without Leave, in rooms where nobody says anything.
        if (--untilCleaning <= 0) {
          var members = 0;
          foreach (var old in new System.Collections.Generic.List<string>(rooms.Keys)) { members += Keep(old, s => !s.Gone); }
          untilCleaning = 100 + members;
        }
        if (socket.Gone) { return; }
        var name = room.ToVerbatimString(false);
        if (!rooms.TryGetValue(name, out var sockets)) {
          rooms[name] = sockets = new System.Collections.Generic.HashSet<Socket>();
        }
        sockets.Add(socket);
      }
    }

    public void Leave(Socket socket, Dafny.ISequence<Dafny.Rune> room) {
      lock (rooms) { Keep(room.ToVerbatimString(false), s => s != socket); }
    }

    public System.Numerics.BigInteger Count(Dafny.ISequence<Dafny.Rune> room) {
      lock (rooms) { return Keep(room.ToVerbatimString(false), s => !s.Gone); }
    }

    // Removes the members for which `stays` is false. Returns how many are left.
    private int Keep(string name, System.Predicate<Socket> stays) {
      if (!rooms.TryGetValue(name, out var sockets)) { return 0; }
      sockets.RemoveWhere(socket => !stays(socket));
      if (sockets.Count == 0) { rooms.Remove(name); }
      return sockets.Count;
    }
  }
}
