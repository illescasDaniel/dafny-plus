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
    // Shared by all requests (connection reuse). Timeouts are per request, and redirects are followed here: .NET would
    // take every header but Authorization to wherever it is sent.
    private static readonly System.Lazy<System.Net.Http.HttpClient> client =
      new(() => new System.Net.Http.HttpClient(Handler()) { Timeout = System.Threading.Timeout.InfiniteTimeSpan });

    // Without this, .NET takes compressed data that ends in the middle for complete. It looks at this once in a program, before the first time that it unpacks something.
    [System.Runtime.CompilerServices.ModuleInitializer]
    internal static void RefuseWhatIsCutOff() { System.AppContext.SetSwitch("System.IO.Compression.UseStrictValidation", true); }

    private const int MostRedirects = 20;

    internal static System.Net.Http.SocketsHttpHandler Handler() {
      var handler = new System.Net.Http.SocketsHttpHandler();
      // As browsers and Plus.Http.Server do; .NET alone reads header values as Latin-1 and refuses to send others.
      handler.RequestHeaderEncodingSelector = (_, _) => System.Text.Encoding.UTF8;
      handler.ResponseHeaderEncodingSelector = (_, _) => System.Text.Encoding.UTF8;
      handler.AllowAutoRedirect = false;
      // One jar for the whole program would send the session of one user with the request of another.
      handler.UseCookies = false;
      // Who gives up on an answer does not wait for the rest of it.
      handler.ResponseDrainTimeout = System.TimeSpan.Zero;
      return handler;
    }

    // What the program can do something about, where .NET says "see inner exception".
    internal static string Innermost(System.Exception e) {
      while (e.InnerException != null) { e = e.InnerException; }
      return e.Message;
    }

    // SSL_CERT_FILE is read by OpenSSL, which says nothing when there is no certificate in it.
    internal static string AboutCertificates() {
      var file = System.Environment.GetEnvironmentVariable("SSL_CERT_FILE");
      if (string.IsNullOrEmpty(file)) { return ""; }
      try {
        if (System.IO.File.ReadAllText(file).Contains("CERTIFICATE-----")) { return ""; }
      } catch (System.Exception) { }
      return " (SSL_CERT_FILE names " + file + ", in which there is no certificate)";
    }

    // What .NET says, without the names of its own values.
    private static string InWords(System.Exception e) {
      if (e is System.Net.Http.HttpIOException { HttpRequestError: System.Net.Http.HttpRequestError.ResponseEnded }
          || e is System.Net.Http.HttpRequestException { HttpRequestError: System.Net.Http.HttpRequestError.ResponseEnded }) {
        return "the server closed the connection before its answer was complete";
      }
      return e.Message.Replace("RemoteCertificateNameMismatch", "it is for another name")
                      .Replace("RemoteCertificateChainErrors", "nobody who is trusted here stands behind it")
                      .Replace("RemoteCertificateNotAvailable", "there is none");
    }

    private static Error Fail(System.Exception e) {
      for (var x = e; x != null; x = x.InnerException) {
        if (x is System.Security.Authentication.AuthenticationException) {
          return Plus.Http.Client.Error.create_TlsFailed(HttpInterop.ToDafny(InWords(x) + AboutCertificates()));
        }
      }
      if (e is System.OperationCanceledException) {
        return Plus.Http.Client.Error.create_Timeout();
      }
      if (e is System.Net.Http.HttpRequestException || e is System.IO.IOException
          || e is System.Net.Sockets.SocketException) {
        var message = e.InnerException != null && !e.Message.StartsWith("Error while copying") ? InWords(e) + " (" + InWords(e.InnerException) + ")"
                    : InWords(e.InnerException ?? e);
        return Plus.Http.Client.Error.create_ConnectionFailed(HttpInterop.ToDafny(message));
      }
      return Plus.Http.Client.Error.create_Other(HttpInterop.ToDafny(e.Message));
    }

    // Throws for a URL that is not one, or that is not http or https.
    private static System.Uri Address(DString url) {
      if (!System.Uri.TryCreate(HttpInterop.ToNet(url), System.UriKind.Absolute, out var uri)
          || (uri.Scheme != "http" && uri.Scheme != "https")) {
        throw new System.UriFormatException();
      }
      return uri;
    }

    // Throws for headers that cannot be sent as they are: .NET would leave some of them out, and send a line break in a
    // value, after which the value itself says what the next header is, or the next request.
    internal static System.Collections.Generic.List<(string name, string value)> Checked(Dafny.ISequence<DHeader> headers) {
      var all = new System.Collections.Generic.List<(string, string)>();
      foreach (var header in Plus.Http.HttpInterop.Read(headers)) {
        var name = HttpInterop.ToNet(header.dtor__0);
        var value = HttpInterop.ToNet(header.dtor__1);
        if (!IsName(name)) { throw new WrongHeader("not the name of a header: \"" + Shown(name) + "\""); }
        foreach (var c in value) {
          if (c < ' ' && c != '\t' || c == '\x7f') {
            throw new WrongHeader("the header " + name + " has a line break or another control character in its value");
          }
        }
        all.Add((name, value));
      }
      return all;
    }

    // Of a header or a method (RFC 9110, 5.6.2).
    private static bool IsName(string text) {
      foreach (var c in text) {
        if (!char.IsAsciiLetterOrDigit(c) && !"!#$%&'*+-.^_`|~".Contains(c)) { return false; }
      }
      return text != "";
    }

    private static string Shown(string text) {
      var shown = new System.Text.StringBuilder();
      foreach (var c in text) { shown.Append(char.IsControl(c) ? '?' : c); }
      return shown.ToString();
    }

    private static System.Net.Http.HttpRequestMessage Request(
        string verb, System.Uri uri, System.Collections.Generic.List<(string name, string value)> headers,
        System.Net.Http.HttpContent content, bool decompress) {
      if (!IsName(verb)) { throw new WrongHeader("not a method: \"" + Shown(verb) + "\""); }
      var request = new System.Net.Http.HttpRequestMessage(new System.Net.Http.HttpMethod(verb), uri);
      request.Content = content;
      var named = false;
      foreach (var (name, value) in headers) {
        named |= name.Equals("Authorization", System.StringComparison.OrdinalIgnoreCase);
        // .NET keeps entity headers (Content-Type, ...) on the content, the rest on the request.
        if (!request.Headers.TryAddWithoutValidation(name, value)) {
          request.Content ??= new System.Net.Http.ByteArrayContent(System.Array.Empty<byte>());
          if (!request.Content.Headers.TryAddWithoutValidation(name, value)) {
            throw new WrongHeader("the header " + name + " cannot be sent");
          }
        }
      }
      if (decompress && !request.Headers.NonValidated.Contains("Accept-Encoding")) { request.Headers.TryAddWithoutValidation("Accept-Encoding", "gzip, deflate, br"); }
      // As curl does: a server that does not want so much says so at once, instead of breaking the connection while it is sent, and its answer with it.
      if (content?.Headers.ContentLength > 1 << 20) { request.Headers.ExpectContinue = true; }
      if (uri.UserInfo != "" && !named) {   // http://name:password@host/
        request.Headers.TryAddWithoutValidation("Authorization", "Basic " + System.Convert.ToBase64String(
          System.Text.Encoding.UTF8.GetBytes(System.Uri.UnescapeDataString(uri.UserInfo))));
      }
      return request;
    }

    // Headers that say nothing about who is asking. Another server that this one sends us to gets no others. (It gets the body after 307 and 308, as with
    // curl and browsers: that is what these codes are for.)
    private static bool IsForAnyone(string name) {
      switch (name.ToLowerInvariant()) {
        case "accept": case "accept-encoding": case "accept-language": case "content-type": case "content-language":
        case "content-encoding": case "content-disposition": case "range": case "user-agent": case "cache-control":
          return true;
        default:
          return false;
      }
    }

    private static bool CanRepeat(string verb, System.Exception e) {
      if (verb != "GET" && verb != "HEAD") { return false; }
      for (var x = e; x != null; x = x.InnerException) {
        if (x is System.Net.Sockets.SocketException s
            && s.SocketErrorCode is System.Net.Sockets.SocketError.ConnectionReset or System.Net.Sockets.SocketError.Shutdown) {
          return true;
        }
      }
      return false;
    }

    // The answer, after redirects. The caller disposes of it.
    private static System.Net.Http.HttpResponseMessage Exchange(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, DBytes body, bool followRedirects,
        bool decompress, System.Threading.CancellationToken cancel) {
      var name = HttpInterop.ToNet(verb);
      var uri = Address(url);
      var sent = Checked(headers);
      var bytes = Plus.Http.HttpInterop.Read(body);
      var tries = 0;
      for (var redirects = 0; ; ) {
        System.Net.Http.HttpResponseMessage response;
        var hasBody = bytes.Length > 0 || name == "POST" || name == "PUT";
        try {
          using (var request = Request(name, uri, sent, hasBody ? new System.Net.Http.ByteArrayContent(bytes) : null, decompress)) {
            response = client.Value.Send(request, System.Net.Http.HttpCompletionOption.ResponseHeadersRead, cancel);
          }
        } catch (System.Net.Http.HttpRequestException e) when (tries < 2 && !cancel.IsCancellationRequested && CanRepeat(name, e)) {
          // The server has closed a connection that was kept for the next request, just when this one went out.
          tries++;
          continue;
        }
        try {
          var to = followRedirects ? Redirect(response, uri) : null;
          if (to == null) {
            CheckLength(response);
            if (decompress) { UnpackedContent.In(response); }
            return response;
          }
          if (++redirects > MostRedirects) {
            throw new System.Net.Http.HttpRequestException("more than " + MostRedirects + " redirects");
          }
          int status = (int)response.StatusCode;
          if (status == 303 ? name != "GET" && name != "HEAD" : (status == 301 || status == 302) && name == "POST") {
            name = "GET";   // as browsers do
            bytes = System.Array.Empty<byte>();
            sent = sent.FindAll(header => !header.name.StartsWith("Content-", System.StringComparison.OrdinalIgnoreCase));
          }
          if (to.Scheme != uri.Scheme || to.Host != uri.Host || to.Port != uri.Port) {
            sent = sent.FindAll(header => IsForAnyone(header.name));
          } else if (uri.UserInfo != "" && to.UserInfo == "") {
            to = new System.UriBuilder(to) { UserName = uri.UserInfo.Split(':', 2)[0],
                                             Password = uri.UserInfo.Contains(':') ? uri.UserInfo.Split(':', 2)[1] : "" }.Uri;
          }
          uri = to;
        } catch (System.Exception) {
          response.Dispose();
          throw;
        }
        response.Dispose();
      }
    }

    // Where the answer sends the client, or null. Never from https to http.
    private static System.Uri Redirect(System.Net.Http.HttpResponseMessage response, System.Uri from) {
      if ((int)response.StatusCode is not (301 or 302 or 303 or 307 or 308)) { return null; }
      if (!response.Headers.NonValidated.TryGetValues("Location", out var places)) { return null; }
      foreach (var place in places) {
        return System.Uri.TryCreate(from, place, out var to)
               && (to.Scheme == "https" || to.Scheme == "http" && from.Scheme == "http") ? to : null;
      }
      return null;
    }

    // With two lengths, or one that is no number, nobody knows where the answer ends (RFC 9112, 6.3).
    internal static void CheckLength(System.Net.Http.HttpResponseMessage response) {
      if (response.Headers.TransferEncodingChunked == true) { return; }
      if (!response.Content.Headers.NonValidated.TryGetValues("Content-Length", out var lengths)) { return; }
      string first = null;
      foreach (var line in lengths) {
        foreach (var part in line.Split(',')) {
          var length = part.Trim();
          if (!long.TryParse(length, System.Globalization.NumberStyles.None, null, out _) || first != null && first != length) {
            throw new System.Net.Http.HttpRequestException("the answer has a Content-Length that cannot be true");
          }
          first = length;
        }
      }
    }

    // `late`: the time was up. Then the connection was closed, and what .NET says is about that.
    internal static Error Fail(System.Exception e, DString url, bool late) {
      return e is System.UriFormatException ? Plus.Http.Client.Error.create_InvalidUrl(url)
           : late ? Plus.Http.Client.Error.create_Timeout()
           : Fail(e);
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
        System.Numerics.BigInteger timeoutMilliseconds, bool followRedirects, System.Numerics.BigInteger most, bool decompress) {
      using var cancel = new System.Threading.CancellationTokenSource(Milliseconds(timeoutMilliseconds));
      try {
        using (var response = Exchange(verb, url, headers, body, followRedirects, decompress, cancel.Token)) {
          var content = new LimitedContent(most);
          response.Content.CopyToAsync(content, cancel.Token).GetAwaiter().GetResult();
          return Std.Wrappers.Result<Reply, Error>.create_Success(
            _System.Tuple3<System.Numerics.BigInteger, Dafny.ISequence<DHeader>, DBytes>.create(
              new System.Numerics.BigInteger((int)response.StatusCode), HeadersOf(response),
              Plus.Http.HttpInterop.Own(content.ToArray())));
        }
      } catch (System.Exception e) {
        for (var x = e; x != null; x = x.InnerException) {
          if (x is LimitedContent.Full) { return Std.Wrappers.Result<Reply, Error>.create_Failure(Plus.Http.Client.Error.create_TooLarge(most)); }
        }
        return Std.Wrappers.Result<Reply, Error>.create_Failure(Fail(e, url, cancel.IsCancellationRequested));
      }
    }

    // ---- piece by piece

    public static Std.Wrappers._IResult<Plus.Http.Client.Incoming, Error> Open(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, DBytes body,
        System.Numerics.BigInteger timeoutMilliseconds, bool followRedirects, bool decompress) {
      using var cancel = new System.Threading.CancellationTokenSource(Milliseconds(timeoutMilliseconds));
      try {
        return Std.Wrappers.Result<Plus.Http.Client.Incoming, Error>.create_Success(new Plus.Http.Client.Incoming(
          Exchange(verb, url, headers, body, followRedirects, decompress, cancel.Token), Milliseconds(timeoutMilliseconds)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Http.Client.Incoming, Error>.create_Failure(Fail(e, url, cancel.IsCancellationRequested));
      }
    }

    public static Std.Wrappers._IResult<Plus.Http.Client.Outgoing, Error> Begin(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, System.Numerics.BigInteger timeoutMilliseconds, bool decompress) {
      try {
        var body = new LaterContent();
        return Std.Wrappers.Result<Plus.Http.Client.Outgoing, Error>.create_Success(
          new Plus.Http.Client.Outgoing(client.Value, Request(HttpInterop.ToNet(verb), Address(url), Checked(headers), body, decompress), body,
                                        Milliseconds(timeoutMilliseconds), decompress));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Http.Client.Outgoing, Error>.create_Failure(Fail(e, url, false));
      }
    }
  }

  // Takes no more than so many bytes. They come decompressed, so a small answer cannot become a large one.
  internal sealed class LimitedContent : System.IO.MemoryStream {
    internal sealed class Full : System.IO.IOException { }
    private readonly long most;

    internal LimitedContent(System.Numerics.BigInteger most) { this.most = most > System.Array.MaxLength ? System.Array.MaxLength : (long)most; }

    private void Check(int count) { if (Length + count > most) { throw new Full(); } }
    public override void Write(byte[] buffer, int offset, int count) { Check(count); base.Write(buffer, offset, count); }
    public override void Write(System.ReadOnlySpan<byte> buffer) {
      Check(buffer.Length);
      base.Write(buffer);
    }
    public override System.Threading.Tasks.Task WriteAsync(byte[] buffer, int offset, int count, System.Threading.CancellationToken cancel) {
      Check(count);
      return base.WriteAsync(buffer, offset, count, cancel);
    }
    public override System.Threading.Tasks.ValueTask WriteAsync(System.ReadOnlyMemory<byte> buffer, System.Threading.CancellationToken cancel = default) {
      Check(buffer.Length);
      return base.WriteAsync(buffer, cancel);
    }
    public override void WriteByte(byte value) { Check(1); base.WriteByte(value); }
  }

  internal sealed class WrongHeader : System.Exception {
    internal WrongHeader(string message) : base(message) { }
  }

  // The body of an answer without its last Content-Encoding. What .NET does by itself (AutomaticDecompression) cannot tell an answer without a body, as to HEAD,
  // from one that ends too early.
  internal sealed class UnpackedContent : System.Net.Http.HttpContent {
    private readonly System.Net.Http.HttpContent packed;
    private readonly string coding;

    private UnpackedContent(System.Net.Http.HttpContent packed, string coding) { this.packed = packed; this.coding = coding; }

    // Puts one in the place of the body. Not when it is not compressed, or in a way that is not known here.
    internal static void In(System.Net.Http.HttpResponseMessage response) {
      var codings = new System.Collections.Generic.List<string>();
      if (response.Content.Headers.NonValidated.TryGetValues("Content-Encoding", out var lines)) {
        foreach (var line in lines) { foreach (var part in line.Split(',')) { if (part.Trim() != "") { codings.Add(part.Trim()); } } }
      }
      if (codings.Count == 0 || codings[^1].ToLowerInvariant() is not ("gzip" or "x-gzip" or "deflate" or "br")) { return; }
      var content = new UnpackedContent(response.Content, codings[^1].ToLowerInvariant());
      // What is said about the compressed bytes does not hold for the others.
      foreach (var (name, values) in response.Content.Headers.NonValidated) {
        if (!name.Equals("Content-Length", System.StringComparison.OrdinalIgnoreCase) && !name.Equals("Content-Encoding", System.StringComparison.OrdinalIgnoreCase)) {
          content.Headers.TryAddWithoutValidation(name, values);
        }
      }
      if (codings.Count > 1) { content.Headers.TryAddWithoutValidation("Content-Encoding", string.Join(", ", codings.GetRange(0, codings.Count - 1))); }
      response.Content = content;
    }

    protected override System.IO.Stream CreateContentReadStream(System.Threading.CancellationToken cancel) { return new Unpacked(packed.ReadAsStream(cancel), coding); }
    protected override System.Threading.Tasks.Task<System.IO.Stream> CreateContentReadStreamAsync() {
      return System.Threading.Tasks.Task.FromResult(CreateContentReadStream(default));
    }
    protected override System.Threading.Tasks.Task SerializeToStreamAsync(System.IO.Stream target, System.Net.TransportContext context) {
      return SerializeToStreamAsync(target, context, default);
    }
    protected override async System.Threading.Tasks.Task SerializeToStreamAsync(
        System.IO.Stream target, System.Net.TransportContext context, System.Threading.CancellationToken cancel) {
      using var body = CreateContentReadStream(cancel);
      await body.CopyToAsync(target, cancel).ConfigureAwait(false);
    }
    protected override bool TryComputeLength(out long length) { length = 0; return false; }
    protected override void Dispose(bool disposing) { if (disposing) { packed.Dispose(); } base.Dispose(disposing); }
  }

  // Something to read from, asynchronously.
  internal abstract class Source : System.IO.Stream {
    public abstract override System.Threading.Tasks.ValueTask<int> ReadAsync(System.Memory<byte> buffer, System.Threading.CancellationToken cancel = default);
    public override System.Threading.Tasks.Task<int> ReadAsync(byte[] buffer, int offset, int count, System.Threading.CancellationToken cancel) {
      return ReadAsync(System.MemoryExtensions.AsMemory(buffer, offset, count), cancel).AsTask();
    }
    public override int Read(byte[] buffer, int offset, int count) { return ReadAsync(buffer, offset, count, default).GetAwaiter().GetResult(); }
    public override bool CanRead => true;
    public override bool CanSeek => false;
    public override bool CanWrite => false;
    public override long Length => throw new System.NotSupportedException();
    public override long Position { get => throw new System.NotSupportedException(); set => throw new System.NotSupportedException(); }
    public override long Seek(long offset, System.IO.SeekOrigin origin) { throw new System.NotSupportedException(); }
    public override void SetLength(long value) { throw new System.NotSupportedException(); }
    public override void Write(byte[] buffer, int offset, int count) { throw new System.NotSupportedException(); }
    public override void Flush() { }
  }

  // The compressed bytes. Knows if there were any, and if there are more.
  internal sealed class Packed : Source {
    private readonly System.IO.Stream body;
    private byte first;
    private bool hasFirst;      // it was looked at, and is still to be read
    internal bool IsEmpty { get; private set; } = true;
    internal bool IsAtEnd { get; private set; }

    internal Packed(System.IO.Stream body) { this.body = body; }

    public override async System.Threading.Tasks.ValueTask<int> ReadAsync(System.Memory<byte> buffer, System.Threading.CancellationToken cancel = default) {
      if (buffer.Length == 0) { return 0; }
      if (hasFirst) { buffer.Span[0] = first; hasFirst = false; return 1; }
      int count = await body.ReadAsync(buffer, cancel).ConfigureAwait(false);
      if (count == 0) { IsAtEnd = true; } else { IsEmpty = false; }
      return count;
    }

    // The first byte, or -1. It is read again after this.
    internal async System.Threading.Tasks.ValueTask<int> First(System.Threading.CancellationToken cancel) {
      var one = new byte[1];
      if (await ReadAsync(one, cancel).ConfigureAwait(false) == 0) { return -1; }
      first = one[0];
      hasFirst = true;
      return first;
    }

    protected override void Dispose(bool disposing) { if (disposing) { body.Dispose(); } base.Dispose(disposing); }
  }

  internal sealed class Unpacked : Source {
    private readonly Packed packed;
    private readonly string coding;
    private System.IO.Stream stream;

    internal Unpacked(System.IO.Stream body, string coding) { packed = new Packed(body); this.coding = coding; }

    private async System.Threading.Tasks.ValueTask<System.IO.Stream> Begin(System.Threading.CancellationToken cancel) {
      const System.IO.Compression.CompressionMode back = System.IO.Compression.CompressionMode.Decompress;
      switch (coding) {
        case "br": return new System.IO.Compression.BrotliStream(packed, back);
        // "deflate" has a head of two bytes, which some servers leave out.
        case "deflate": return (await packed.First(cancel).ConfigureAwait(false) & 15) == 8 ? new System.IO.Compression.ZLibStream(packed, back)
                                                                                           : new System.IO.Compression.DeflateStream(packed, back);
        default: return new System.IO.Compression.GZipStream(packed, back);
      }
    }

    public override async System.Threading.Tasks.ValueTask<int> ReadAsync(System.Memory<byte> buffer, System.Threading.CancellationToken cancel = default) {
      try {
        stream ??= await Begin(cancel).ConfigureAwait(false);
        return await stream.ReadAsync(buffer, cancel).ConfigureAwait(false);
      } catch (System.IO.InvalidDataException) when (packed.IsEmpty) {
        return 0;   // no body at all, as in an answer to HEAD
      } catch (System.Exception e) when (e is System.IO.InvalidDataException || e is System.InvalidOperationException && e is not System.ObjectDisposedException) {
        throw new System.IO.IOException(packed.IsAtEnd ? "the body of the answer ends before its compressed data does" : "the body of the answer is not compressed as it says");
      }
    }

    protected override void Dispose(bool disposing) {
      if (disposing) { stream?.Dispose(); packed.Dispose(); }
      base.Dispose(disposing);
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
      using var timer = new Timer(timeout);
      try {
        body ??= response.Content.ReadAsStream(timer.Token);
        int count = body.ReadAsync(piece, 0, piece.Length, timer.Token).GetAwaiter().GetResult();
        var bytes = new byte[count];
        System.Array.Copy(piece, bytes, count);
        return Std.Wrappers.Result<DBytes, _IError>.create_Success(Plus.Http.HttpInterop.Own(bytes));
      } catch (System.Exception e) {
        Close();   // what follows would have a gap
        return Std.Wrappers.Result<DBytes, _IError>.create_Failure(
          Plus.Http.ClientExterns.Fail(e, null, timer.IsCancellationRequested));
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
    private readonly bool decompress;
    private readonly Timer giveUp = new Timer();
    private readonly System.Threading.Tasks.Task<System.Net.Http.HttpResponseMessage> answer;
    private bool finished;
    private long written;      // or tried to be
    private bool isCut;        // by the other side

    public Outgoing() { finished = true; }   // for `new Outgoing` in a program

    internal Outgoing(System.Net.Http.HttpClient client, System.Net.Http.HttpRequestMessage request,
                      Plus.Http.LaterContent body, int timeout, bool decompress) {
      this.body = body;
      this.decompress = decompress;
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
      using var timer = new Timer(timeout);
      try {
        // The stream is there once there is a connection; without one, there is an answer with the reason.
        System.Threading.Tasks.Task.WhenAny(body.stream.Task, answer).WaitAsync(timer.Token).GetAwaiter().GetResult();
        if (!body.stream.Task.IsCompleted || answer.IsCompleted) {
          if (answer.IsFaulted || answer.IsCanceled) { answer.GetAwaiter().GetResult(); }   // throws
          return NotWritten(Over());
        }
        var stream = body.stream.Task.Result;
        written += bytes.Count;
        // A write that waits for the server does not look at the token.
        stream.WriteAsync(Plus.Http.HttpInterop.Read(bytes), timer.Token).AsTask().WaitAsync(timer.Token).GetAwaiter().GetResult();
        stream.FlushAsync(timer.Token).WaitAsync(timer.Token).GetAwaiter().GetResult();
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());
      } catch (System.Exception e) {
        bool late = timer.IsCancellationRequested;
        if (late) { Cancel(); }   // some of the bytes may be on their way: nothing can follow them
        isCut |= !late && e.GetBaseException() is System.Net.Sockets.SocketException {
          SocketErrorCode: System.Net.Sockets.SocketError.ConnectionReset or System.Net.Sockets.SocketError.Shutdown or System.Net.Sockets.SocketError.ConnectionAborted };
        return NotWritten(Plus.Http.ClientExterns.Fail(e, null, late));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Incoming, _IError> Finish() {
      if (finished) { return Std.Wrappers.Result<Incoming, _IError>.create_Failure(Over()); }
      finished = true;
      using var timer = new Timer(timeout);
      try {
        if (isCut) { Skip(timer.Token); }
        body.complete.TrySetResult();
        var response = answer.WaitAsync(timer.Token).GetAwaiter().GetResult();
        Plus.Http.ClientExterns.CheckLength(response);
        if (decompress) { Plus.Http.UnpackedContent.In(response); }
        return Std.Wrappers.Result<Incoming, _IError>.create_Success(new Incoming(response, timeout));
      } catch (System.Exception e) {
        bool late = timer.IsCancellationRequested;
        giveUp.Cancel();
        return Std.Wrappers.Result<Incoming, _IError>.create_Failure(Plus.Http.ClientExterns.Fail(e, null, late));
      }
    }

    // A server that does not want the rest says why and ends the connection. .NET gives this answer only when the body is as long as it was said to be.
    // So the rest is written where nothing arrives any more: each of these writes fails, and is counted.
    private void Skip(System.Threading.CancellationToken cancel) {
      if (body.Headers.ContentLength is not long length || length - written <= 0) { return; }
      var nothing = new byte[System.Math.Min(length - written, 1 << 24)];
      var stream = body.stream.Task.Result;
      while (written < length && !cancel.IsCancellationRequested) {
        int count = (int)System.Math.Min(length - written, nothing.Length);
        written += count;
        try { stream.Write(nothing, 0, count); } catch (System.Exception) { }
        try { stream.Flush(); } catch (System.Exception) { }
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
