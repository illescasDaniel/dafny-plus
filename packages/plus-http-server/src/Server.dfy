// Plus.Http.Server: an HTTP and HTTPS server. Externs in ServerExterns.cs, over Kestrel.
//
// Three levels:
//   - Serve / ServeWith / Start run a pure state machine: the only effect in the program is this call.
//   - ServeHandler / ServeWhile run a Handler, whose method can have effects: files, clocks, databases,
//     other servers. Live handlers next to it take or give bodies piece by piece, or talk over a WebSocket.
//   - Listen, Listener.Accept and Exchange.Reply are the pieces underneath, for your own loop.
// Requests are received, handled and answered in parallel, except that your own loop handles them as
// it likes.
module Plus.Http.Server {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Files
  import Handling
  import Origins
  import Router
  import WebSocket

  datatype Security =
    // http://
    | Plain
    // https://, with PEM files: the certificate (followed by its intermediates, if any) and its
    // unencrypted private key. Read once, when the server starts.
    | Tls(certificatePath: string, keyPath: string)

  datatype Config = Config(
    host: string,         // an IP address or host name to listen on; "*" for every address
    port: nat,
    security: Security,
    maxBodyBytes: nat,    // larger request bodies are answered with 413 and never reach the program
    bodyTimeoutMilliseconds: nat,   // for receiving a whole body, then 408; 0 means no limit
    maxRequests: nat,     // requests held at the same time; those above it are answered with 503
    handlerThreads: nat)  // for a Handler: how many can run at the same time; the other requests wait

  // This machine only, plain HTTP, bodies up to 1 MiB received within 30 s, 1000 requests at the same
  // time and 64 of them in handlers.
  function Local(port: nat): Config {
    Config("127.0.0.1", port, Plain, 1024 * 1024, 30_000, 1000, 64)
  }

  datatype Error =
    | AddressInUse
    | PermissionDenied
    // The host or port of the Config cannot be listened on.
    | InvalidAddress
    // The certificate or key file is missing, unreadable or not usable for a server.
    | InvalidCertificate(message: string)
    // The server was stopped.
    | Stopped
    // Reply was already called for this exchange.
    | AlreadyAnswered
    // The client went away before the response was sent.
    | ConnectionLost
    // The body of the request has more bytes than the limit (Stream.Read only).
    | BodyTooLarge
    // No more of the body came for Config.bodyTimeoutMilliseconds (Stream.Read only).
    | BodyTooSlow
    | Other(message: string)

  // ---------------------------------------------------------------- your own loop

  // An open listening socket. Obtained from Listen.
  class {:extern "Listener"} Listener {
    // Waits for the next request, already received in full.
    method {:extern "Accept"} Accept() returns (r: Result<Exchange, Error>)

    // Stops listening. Requests not accepted yet are answered with 503; accepted ones have a few
    // seconds to be answered, so Reply first. A blocked or later Accept returns Failure(Stopped).
    method {:extern "Stop"} Stop()
  }

  // One request waiting for its response. Reply to every exchange: an unanswered one keeps its
  // client waiting and counts towards maxRequests.
  class {:extern "Exchange"} Exchange {
    method {:extern "Verb"} Verb() returns (name: string)
    method {:extern "Path"} Path() returns (path: string)
    method {:extern "Query"} Query() returns (query: string)
    method {:extern "Headers"} Headers() returns (headers: Headers)
    method {:extern "Body"} Body() returns (body: seq<uint8>)

    // The IP address on the other side of the connection: of the client, or of a proxy in front of this server.
    method {:extern "Client"} Client() returns (address: string)
    method {:extern "Respond"} Respond(status: nat, headers: Headers, body: seq<uint8>) returns (r: Result<(), Error>)

    // The request as a value.
    method Request() returns (request: Request) {
      var verb := Verb();
      var path := Path();
      var query := Query();
      var headers := Headers();
      var body := Body();
      var client := Client();
      return Message.Request(ParseMethod(verb), path, query, headers, body, client);
    }

    // Hands the response over and finishes the exchange, without waiting for the client to read it:
    // ConnectionLost means that the client is already known to be gone. Content-Length is set from
    // the body; a status outside 200..999, or a header HTTP does not allow, is sent as 500. HEAD
    // requests and 204/205/304 responses are sent without body.
    method Reply(response: Response) returns (r: Result<(), Error>) {
      r := Respond(response.status, response.headers, response.body);
    }
  }

  method {:extern "Plus.Http.ServerExterns", "Listen"} ListenOn(
    host: string, port: nat, tls: bool, certificatePath: string, keyPath: string,
    maxBodyBytes: nat, bodyTimeoutMilliseconds: nat, maxRequests: nat,
    isLive: bool, find: (Request, bool) -> Found)
    returns (r: Result<Listener, Error>)

  // Starts listening.
  method Listen(config: Config) returns (r: Result<Listener, Error>) {
    r := ListenWith(config, []);
  }

  method ListenWith(config: Config, live: seq<Live>) returns (r: Result<Listener, Error>) {
    var (tls, certificatePath, keyPath) :=
      match config.security
      case Plain => (false, "", "")
      case Tls(certificatePath, keyPath) => (true, certificatePath, keyPath);
    r := ListenOn(config.host, config.port, tls, certificatePath, keyPath,
                  config.maxBodyBytes, config.bodyTimeoutMilliseconds, config.maxRequests,
                  live != [], (request: Request, isSocket: bool) => Find(live, request, isSocket));
  }

  // ---------------------------------------------------------------- pure handlers

  // A server working in the background. Obtained from Start.
  class {:extern "Running"} Running {
    // Stops listening, gives requests in progress a few seconds to finish, and returns. Those still
    // waiting for a handler then get 503; a handler that is still running ends on its own.
    method {:extern "Stop"} Stop()

    // Returns when the server has been stopped, which only Stop does.
    method {:extern "Wait"} Wait()
      decreases *

    // Returns when the process is asked to end (SIGTERM, or Ctrl-C), or when the server has been stopped.
    // Finish then answers the requests in progress; a second signal ends the process at once.
    method {:extern "WaitForSignal"} WaitForSignal()
      decreases *

    // As Stop, with 30 seconds instead of 5. Then waits for the handlers that are still running, however long they take.
    method {:extern "Finish"} Finish()
  }

  method {:extern "Plus.Http.ServerExterns", "Run"} RunOn<State>(
    listener: Listener, step: (State, Request) -> (State, Response), initial: State)
    returns (r: Result<Running, Error>)

  // Serves requests in the background with a pure step function, starting from `initial`.
  //
  // `step` runs in parallel, one call per processor at most. All the same there is one order of the
  // requests, in which each one is answered with `step(state, request).1` and leaves the state
  // `step(state, request).0` to the next; a request answered before another arrives comes first in
  // it. `step` can be evaluated twice for a request, and only the second result is used; it is not
  // evaluated for a request whose client left while it was waiting.
  // This is sound because `step` is a `->` function: it cannot read or change the heap.
  method Start<State>(config: Config, step: (State, Request) -> (State, Response), initial: State)
    returns (r: Result<Running, Error>)
  {
    var listener :- Listen(config);
    r := RunOn(listener, step, initial);
  }

  // Start, then wait. Returns when listening fails; or, with Stopped, after the process was asked to end (SIGTERM,
  // or Ctrl-C) and the requests in progress were answered.
  method ServeWith<State>(config: Config, step: (State, Request) -> (State, Response), initial: State)
    returns (failure: Error)
    decreases *
  {
    var started := Start(config, step, initial);
    if started.Failure? {
      return started.error;
    }
    started.value.WaitForSignal();
    started.value.Finish();
    return Stopped;
  }

  // The step function of a routed API, for Start and ServeWith. The state and the responses after
  // any requests are those of Router.Run on the same requests, in the order described at Start.
  function Routed<State>(routes: seq<Router.Route<State>>): (State, Request) -> (State, Response) {
    (state: State, request: Request) => Router.Dispatch(routes, state, request)
  }

  // Serves a routed API. Returns like ServeWith.
  method Serve<State>(config: Config, routes: seq<Router.Route<State>>, initial: State)
    returns (failure: Error)
    decreases *
  {
    failure := ServeWith(config, Routed(routes), initial);
  }

  // ---------------------------------------------------------------- handlers with effects

  // Answers requests, many at the same time, on different threads: see Handling.Handler, which is also what the methods here take.
  //
  // Handle has no `modifies` clause, so all it can change are objects it made itself, and through externs the world
  // outside. ServeHandler and ServeWhile keep the rest of the program from changing anything meanwhile. For state that
  // handlers do share, use Plus.Shared.
  //
  // A handler that fails an `expect` answers 500, and the reason goes to standard error; the server goes on.
  trait {:termination false} Handler extends Handling.Handler {}

  // These two return only when no handler is running any more. A method that returned earlier would not be
  // safe: its caller could go on and change objects that handlers read.

  method {:extern "Plus.Http.ServerExterns", "RunHandler"} RunHandlerOn(
    listener: Listener, handler: Handling.Handler, threads: nat)
    returns (failure: Error)
    decreases *

  method {:extern "Plus.Http.ServerExterns", "RunHandlerWhile"} RunHandlerWhile<T>(
    listener: Listener, handler: Handling.Handler, threads: nat, program: Program<T>)
    returns (r: Result<T, Error>)
    decreases *

  // Serves requests with a handler, and with the live ones for what they are for. Returns like ServeWith.
  method ServeHandler(config: Config, handler: Handling.Handler, live: seq<Live> := []) returns (failure: Error)
    decreases *
  {
    var listening := ListenWith(config, live);
    if listening.Failure? { return listening.error; }
    failure := RunHandlerOn(listening.value, handler, config.handlerThreads);
  }

  // What a program does while it serves. No `modifies` clause either, for the same reason.
  trait {:termination false} Program<T> {
    method Run() returns (result: T)
      decreases *
  }

  // Serves requests with a handler while `program` runs, then stops: requests in progress get a few
  // seconds to finish, like in Running.Stop. Returns when no handler is running any more, so a
  // handler that never ends keeps it from returning.
  method ServeWhile<T>(config: Config, handler: Handling.Handler, program: Program<T>, live: seq<Live> := [])
    returns (r: Result<T, Error>)
    decreases *
  {
    var listener :- ListenWith(config, live);
    r := RunHandlerWhile(listener, handler, config.handlerThreads, program);
  }

  // ---------------------------------------------------------------- live: streams and WebSockets

  // What does not fit into "a whole request, then a whole response". The rules for Handler hold here too: no
  // `modifies`, many at the same time, 500 for a failed `expect`. Every one has a thread of its own for as long as it
  // takes, and counts towards maxRequests, so set that to the number of clients that can be connected. They do not
  // count towards handlerThreads.
  datatype Live =
    // Requests with this method and path. The body can have maxBodyBytes, or those of the Config.
    | Streaming(verb: Method, path: string, streamHandler: StreamHandler, maxBodyBytes: Option<nat> := None)
    // WebSockets opened at this path, by programs and by the pages of this server and of `origins`; pages of other
    // sites get 403 (see Origins.IsFromElsewhere). A message can have the maxBodyBytes of the Config. Other requests for the
    // path go to the ordinary handler.
    | Sockets(path: string, socketHandler: SocketHandler, origins: seq<string> := [])

  trait {:termination false} StreamHandler {
    // The request has no body: it comes from stream.Read. Returns a whole response, or None after having sent one with
    // stream.Start and stream.Write. A response that comes back after Start breaks the connection instead, so that the
    // client does not take what it has for everything.
    method Handle(request: Request, parameters: Router.Parameters, stream: Stream) returns (response: Option<Response>)
      decreases *
  }

  trait {:termination false} SocketHandler {
    // Asked before the connection is opened: a response refuses it. The place to look at who it is.
    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *

    // Talks until one side has enough. The socket is closed when this returns.
    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
  }

  // The two directions of one request. Of no use any more after the handler returned.
  class {:extern "Stream"} Stream {
    // The next bytes of the body of the request, as soon as there are any; it is at its end when they are empty.
    method {:extern "Read"} Read() returns (r: Result<seq<uint8>, Error>)

    method {:extern "StartRaw"} StartRaw(status: nat, headers: Headers) returns (r: Result<(), Error>)

    // Sends some of the body of the response at once; waits while the client is slower than this, until
    // Kestrel gives up a client that takes less than 240 bytes a second. Without a Start
    // before it, the response is a 200 without a type.
    method {:extern "Write"} Write(bytes: seq<uint8>) returns (r: Result<(), Error>)

    // Writes `count` bytes of an open file, from `from` on, as Write does, but without bringing them into the program: they
    // go from the file into the buffers of the server, some 256 KiB at a time. After a Start, whose Content-Length has to
    // match. Fails with ConnectionLost when the file has fewer bytes. When the file cannot be read, `unread` says why.
    method {:extern "SendFrom"} SendFrom(file: Files.ByteReader, from: nat, count: nat) returns (unread: string, r: Result<(), Error>)

    // Waits, and says whether to go on: false at once when the client went away or when the server is stopping. An
    // endless handler asks between two pieces, or else the server breaks its connection after a few seconds.
    method {:extern "Wait"} Wait(milliseconds: nat) returns (open: bool)

    // Adds these headers to the response, whichever way it is sent: by Start, by a first Write, or returned by the
    // handler. A header that the response has already stays as it is. One that HTTP does not allow is left out. Call it before
    // the response has started; see Plus.Http.Middleware.Behind.
    method {:extern "AlwaysSend"} AlwaysSend(headers: Headers)

    // Is it a HEAD request, whose response has no body?
    method {:extern "IsHead"} IsHead() returns (head: bool)

    // Sends the status and the headers. The body of `head` is sent too, when there is one. With a Content-Length, the
    // bytes written later must be as many as it says. A HEAD request is over after the headers: Write
    // fails with ConnectionLost, and what the handler returns then does not matter.
    method Start(head: Response) returns (r: Result<(), Error>) {
      r := StartRaw(head.status, head.headers);
      if r.Success? && head.body != [] {
        r := Write(head.body);
      }
    }
  }

  // When the open file was changed, in milliseconds since 1970; not known for what is no file.
  method {:extern "Plus.Http.ServerExterns", "Modified"} ModifiedOf(file: Files.ByteReader) returns (known: bool, milliseconds: int)

  // What is answered to a request whose body could not be read.
  function Refusal(error: Error): Response {
    match error
    case BodyTooLarge => TextResponse(413, "Payload Too Large\n").WithHeader("Connection", "close")
    case BodyTooSlow => TextResponse(408, "Request Timeout\n").WithHeader("Connection", "close")
    case _ => BadRequestResponse("the body could not be read")
  }

  // What a request is for, before its body is read.
  datatype Found =
    | Ordinary
    | ForStream(streamHandler: StreamHandler, parameters: Router.Parameters, maxBodyBytes: Option<nat>)
    | ForSocket(socketHandler: SocketHandler, parameters: Router.Parameters)
    | Refused(response: Response)

  // The first live handler for the request. HEAD can go to a GET, as in Router.
  function Find(live: seq<Live>, request: Request, isSocket: bool): Found {
    match request.Segments()
    case Failure(_) => Ordinary
    case Success(segments) =>
      if isSocket then FindSocket(live, request, segments)
      else
        var found := FindStream(live, request.verb, segments);
        if found.Ordinary? && request.verb == HEAD then FindStream(live, GET, segments) else found
  }

  function FindStream(live: seq<Live>, verb: Method, segments: seq<string>): Found {
    if |live| == 0 then Ordinary
    else
      match live[0]
      case Streaming(verb_, path, handler, most) =>
        if verb_ != verb then FindStream(live[1..], verb, segments)
        else (
          match Router.Match(Router.P(path), segments)
          case Some(parameters) => ForStream(handler, parameters, most)
          case None => FindStream(live[1..], verb, segments))
      case Sockets(_, _, _) => FindStream(live[1..], verb, segments)
  }

  function FindSocket(live: seq<Live>, request: Request, segments: seq<string>): Found {
    if |live| == 0 then Ordinary
    else
      match live[0]
      case Streaming(_, _, _, _) => FindSocket(live[1..], request, segments)
      case Sockets(path, handler, origins) =>
        match Router.Match(Router.P(path), segments)
        case None => FindSocket(live[1..], request, segments)
        case Some(parameters) =>
          if !Origins.IsFromElsewhere(request, origins) then ForSocket(handler, parameters)
          else Refused(TextResponse(403, "This page may not open a WebSocket here\n"))
  }

  // A socket is only opened where all pages may do so, or for a page that may, or for a program that is no browser.
  lemma SocketsAreForTheWelcome(live: seq<Live>, request: Request)
    ensures var found := Find(live, request, true);
            found.ForSocket? ==>
              exists one <- live :: one.Sockets? && one.socketHandler == found.socketHandler
                                    && !Origins.IsFromElsewhere(request, one.origins)
  {
    if request.Segments().Success? { SocketIsWelcome(live, request, request.Segments().value); }
  }

  lemma SocketIsWelcome(live: seq<Live>, request: Request, segments: seq<string>)
    ensures var found := FindSocket(live, request, segments);
            found.ForSocket? ==>
              exists one <- live :: one.Sockets? && one.socketHandler == found.socketHandler
                                    && !Origins.IsFromElsewhere(request, one.origins)
  {
    if |live| > 0 {
      SocketIsWelcome(live[1..], request, segments);
      var found, later := FindSocket(live, request, segments), FindSocket(live[1..], request, segments);
      if found.ForSocket? {
        if found == later {
          var one :| one in live[1..] && one.Sockets? && one.socketHandler == found.socketHandler
                     && !Origins.IsFromElsewhere(request, one.origins);
          assert one in live;
        } else {
          assert live[0] in live;
        }
      }
    }
  }
}
