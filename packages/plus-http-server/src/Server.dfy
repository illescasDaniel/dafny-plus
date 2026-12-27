// Plus.Http.Server: an HTTP and HTTPS server. Externs in ServerExterns.cs, over Kestrel.
//
// Three levels:
//   - Serve / ServeWith / Start run a pure state machine: the only effect in the program is this call.
//   - ServeHandler / ServeWhile run a Handler, whose method can have effects: files, clocks, databases,
//     other servers.
//   - Listen, Listener.Accept and Exchange.Reply are the pieces underneath, for your own loop.
// Requests are received, handled and answered in parallel, except that your own loop handles them as
// it likes.
module Plus.Http.Server {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Router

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
    method {:extern "Respond"} Respond(status: nat, headers: Headers, body: seq<uint8>) returns (r: Result<(), Error>)

    // The request as a value.
    method Request() returns (request: Request) {
      var verb := Verb();
      var path := Path();
      var query := Query();
      var headers := Headers();
      var body := Body();
      return Message.Request(ParseMethod(verb), path, query, headers, body);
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
    maxBodyBytes: nat, bodyTimeoutMilliseconds: nat, maxRequests: nat)
    returns (r: Result<Listener, Error>)

  // Starts listening.
  method Listen(config: Config) returns (r: Result<Listener, Error>) {
    var (tls, certificatePath, keyPath) :=
      match config.security
      case Plain => (false, "", "")
      case Tls(certificatePath, keyPath) => (true, certificatePath, keyPath);
    r := ListenOn(config.host, config.port, tls, certificatePath, keyPath,
                  config.maxBodyBytes, config.bodyTimeoutMilliseconds, config.maxRequests);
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

    // Stop, then waits for the handlers that are still running, however long they take.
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

  // Answers requests, many at the same time, on different threads.
  //
  // Why this is safe: Handle has no `modifies` clause, so Dafny rejects an implementation that changes
  // the handler or any other object that existed before the call. All it can change are objects it made
  // itself, and through externs the world outside. ServeHandler and ServeWhile keep the rest of the
  // program from changing anything meanwhile. For state that handlers do share, use Plus.Shared.
  //
  // A handler that fails an `expect` answers 500, and the reason goes to standard error; the server goes on.
  trait {:termination false} Handler {
    method Handle(request: Request) returns (response: Response)
      decreases *
  }

  // These two return only when no handler is running any more. A method that returned earlier would not be
  // safe: its caller could go on and change objects that handlers read.

  method {:extern "Plus.Http.ServerExterns", "RunHandler"} RunHandlerOn(
    listener: Listener, handler: Handler, threads: nat)
    returns (failure: Error)
    decreases *

  method {:extern "Plus.Http.ServerExterns", "RunHandlerWhile"} RunHandlerWhile<T>(
    listener: Listener, handler: Handler, threads: nat, program: Program<T>)
    returns (r: Result<T, Error>)
    decreases *

  // Serves requests with a handler. Returns like ServeWith.
  method ServeHandler(config: Config, handler: Handler) returns (failure: Error)
    decreases *
  {
    var listening := Listen(config);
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
  method ServeWhile<T>(config: Config, handler: Handler, program: Program<T>) returns (r: Result<T, Error>)
    decreases *
  {
    var listener :- Listen(config);
    r := RunHandlerWhile(listener, handler, config.handlerThreads, program);
  }
}
