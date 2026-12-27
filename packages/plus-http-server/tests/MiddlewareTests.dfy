module MiddlewareTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Http.Middleware
  import Plus.Http.Server
  import Plus.Clock

  class Echo extends Server.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response) {
      return BytesResponse(200, "text/plain", request.body).WithHeader("Vary", "Accept");
    }
  }

  function Refuse(request: Request): Option<Response> {
    if request.path == "/secret" then Some(EmptyResponse(403)) else None
  }

  method {:test} Stack() decreases * {
    var policy := AnyOrigin.(origins := ["https://a.example"]);
    var echo := new Echo();
    var checked := new Checked(Refuse, echo);
    var cors := new Cors(policy, checked);
    var changed := new Changed((request: Request, response: Response) => response.WithHeader("X-Frame-Options", "DENY"), cors);
    var app := new Logged(changed);

    var asked := Request(POST, "/x", "", [("origin", "https://a.example")], [1, 2]);
    var allowed := app.Handle(asked);
    expect allowed.status == 200 && allowed.body == [1, 2];
    expect allowed.Header("Access-Control-Allow-Origin") == Some("https://a.example");
    expect allowed.Header("Vary") == Some("Accept, Origin") && allowed.Header("x-frame-options") == Some("DENY");

    var other := app.Handle(asked.(headers := [("Origin", "https://b.example")]));
    expect other.status == 200 && other.Header("Access-Control-Allow-Origin") == None;
    var secret := app.Handle(asked.(path := "/secret"));
    expect secret.status == 403;

    var question := [("Origin", "https://a.example"), ("Access-Control-Request-Method", "PUT")];
    var preflight := app.Handle(asked.(verb := OPTIONS, headers := question));
    expect preflight.status == 204 && preflight.body == [];
    expect preflight.Header("Access-Control-Allow-Methods") == Some("GET, HEAD, POST, PUT, PATCH, DELETE");
    var refused := app.Handle(asked.(verb := OPTIONS, headers := question[0 := ("Origin", "null")]));
    expect refused.Header("Access-Control-Allow-Methods") == None;
  }

  method {:test} Log() {
    var line := LogLine(Clock.Instant(1500), Request(GET, "/a\nb", "token=1", [], []), EmptyResponse(204), 12);
    expect line == "1970-01-01T00:00:01.500Z GET /a?b 204 12 ms", line;
  }
}
