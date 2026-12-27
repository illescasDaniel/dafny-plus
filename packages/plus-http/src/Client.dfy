// Plus.Http.Client: HTTP and HTTPS requests. Externs in ClientExterns.cs.
module Plus.Http.Client {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message

  datatype Options = Options(
    timeoutMilliseconds: nat,   // for the whole exchange, connection to last byte; 0 means no limit
    followRedirects: bool)

  const DefaultOptions := Options(30_000, true)

  datatype Error =
    // Not an absolute http:// or https:// URL.
    | InvalidUrl(url: string)
    // Name lookup, connection or transfer failed.
    | ConnectionFailed(message: string)
    // The server's certificate was not accepted, or the TLS handshake failed.
    | TlsFailed(message: string)
    | Timeout
    | Other(message: string)

  method {:extern "Plus.Http.ClientExterns", "Send"} SendRaw(
    verb: string, url: string, headers: Headers, body: seq<uint8>, timeoutMilliseconds: nat, followRedirects: bool)
    returns (r: Result<(int, Headers, seq<uint8>), Error>)

  // Sends a request and reads the whole response. Any status is a Success: only failures to get
  // a response at all are errors.
  method Send(verb: Method, url: string, headers: Headers, body: seq<uint8>, options: Options := DefaultOptions)
    returns (r: Result<Response, Error>)
  {
    var raw := SendRaw(MethodName(verb), url, headers, body, options.timeoutMilliseconds, options.followRedirects);
    match raw {
      case Failure(error) => return Failure(error);
      case Success((status, responseHeaders, responseBody)) =>
        if status < 0 {
          return Failure(Error.Other("negative status"));
        }
        return Success(Response(status, responseHeaders, responseBody));
    }
  }

  method Get(url: string) returns (r: Result<Response, Error>) {
    r := Send(GET, url, [], []);
  }

  method Post(url: string, contentType: string, body: seq<uint8>) returns (r: Result<Response, Error>) {
    r := Send(POST, url, [("Content-Type", contentType)], body);
  }
}
