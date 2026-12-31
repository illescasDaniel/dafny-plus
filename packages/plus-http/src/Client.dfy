// Plus.Http.Client: HTTP and HTTPS requests. Externs in ClientExterns.cs.
module Plus.Http.Client {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message

  datatype Options = Options(
    timeoutMilliseconds: nat,   // for the whole exchange, connection to last byte; 0 means no limit
    followRedirects: bool,
    most: nat := 2_000_000_000, // bytes of a body that Send reads into memory, after it is decompressed
    decompress: bool := true)   // false: a body is as it was sent, also when a header says that it is compressed

  const DefaultOptions := Options(30_000, true)

  datatype Error =
    // Not an absolute http:// or https:// URL.
    | InvalidUrl(url: string)
    // Name lookup, connection or transfer failed.
    | ConnectionFailed(message: string)
    // The server's certificate was not accepted, or the TLS handshake failed.
    | TlsFailed(message: string)
    | Timeout
    // The response is larger than the limit (Send and Incoming.ReadAll).
    | TooLarge(limit: nat)
    | Other(message: string)

  method {:extern "Plus.Http.ClientExterns", "Send"} SendRaw(
    verb: string, url: string, headers: Headers, body: seq<uint8>, timeoutMilliseconds: nat, followRedirects: bool, most: nat, decompress: bool)
    returns (r: Result<(int, Headers, seq<uint8>), Error>)

  // Sends a request and reads the whole response. Any status is a Success: only failures to get
  // a response at all are errors.
  method Send(verb: Method, url: string, headers: Headers, body: seq<uint8>, options: Options := DefaultOptions)
    returns (r: Result<Response, Error>)
    ensures r.Success? ==> |r.value.body| <= options.most
  {
    var raw := SendRaw(MethodName(verb), url, headers, body, options.timeoutMilliseconds, options.followRedirects, options.most, options.decompress);
    match raw {
      case Failure(error) => return Failure(error);
      case Success((status, responseHeaders, responseBody)) =>
        if status < 0 {
          return Failure(Error.Other("negative status"));
        }
        if |responseBody| > options.most { return Failure(TooLarge(options.most)); }
        return Success(Response(status, responseHeaders, responseBody));
    }
  }

  // ---------------------------------------------------------------- piece by piece

  // For bodies that should not be in memory as a whole, or that come bit by bit. Here timeoutMilliseconds is for the
  // answer to begin, and then for each Read and Write: a download can take hours as long as it goes on.

  // A response whose body is still on its way. Close it when you do not read it to its end.
  class {:extern "Incoming"} Incoming {
    method {:extern "Status"} StatusRaw() returns (status: int)
    method {:extern "Headers"} Headers() returns (headers: Headers)

    // The next bytes, as soon as there are any; the body is at its end when the result is empty.
    method {:extern "Read"} Read() returns (r: Result<seq<uint8>, Error>)

    // Closing twice is not an error.
    method {:extern "Close"} Close()

    // Status and headers, without the body.
    method Head() returns (head: Response) {
      var status := StatusRaw();
      var headers := Headers();
      return Response(if status < 0 then 0 else status, headers, []);
    }

    // The whole body, if it has no more than `limit` bytes. Closes the response.
    method ReadAll(limit: nat) returns (r: Result<seq<uint8>, Error>)
      ensures r.Success? ==> |r.value| <= limit
      decreases *
    {
      var all: seq<uint8> := [];
      while true
        invariant |all| <= limit
        decreases *
      {
        var piece := Read();
        if piece.Failure? || piece.value == [] {
          Close();
          return if piece.Failure? then Failure(piece.error) else Success(all);
        }
        if |all| + |piece.value| > limit {
          Close();
          return Failure(TooLarge(limit));
        }
        all := all + piece.value;
      }
    }
  }

  // A request whose body is still to be written. It needs a Finish or a Cancel.
  class {:extern "Outgoing"} Outgoing {
    // Returns when the bytes are on their way. A server that does not want the rest may answer at once: then this fails,
    // and Finish has the answer.
    method {:extern "Write"} Write(bytes: seq<uint8>) returns (r: Result<(), Error>)

    // The body is complete; waits for the response.
    method {:extern "Finish"} Finish() returns (r: Result<Incoming, Error>)

    // Breaks the connection, so that the server does not take what it has for all.
    method {:extern "Cancel"} Cancel()
  }

  method {:extern "Plus.Http.ClientExterns", "Open"} OpenRaw(
    verb: string, url: string, headers: Headers, body: seq<uint8>, timeoutMilliseconds: nat, followRedirects: bool, decompress: bool)
    returns (r: Result<Incoming, Error>)

  method {:extern "Plus.Http.ClientExterns", "Begin"} BeginRaw(
    verb: string, url: string, headers: Headers, timeoutMilliseconds: nat, decompress: bool)
    returns (r: Result<Outgoing, Error>)

  // Sends a request and returns as soon as the status and the headers are there.
  method Open(verb: Method, url: string, headers: Headers, body: seq<uint8>, options: Options := DefaultOptions)
    returns (r: Result<Incoming, Error>)
  {
    r := OpenRaw(MethodName(verb), url, headers, body, options.timeoutMilliseconds, options.followRedirects, options.decompress);
  }

  // Starts a request with a body that follows. Redirects are not followed: the body could not be sent again.
  method Begin(verb: Method, url: string, headers: Headers, options: Options := DefaultOptions)
    returns (r: Result<Outgoing, Error>)
  {
    r := BeginRaw(MethodName(verb), url, headers, options.timeoutMilliseconds, options.decompress);
  }

  // ---------------------------------------------------------------- the usual

  method Get(url: string) returns (r: Result<Response, Error>) {
    r := Send(GET, url, [], []);
  }

  method Post(url: string, contentType: string, body: seq<uint8>) returns (r: Result<Response, Error>) {
    r := Send(POST, url, [("Content-Type", contentType)], body);
  }
}
