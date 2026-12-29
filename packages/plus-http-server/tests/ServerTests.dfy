// A real client against a real server, in one process: the server works in the background.
module PlusHttpServerTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Http.Client
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Utf8
  import Plus.Clock
  import Plus.Format
  import Plus.Parse
  import Plus.Shared

  const Port := 18473
  const Base := "http://127.0.0.1:18473"
  const Patient := Client.Options(20_000, true)

  datatype State = State(count: nat, last: seq<Request>)

  // Handles every request by its path; remembers it, except for the paths that only read.
  function Step(state: State, request: Request): (State, Response) {
    var next := State(state.count + 1, [request]);
    match request.path
    case "/count" => (state, TextResponse(200, if state.count == 3 then "three" else "other"))
    case "/no-content" => (next, Response(204, [], [1, 2, 3]))
    case "/early" => (next, Response(100, [], []))
    case "/bad-header" => (next, TextResponse(200, "x").WithHeader("Bad", "a\r\nInjected: yes"))
    case "/accent" => (next, TextResponse(200, "x").WithHeader("Name", "ñandú"))
    case "/length" => (next, TextResponse(200, "four").WithHeader("Content-Length", "2"))
    case "/moved" => (next, EmptyResponse(302).WithHeader("Location", "/count"))
    case _ => (next, BytesResponse(200, "application/octet-stream", request.body))
  }

  method StartHere(config: Server.Config) returns (running: Server.Running) {
    var started := Server.Start(config, Step, State(0, []));
    expect started.Success?, "cannot start a server on port 18473";
    return started.value;
  }

  method Ask(verb: Method, path: string, body: string := "", options: Client.Options := Patient)
    returns (response: Response)
  {
    var r := Client.Send(verb, Base + path, [], Utf8.Encode(body), options);
    expect r.Success?, "no response";
    return r.value;
  }

  method {:test} RoundTrips() {
    var running := StartHere(Server.Local(Port));

    var echo := Ask(POST, "/echo", "ñ and 😀");
    expect echo.status == 200 && echo.BodyText() == Success("ñ and 😀");
    expect echo.Header("content-type") == Some("application/octet-stream");
    expect echo.Header("Server") == None;
    var empty := Ask(GET, "/echo");
    expect empty.status == 200 && empty.body == [];
    var before := Ask(GET, "/count");
    expect before.BodyText() == Success("other");
    var _ := Ask(PUT, "/echo", "x");
    var after := Ask(GET, "/count");          // the reads did not count
    expect after.BodyText() == Success("three");

    var head := Ask(HEAD, "/count");
    expect head.status == 200 && head.body == [] && head.Header("Content-Length") == Some("5");
    var noContent := Ask(GET, "/no-content");
    expect noContent.status == 204 && noContent.body == [];
    var early := Ask(GET, "/early");
    expect early.status == 500;
    var badHeader := Ask(GET, "/bad-header");
    expect badHeader.status == 500 && badHeader.Header("Injected") == None;
    var accent := Ask(GET, "/accent");
    expect accent.status == 200 && accent.Header("Name") == Some("ñandú");
    var length := Ask(GET, "/length");
    expect length.BodyText() == Success("four");

    var followed := Ask(GET, "/moved");
    expect followed.status == 200;
    var notFollowed := Ask(GET, "/moved", "", Client.Options(20_000, false));
    expect notFollowed.status == 302 && notFollowed.Header("Location") == Some("/count");

    running.Stop();
    running.Stop();                           // harmless
    var afterStop := Client.Get(Base + "/count");
    expect afterStop.Failure? && afterStop.error.ConnectionFailed?;
  }

  method {:test} Limits() {
    var small := StartHere(Server.Local(Port).(maxBodyBytes := 4));
    var fits := Ask(POST, "/echo", "1234");
    expect fits.status == 200;
    var tooLong := Ask(POST, "/echo", "12345");
    expect tooLong.status == 413;
    var next := Ask(POST, "/echo", "1234");
    expect next.status == 200;
    // Far more than fits into the buffers of a connection: the answer comes all the same.
    for i := 0 to 3 {
      var huge := Ask(POST, "/echo", seq(12_000_000, _ => 'x'));
      expect huge.status == 413;
    }
    small.Stop();

    var full := StartHere(Server.Local(Port).(maxRequests := 0));
    var refused := Ask(GET, "/count");
    expect refused.status == 503;
    full.Stop();

    var single := StartHere(Server.Local(Port).(maxRequests := 1));   // each request frees its place
    for i := 0 to 20 {
      var r := Ask(POST, "/echo", "x");
      expect r.status == 200;
    }
    single.Stop();
  }

  function Count(count: nat, request: Request, parameters: Router.Parameters): (nat, Response) {
    (count + 1, TextResponse(200, if "name" in parameters then parameters["name"] else ""))
  }

  method {:test} RoutedServer() {
    var routes := [Router.Route(GET, Router.P("/hello/{name}"), Count)];
    var started := Server.Start(Server.Local(Port), Server.Routed(routes), 0);
    expect started.Success?;
    var hello := Ask(GET, "/hello/a%2Fb");    // an encoded slash stays inside its segment
    expect hello.BodyText() == Success("a/b");
    var missing := Ask(GET, "/nothing");
    expect missing.status == 404;
    var notAllowed := Ask(DELETE, "/hello/x");
    expect notAllowed.status == 405 && notAllowed.Header("Allow") == Some("GET, HEAD");
    var head := Ask(HEAD, "/hello/ana");
    expect head.status == 200 && head.body == [] && head.Header("Content-Length") == Some("3");
    started.value.Stop();
  }

  // The client gives up before the program accepts its request.
  method {:test} AcceptAndReply() {
    var listening := Server.Listen(Server.Local(Port));
    expect listening.Success?;
    var listener := listening.value;
    var impatient := Client.Send(POST, Base + "/a%20b?x=1&y", [("X-Test", "yes")], [7], Client.Options(1000, true));
    expect impatient == Failure(Client.Timeout);
    var again := Client.Send(GET, Base + "/second", [], [], Client.Options(1000, true));
    expect again == Failure(Client.Timeout);

    var accepted := listener.Accept();
    expect accepted.Success?;
    var request := accepted.value.Request();
    expect request.verb == POST && request.path == "/a%20b" && request.query == "x=1&y" && request.body == [7];
    expect request.Header("x-test") == Some("yes");
    var reply := accepted.value.Reply(EmptyResponse(200));
    expect reply == Failure(Server.ConnectionLost);
    var twice := accepted.value.Reply(EmptyResponse(200));
    expect twice == Failure(Server.AlreadyAnswered);

    listener.Stop();                          // the second request was never accepted
    var afterStop := listener.Accept();
    expect afterStop == Failure(Server.Stopped);
  }

  method {:test} ListenErrors() {
    var first := Server.Listen(Server.Local(Port));
    expect first.Success?, "cannot listen on port 18473";
    var second := Server.Listen(Server.Local(Port));
    expect second == Failure(Server.AddressInUse);
    first.value.Stop();
    var again := Server.Listen(Server.Local(Port));
    expect again.Success?, "the port is free again after Stop";
    again.value.Stop();

    var badPort := Server.Listen(Server.Local(70000));
    expect badPort == Failure(Server.InvalidAddress);
    var notMine := Server.Listen(Server.Local(Port).(host := "192.0.2.1"));   // reserved for documentation
    expect notMine == Failure(Server.InvalidAddress);
    var noCertificate := Server.Listen(Server.Local(Port).(security := Server.Tls("missing.pem", "missing.pem")));
    expect noCertificate.Failure? && noCertificate.error.InvalidCertificate?;
  }

  // ---------------------------------------------------------------- handlers with effects

  class Effects extends Server.Handler {
    const handled: Shared.Variable<nat>
    constructor (handled: Shared.Variable<nat>) { this.handled := handled; }

    method Handle(request: Request) returns (response: Response) {
      match request.path {
        case "/fail" =>
          expect request.body != [], "a body, for this test";
          response := EmptyResponse(200);
        // Answers only when another handler answers meanwhile.
        case "/nested" =>
          response := Ask(GET, "/work");
        // "/deep?30": thirty handlers that wait for each other, many more than there are processors.
        case "/deep" =>
          var more := Parse.Nat(request.query).GetOr(0);
          if more == 0 { return TextResponse(200, "bottom"); }
          response := Ask(GET, "/deep?" + Format.Nat(more - 1));
        case "/slow" =>
          Clock.Sleep(1500);
          var _ := handled.Update((n: nat) => (n + 100, ()));
          response := EmptyResponse(200);
        case _ =>
          var before := handled.Update((n: nat) => (n + 1, n));
          response := TextResponse(200, "handled");
      }
    }
  }

  class AskThem extends Server.Program<string> {
    constructor () {}

    method Run() returns (answer: string) {
      var failed := Ask(GET, "/fail");
      expect failed.status == 500;
      var nested := Ask(GET, "/nested");
      expect nested.status == 200;
      var before := Clock.Monotonic();
      var deep := Ask(GET, "/deep?30");
      var after := Clock.Monotonic();
      expect deep.BodyText() == Success("bottom");
      expect Clock.MillisecondsBetween(before, after) < 5000, "there are too few threads for handlers that wait";
      var text := nested.BodyText();
      expect text.Success?;
      var slow := Client.Send(GET, Base + "/slow", [], [], Client.Options(500, true));
      expect slow == Failure(Client.Timeout);
      return text.value;
    }
  }

  method {:test} HandlersWithEffects() decreases * {
    var handled := Shared.NewVariable(0);
    var effects := new Effects(handled);
    var ask := new AskThem();
    var ended := Server.ServeWhile(Server.Local(Port), effects, ask);
    expect ended == Success("handled");
    var count := handled.Read();              // "/slow" was finished, though its client left
    expect count == 101;
    var gone := Client.Get(Base + "/work");
    expect gone.Failure?, "the server still runs";
    var failed := Server.ServeWhile(Server.Local(70000), effects, ask);
    expect failed == Failure(Server.InvalidAddress);
  }
}
