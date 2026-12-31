// Plus.Http.Middleware: handlers around another handler, for what every request has in common.
//   Logged(Cors(app)): each one is a Server.Handler, so they can be stacked in any order.
module Plus.Http.Middleware {
  import opened Std.Wrappers
  import opened Message
  import Router
  import Server
  import Handling
  import Clock
  import Console
  import Date
  import Format
  import Log
  import Origins
  import Text
  import WebSocket

  // ---------------------------------------------------------------- log

  // "2026-01-31T09:05:00.250Z GET /notes 200 3 ms". Without the query, which can hold secrets.
  function LogLine(started: Clock.Instant, request: Request, response: Response, milliseconds: int): string {
    Date.FormatUnix(started.unixMilliseconds) + " " + Text.Printable(MethodName(request.verb)) + " "
    + Text.Printable(request.path) + " " + Format.Nat(response.status) + " " + Format.Int(milliseconds) + " ms"
  }

  // With a log of Plus.Log: "GET /notes", status=200, milliseconds=3; an error when the server failed. Without one, `plain` on standard error.
  method Report(log: Option<Log.Log>, plain: string, request: Request, what: Log.Field, milliseconds: int) {
    if log.Some? {
      log.value.Say(if IsServerError(what) then Log.Level.Error else Log.Level.Info, MethodName(request.verb) + " " + request.path, [what, Log.Number("milliseconds", milliseconds)]);
    } else {
      var _ := Console.WriteErrorLine(plain);
    }
  }

  function Status(status: nat): Log.Field { Log.Number("status", status) }

  // What was live has no status: kind=stream
  function Kind(kind: string): Log.Field { Log.Text("kind", kind) }

  predicate IsServerError(what: Log.Field) { what.0 == "status" && what.1.Number? && what.1.exponent == 0 && what.1.mantissa >= 500 }

  // Writes a line to standard error for every request, when it is answered.
  class Logged extends Server.Handler {
    const next: Handling.Handler
    const log: Option<Log.Log>
    constructor (next: Handling.Handler, log: Option<Log.Log> := None) { this.next := next; this.log := log; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var started := Clock.Now();
      var before := Clock.Monotonic();
      response := next.Handle(request);
      var after := Clock.Monotonic();
      var took := Clock.MillisecondsBetween(before, after);
      Report(log, LogLine(started, request, response, took), request, Status(response.status), took);
    }
  }

  // The same for live handlers. How long it took is all there is to say about them.
  function LiveLine(started: Clock.Instant, request: Request, what: string, milliseconds: int): string {
    Date.FormatUnix(started.unixMilliseconds) + " " + Text.Printable(MethodName(request.verb)) + " "
    + Text.Printable(request.path) + " " + what + " " + Format.Int(milliseconds) + " ms"
  }

  class LoggedStream extends Server.StreamHandler {
    const next: Server.StreamHandler
    const log: Option<Log.Log>
    constructor (next: Server.StreamHandler, log: Option<Log.Log> := None) { this.next := next; this.log := log; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var started := Clock.Now();
      var before := Clock.Monotonic();
      response := next.Handle(request, parameters, stream);
      var after := Clock.Monotonic();
      var what := if response.Some? then Status(response.value.status) else Kind("stream");
      var took := Clock.MillisecondsBetween(before, after);
      Report(log, LiveLine(started, request, if response.Some? then Format.Nat(response.value.status) else "stream", took), request, what, took);
    }
  }

  class LoggedSocket extends Server.SocketHandler {
    const next: Server.SocketHandler
    const log: Option<Log.Log>
    constructor (next: Server.SocketHandler, log: Option<Log.Log> := None) { this.next := next; this.log := log; }

    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      var started := Clock.Now();
      refusal := next.Refuse(request, parameters);
      if refusal.Some? { Report(log, LiveLine(started, request, Format.Nat(refusal.value.status), 0), request, Status(refusal.value.status), 0); }
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      var started := Clock.Now();
      var before := Clock.Monotonic();
      next.Handle(request, parameters, socket);
      var after := Clock.Monotonic();
      var took := Clock.MillisecondsBetween(before, after);
      Report(log, LiveLine(started, request, "socket", took), request, Kind("socket"), took);
    }
  }

  // ---------------------------------------------------------------- checks and changes

  // Answers with what `check` returns, or lets `next` answer when it returns None.
  class Checked extends Server.Handler {
    const check: Request -> Option<Response>
    const next: Handling.Handler
    constructor (check: Request -> Option<Response>, next: Handling.Handler) {
      this.check, this.next := check, next;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var refusal := check(request);
      if refusal.Some? { return refusal.value; }
      response := next.Handle(request);
    }
  }

  // The same check for a stream and for WebSockets: these do not pass through the handlers around the ordinary one.
  method CheckedLive(check: Request -> Option<Response>, live: Server.Live) returns (checked: Server.Live) {
    match live
    case Streaming(_, _, handler, _) =>
      var stream := new CheckedStream(check, handler);
      return live.(streamHandler := stream);
    case Sockets(_, handler, _) =>
      var socket := new CheckedSocket(check, handler);
      return live.(socketHandler := socket);
  }

  class CheckedStream extends Server.StreamHandler {
    const check: Request -> Option<Response>
    const next: Server.StreamHandler
    constructor (check: Request -> Option<Response>, next: Server.StreamHandler) { this.check, this.next := check, next; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      response := check(request);
      if response.None? { response := next.Handle(request, parameters, stream); }
    }
  }

  class CheckedSocket extends Server.SocketHandler {
    const check: Request -> Option<Response>
    const next: Server.SocketHandler
    constructor (check: Request -> Option<Response>, next: Server.SocketHandler) { this.check, this.next := check, next; }

    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      refusal := check(request);
      if refusal.None? { refusal := next.Refuse(request, parameters); }
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      next.Handle(request, parameters, socket);
    }
  }

  // For a server whose users are known by a cookie (Sessions): a browser sends the cookie along when a page of another
  // site posts a form here, so such requests are refused, unless the site is one of `origins`. Reading is allowed: a GET
  // must not change anything.
  function OwnPagesOnly(origins: seq<string> := []): Request -> Option<Response> {
    (request: Request) =>
      if !Origins.IsReading(request.verb) && Origins.IsFromElsewhere(request, origins)
      then Some(TextResponse(403, "This request comes from a page of another site\n")) else None
  }

  lemma ElsewhereIsRefused(request: Request, origins: seq<string>)
    requires request.Header("Sec-Fetch-Site") == Some("cross-site") && !Origins.IsReading(request.verb)
    requires request.Header("Origin").GetOr("") !in origins && "*" !in origins
    ensures OwnPagesOnly(origins)(request).Some?
  {}

  // Answers only under these names, such as "notes.example.com" or "localhost:8080". A page elsewhere can give a name of its own the
  // address of this machine; then a browser takes both for one site, and lets the page read everything (DNS rebinding). So
  // a server that knows no users, and trusts whoever can reach it, needs this.
  function OnlyHosts(hosts: seq<string>): Request -> Option<Response> {
    (request: Request) =>
      var asked := request.Header("Host").GetOr("");
      if IsOneOf(asked, hosts) then None
      else Some(TextResponse(421, "This server has another name\n"))
  }

  predicate IsOneOf(asked: string, hosts: seq<string>) {
    exists host <- hosts :: Text.EqualsIgnoreAsciiCase(host, asked)
  } by method {
    for i := 0 to |hosts|
      invariant forall host <- hosts[..i] :: !Text.EqualsIgnoreAsciiCase(host, asked)
    {
      if Text.EqualsIgnoreAsciiCase(hosts[i], asked) { return true; }
    }
    return false;
  }

  // The names of this machine for itself.
  function LocalHosts(port: nat): seq<string> {
    var names := ["localhost", "127.0.0.1", "[::1]"];
    seq(3, i requires 0 <= i < 3 => names[i] + ":" + Format.Nat(port)) + (if port == 80 || port == 443 then names else [])
  }

  // Changes every response: Changed((request, response) => response.WithHeader("X-Frame-Options", "DENY"), app).
  class Changed extends Server.Handler {
    const change: (Request, Response) -> Response
    const next: Handling.Handler
    constructor (change: (Request, Response) -> Response, next: Handling.Handler) {
      this.change, this.next := change, next;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      response := next.Handle(request);
      response := change(request, response);
    }
  }

  // ---------------------------------------------------------------- CORS

  // Which web pages of other origins may use this server from a browser.
  datatype CorsPolicy = CorsPolicy(
    origins: seq<string>,       // "https://app.example.com"; ["*"] for any page
    methods: seq<Method>,
    headers: seq<string>,       // request headers besides the simple ones, such as "Content-Type"
    maxAgeSeconds: nat)         // how long a browser remembers the answer

  // Any page, with the usual methods and headers. There are no cookies in this: browsers only send them to
  // another origin when the server allows credentials, which this module never does.
  const AnyOrigin := CorsPolicy(["*"], [GET, HEAD, POST, PUT, PATCH, DELETE], ["Authorization", "Content-Type"], 600)

  // The value of Access-Control-Allow-Origin for a request, or None when its origin is not allowed.
  function AllowedOrigin(policy: CorsPolicy, request: Request): Option<string> {
    match request.Header("Origin")
    case None => None
    case Some(origin) =>
      if "*" in policy.origins then Some("*") else if origin in policy.origins then Some(origin) else None
  }

  // The browser's question before the real request.
  predicate IsPreflight(request: Request) {
    request.verb == OPTIONS && request.Header("Origin").Some?
    && request.Header("Access-Control-Request-Method").Some?
  }

  // Responses differ by origin, so caches must keep them apart. Added to a Vary that is already there.
  function VaryByOrigin(response: Response): (r: Response)
    ensures r.status == response.status && r.body == response.body
  {
    response.WithHeader("Vary", Text.Join(HeaderValues(response.headers, "Vary") + ["Origin"], ", "))
  }

  function WithCors(policy: CorsPolicy, request: Request, response: Response): (r: Response)
    ensures r.status == response.status && r.body == response.body
  {
    match AllowedOrigin(policy, request)
    case None => VaryByOrigin(response)
    case Some(origin) => VaryByOrigin(response).WithHeader("Access-Control-Allow-Origin", origin)
  }

  function Preflight(policy: CorsPolicy, request: Request): Response {
    var response := WithCors(policy, request, EmptyResponse(204));
    if AllowedOrigin(policy, request).None? then response
    else
      response.WithHeader("Access-Control-Allow-Methods", Text.Join(MethodNames(policy.methods), ", "))
              .WithHeader("Access-Control-Allow-Headers", Text.Join(policy.headers, ", "))
              .WithHeader("Access-Control-Max-Age", Format.Nat(policy.maxAgeSeconds))
  }

  class Cors extends Server.Handler {
    const policy: CorsPolicy
    const next: Handling.Handler
    constructor (policy: CorsPolicy, next: Handling.Handler) {
      this.policy, this.next := policy, next;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if IsPreflight(request) { return Preflight(policy, request); }
      response := next.Handle(request);
      response := WithCors(policy, request, response);
    }
  }

  // An origin that is not in the policy never gets permission.
  lemma OtherOriginsGetNothing(policy: CorsPolicy, request: Request, response: Response, origin: string)
    requires request.Header("Origin") == Some(origin) && origin !in policy.origins && "*" !in policy.origins
    requires response.Header("Access-Control-Allow-Origin").None?
    ensures WithCors(policy, request, response).Header("Access-Control-Allow-Origin").None?
  {
    var value := Text.Join(HeaderValues(response.headers, "Vary") + ["Origin"], ", ");
    HeaderValueOfSet(response.headers, "Vary", value, "Access-Control-Allow-Origin");
  }
}
