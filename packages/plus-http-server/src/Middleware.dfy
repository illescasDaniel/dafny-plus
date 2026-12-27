// Plus.Http.Middleware: handlers around another handler, for what every request has in common.
//   Logged(Cors(app)): each one is a Server.Handler, so they can be stacked in any order.
module Plus.Http.Middleware {
  import opened Std.Wrappers
  import opened Message
  import Server
  import Clock
  import Console
  import Date
  import Format
  import Text

  // ---------------------------------------------------------------- log

  // "2026-01-31T09:05:00.250Z GET /notes 200 3 ms". Without the query, which can hold secrets, and
  // with control characters of the path (there can be none in a well-formed request) as '?'.
  function LogLine(started: Clock.Instant, request: Request, response: Response, milliseconds: int): string {
    Date.FormatUnix(started.unixMilliseconds) + " " + Printable(MethodName(request.verb)) + " "
    + Printable(request.path) + " " + Format.Nat(response.status) + " " + Format.Int(milliseconds) + " ms"
  }

  function Printable(s: string): string {
    seq(|s|, i requires 0 <= i < |s| => if ' ' <= s[i] && s[i] != '\U{7f}' then s[i] else '?')
  }

  // Writes a line to standard error for every request, when it is answered.
  class Logged extends Server.Handler {
    const next: Server.Handler
    constructor (next: Server.Handler) { this.next := next; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var started := Clock.Now();
      var before := Clock.Monotonic();
      response := next.Handle(request);
      var after := Clock.Monotonic();
      var _ := Console.WriteErrorLine(LogLine(started, request, response, Clock.MillisecondsBetween(before, after)));
    }
  }

  // ---------------------------------------------------------------- checks and changes

  // Answers with what `check` returns, or lets `next` answer when it returns None.
  class Checked extends Server.Handler {
    const check: Request -> Option<Response>
    const next: Server.Handler
    constructor (check: Request -> Option<Response>, next: Server.Handler) {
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

  // Changes every response: Changed((request, response) => response.WithHeader("X-Frame-Options", "DENY"), app).
  class Changed extends Server.Handler {
    const change: (Request, Response) -> Response
    const next: Server.Handler
    constructor (change: (Request, Response) -> Response, next: Server.Handler) {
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
    match response.Header("Vary")
    case None => response.WithHeader("Vary", "Origin")
    case Some(value) => response.WithHeader("Vary", value + ", Origin")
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
    const next: Server.Handler
    constructor (policy: CorsPolicy, next: Server.Handler) {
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
    var value := match response.Header("Vary") case None => "Origin" case Some(v) => v + ", Origin";
    HeaderValueOfSet(response.headers, "Vary", value, "Access-Control-Allow-Origin");
  }
}
