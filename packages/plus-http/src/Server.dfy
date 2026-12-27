// Plus.Http.Server: an HTTP/1.1 server. Externs in ServerExterns.cs.
//
// Two levels:
//   - Serve / ServeWith run a pure state machine: the only effect in the program is this call.
//   - Listen, Listener.Accept and Exchange.Reply are the pieces underneath, for programs whose
//     handlers need effects (files, clocks, other servers): write the loop yourself.
// Requests are handled one at a time, in arrival order.
module Plus.Http.Server {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Router

  datatype Config = Config(
    host: string,         // an IP address or host name to listen on; "*" for every address
    port: nat,
    maxBodyBytes: nat)    // larger request bodies are answered with 413 and never reach the program

  // This machine only, bodies up to 1 MiB.
  function Local(port: nat): Config {
    Config("127.0.0.1", port, 1024 * 1024)
  }

  datatype Error =
    | AddressInUse
    | PermissionDenied
    // The host or port of the Config cannot be listened on.
    | InvalidAddress
    // The listener was stopped.
    | Stopped
    // Reply was already called for this exchange.
    | AlreadyAnswered
    // The client went away before the response was sent.
    | ConnectionLost
    | Other(message: string)

  // An open listening socket. Obtained from Listen.
  class {:extern "Listener"} Listener {
    // Waits for the next request. Clients that fail while sending are skipped.
    method {:extern "Accept"} Accept() returns (r: Result<Exchange, Error>)

    // Stops listening; a blocked or later Accept returns Failure(Stopped).
    method {:extern "Stop"} Stop()
  }

  // One request waiting for its response.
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

    // Sends the response and finishes the exchange. Content-Length is set from the body; a status
    // outside 100..999 is sent as 500. HEAD requests and 204/304 responses are sent without body.
    method Reply(response: Response) returns (r: Result<(), Error>) {
      r := Respond(response.status, response.headers, response.body);
    }
  }

  method {:extern "Plus.Http.ServerExterns", "Listen"} ListenOn(host: string, port: nat, maxBodyBytes: nat)
    returns (r: Result<Listener, Error>)

  // Starts listening.
  method Listen(config: Config) returns (r: Result<Listener, Error>) {
    r := ListenOn(config.host, config.port, config.maxBodyBytes);
  }

  // Serves requests forever with a pure step function, starting from `initial`: each request is
  // answered with `step(state, request).1` and the state becomes `step(state, request).0`.
  // Returns only on failure: at once when listening fails, later when the listener breaks.
  method ServeWith<State>(config: Config, step: (State, Request) -> (State, Response), initial: State)
    returns (failure: Error)
    decreases *
  {
    var listening := Listen(config);
    if listening.Failure? {
      return listening.error;
    }
    var listener := listening.value;
    var state := initial;
    while true
      decreases *
    {
      var accepted := listener.Accept();
      if accepted.Failure? {
        return accepted.error;
      }
      var request := accepted.value.Request();
      var (next, response) := step(state, request);
      state := next;
      var _ := accepted.value.Reply(response);   // a client that left does not stop the server
    }
  }

  // Serves a routed API: ServeWith over Router.Dispatch. After any requests, the state and the
  // responses are those of Router.Run on the same requests.
  method Serve<State>(config: Config, routes: seq<Router.Route<State>>, initial: State)
    returns (failure: Error)
    decreases *
  {
    failure := ServeWith(config, (state: State, request: Request) => Router.Dispatch(routes, state, request), initial);
  }
}
