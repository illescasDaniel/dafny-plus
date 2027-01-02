// One check before everything (Middleware.Gate), and headers for all answers.
module PlusGateTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import Plus.Http.Client
  import Plus.Http.Middleware
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Http.WebSocket
  import Plus.Utf8

  const Port := 18479
  const Base := "http://127.0.0.1:18479"
  const Patient := Client.Options(20_000, true)
  const Always: Headers := [("Content-Security-Policy", "default-src 'self'"), ("Cache-Control", "no-store"),
                            ("bad name", "x"), ("X-Bad", "a\r\nb")]
  const Usual: Headers := [("Content-Security-Policy", "default-src 'self'"), ("Cache-Control", "no-store")]

  // Lets through who has the key.
  class Key extends Middleware.Gate {
    constructor () {}
    method Check(request: Request) returns (refusal: Option<Response>)
      decreases *
    {
      return if request.Header("X-Key") == Some("yes") || request.Parameter("key") == Some("yes") then None
             else Some(TextResponse(401, "who?"));
    }
  }

  class App extends Server.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      return TextResponse(200, "app");
    }
  }

  // "/start" sends its answer itself, "/back" returns it with a header of its own.
  class Two extends Server.StreamHandler {
    constructor () {}
    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      if request.path == "/back" { return Some(TextResponse(200, "back").WithHeader("cache-control", "max-age=1")); }
      var started := stream.Start(EmptyResponse(200));
      var written := stream.Write(Utf8.Encode("start"));
      return None;
    }
  }

  class Say extends Server.SocketHandler {
    constructor () {}
    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      return None;
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      var _ := socket.Send(WebSocket.Text("in"));
    }
  }

  class Visit extends Server.Program<bool> {
    constructor () {}
    method Run() returns (result: bool)
      decreases *
    {
      var paths := ["/", "/start", "/back"];
      var bodies := ["app", "start", "back"];
      for i := 0 to 3 {
        var refused := Client.Get(Base + paths[i]);
        expect refused.Success? && refused.value.status == 401, paths[i];
        expect refused.value.Header("Content-Security-Policy") == Some("default-src 'self'"), paths[i];
        expect refused.value.Header("Cache-Control") == Some("no-store") && refused.value.Header("X-Bad") == None, paths[i];
        var welcome := Client.Send(GET, Base + paths[i], [("X-Key", "yes")], [], Patient);
        expect welcome.Success? && welcome.value.status == 200 && welcome.value.body == Utf8.Encode(bodies[i]), paths[i];
        expect welcome.value.Header("Content-Security-Policy") == Some("default-src 'self'"), paths[i];
        // A header that the answer has stays, and comes once.
        var caching := HeaderValues(welcome.value.headers, "Cache-Control");
        expect caching == [if i == 2 then "max-age=1" else "no-store"], paths[i];
      }
      var closed := WebSocket.Connect(Base + "/socket");
      expect closed.Failure?;
      var open := WebSocket.Connect(Base + "/socket?key=yes");
      expect open.Success?;
      var message := open.value.Receive();
      expect message == Success(WebSocket.Text("in"));
      open.value.Close();
      return true;
    }
  }

  method {:test} Headers_() {
    var response := TextResponse(200, "x").WithHeader("cache-control", "max-age=1");
    var with_ := Middleware.WithDefaults(response, Usual);
    expect with_.headers == response.headers + [Usual[0]];
    var twice := Middleware.WithDefaults(EmptyResponse(204), [("A", "1"), ("A", "2")]);
    expect twice.headers == [("A", "1"), ("A", "2")];
    expect Middleware.WithDefaults(response, []) == response;
  }

  method {:test} OneGate()
    decreases *
  {
    var key := new Key();
    var app := new App();
    var two := new Two();
    var say := new Say();
    // A bad header spoils an ordinary answer, as any bad header of a handler does; a live answer goes without it.
    var gated := new Middleware.Gated(key, app, Usual);
    var live := Middleware.AllBehind(key,
      [Server.Streaming(GET, "/start", two), Server.Streaming(GET, "/back", two), Server.Sockets("/socket", say)], Always);
    var visit := new Visit();
    var r := Server.ServeWhile(Server.Local(Port), gated, visit, live);
    expect r == Success(true);
  }
}
