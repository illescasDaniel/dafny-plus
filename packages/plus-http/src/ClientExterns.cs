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
    private static System.Net.Http.HttpClient following, notFollowing;

    private static System.Net.Http.HttpClient ClientFor(bool followRedirects) {
      if (followRedirects) {
        return following ??= Create(true);
      }
      return notFollowing ??= Create(false);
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

    public static Std.Wrappers._IResult<Reply, Error> Send(
        DString verb, DString url, Dafny.ISequence<DHeader> headers, DBytes body,
        System.Numerics.BigInteger timeoutMilliseconds, bool followRedirects) {
      try {
        System.Uri uri;
        if (!System.Uri.TryCreate(HttpInterop.ToNet(url), System.UriKind.Absolute, out uri)
            || (uri.Scheme != "http" && uri.Scheme != "https")) {
          return Std.Wrappers.Result<Reply, Error>.create_Failure(Plus.Http.Client.Error.create_InvalidUrl(url));
        }
        using (var request = new System.Net.Http.HttpRequestMessage(
                 new System.Net.Http.HttpMethod(HttpInterop.ToNet(verb)), uri)) {
          var bytes = body.CloneAsArray();
          var all = headers.CloneAsArray();
          if (bytes.Length > 0 || request.Method == System.Net.Http.HttpMethod.Post
              || request.Method == System.Net.Http.HttpMethod.Put) {
            request.Content = new System.Net.Http.ByteArrayContent(bytes);
          }
          foreach (var header in all) {
            var name = HttpInterop.ToNet(header.dtor__0);
            var value = HttpInterop.ToNet(header.dtor__1);
            // .NET keeps entity headers (Content-Type, ...) on the content, the rest on the request.
            if (!request.Headers.TryAddWithoutValidation(name, value) && request.Content != null) {
              request.Content.Headers.TryAddWithoutValidation(name, value);
            }
          }
          using (var cancel = new System.Threading.CancellationTokenSource()) {
            if (timeoutMilliseconds.Sign > 0) {
              cancel.CancelAfter(timeoutMilliseconds > int.MaxValue ? int.MaxValue : (int)timeoutMilliseconds);
            }
            using (var response = ClientFor(followRedirects).Send(
                     request, System.Net.Http.HttpCompletionOption.ResponseContentRead, cancel.Token)) {
              var content = new System.IO.MemoryStream();
              response.Content.ReadAsStream(cancel.Token).CopyTo(content);
              var responseHeaders = new System.Collections.Generic.List<DHeader>();
              // NonValidated: as received. The other view splits lists such as "Allow: GET, HEAD" into several headers.
              foreach (var header in response.Headers.NonValidated) {
                foreach (var value in header.Value) { responseHeaders.Add(HttpInterop.Header(header.Key, value)); }
              }
              foreach (var header in response.Content.Headers.NonValidated) {
                foreach (var value in header.Value) { responseHeaders.Add(HttpInterop.Header(header.Key, value)); }
              }
              return Std.Wrappers.Result<Reply, Error>.create_Success(
                _System.Tuple3<System.Numerics.BigInteger, Dafny.ISequence<DHeader>, DBytes>.create(
                  new System.Numerics.BigInteger((int)response.StatusCode),
                  HttpInterop.Headers(responseHeaders),
                  Dafny.Sequence<byte>.FromArray(content.ToArray())));
            }
          }
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Reply, Error>.create_Failure(Fail(e));
      }
    }
  }
}
