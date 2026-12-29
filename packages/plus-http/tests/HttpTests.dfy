// Run with `lem test`. A full request/response round trip needs a second process and is covered
// by examples/http-notes with scripts/check.sh.
module PlusHttpTests {
  import opened Plus.Http.Message
  import Plus.Http.Router
  import Plus.Http.Client
  import Plus.Utf8
  import Plus.Json
  import opened Std.Wrappers

  // ---------------------------------------------------------------- messages

  method {:test} Methods() {
    expect ParseMethod("GET") == GET && ParseMethod("DELETE") == DELETE;
    expect ParseMethod("get") == Custom("get");
    expect MethodName(PATCH) == "PATCH" && MethodName(Custom("PURGE")) == "PURGE";
  }

  method {:test} HeadersIgnoreCase() {
    var headers := [("Content-Type", "text/plain"), ("X-Tag", "a"), ("x-tag", "b")];
    expect HeaderValue(headers, "content-type") == Some("text/plain");
    expect HeaderValue(headers, "X-TAG") == Some("a");
    expect HeaderValue(headers, "Accept") == None;
    var changed := SetHeader(headers, "x-TAG", "c");
    expect changed == [("Content-Type", "text/plain"), ("x-TAG", "c")];
    expect RemoveHeader(headers, "CONTENT-TYPE") == [("X-Tag", "a"), ("x-tag", "b")];
  }

  method {:test} RequestAccessors() {
    var request := Request(GET, "/users/a%20b", "page=2&q=x+y", [("Accept", "*/*")], Utf8.Encode("hola ñ"));
    expect request.Segments() == Success(["users", "a b"]);
    expect request.Parameter("q") == Some("x y");
    expect request.Parameter("missing") == None;
    expect request.Header("accept") == Some("*/*");
    expect request.BodyText() == Success("hola ñ");
  }

  method {:test} ResponseHelpers() {
    var response := TextResponse(201, "ok");
    expect response.status == 201 && response.IsSuccess();
    expect response.Header("content-type") == Some("text/plain; charset=utf-8");
    expect response.BodyText() == Success("ok");
    var json := JsonResponse(200, Json.Object([("a", Json.OfInt(1))]));
    expect json.Header("Content-Type") == Some("application/json");
    expect json.BodyText() == Success("{\"a\":1}\n");
    var a := (j: Json.Json) => Json.Field(j, "a", Json.AsNat);
    expect json.BodyJson(a) == Success(1);
    var wrong := TextResponse(200, "{\"a\":\"x\"}").BodyJson(a);
    expect wrong.Failure? && DescribeBodyError(wrong.error) == "a must be a whole number";
    expect BytesResponse(200, "x", [0xFF]).BodyJson(a).Failure?;
    expect MethodNotAllowedResponse([GET, PUT]).Header("Allow") == Some("GET, PUT");
    expect NotFoundResponse().status == 404 && EmptyResponse(204).body == [];
  }

  // ---------------------------------------------------------------- router

  method {:test} Patterns() {
    expect Router.P("/users/{id}/notes") == [Router.Literal("users"), Router.Parameter("id"), Router.Literal("notes")];
    expect Router.P("/") == [];
    expect Router.Match(Router.P("/users/{id}"), ["users", "42"]) == Some(map["id" := "42"]);
    expect Router.Match(Router.P("/users/{id}"), ["users"]) == None;
    expect Router.Match(Router.P("/users/{id}"), ["groups", "42"]) == None;
    expect Router.Match(Router.P("/{a}/{a}"), ["x", "x"]) == Some(map["a" := "x"]);
    expect Router.Match(Router.P("/{a}/{a}"), ["x", "y"]) == None;
    expect Router.Fill(Router.P("/users/{id}"), map["id" := "42"]) == Some(["users", "42"]);
  }

  // A counter API: the state is a number.
  function Routes(): seq<Router.Route<int>> {
    [ Router.Route(GET, Router.P("/count"),
                   (count: int, request: Request, parameters: Router.Parameters) => (count, TextResponse(200, "count"))),
      Router.Route(POST, Router.P("/count/{step}"),
                   (count: int, request: Request, parameters: Router.Parameters) =>
                     (count + (if "step" in parameters then |parameters["step"]| else 0), EmptyResponse(204))),
      Router.Route(GET, Router.P("/count/{anything}"),
                   (count: int, request: Request, parameters: Router.Parameters) => (count, TextResponse(200, "second"))) ]
  }

  function Ask(verb: Method, path: string): Request {
    Request(verb, path, "", [], [])
  }

  method {:test} Dispatching() {
    var routes := Routes();
    expect Router.Resolve(routes, Ask(GET, "/count")) == Router.Found(0, map[]);
    expect Router.Resolve(routes, Ask(POST, "/count/abc")) == Router.Found(1, map["step" := "abc"]);
    expect Router.Resolve(routes, Ask(GET, "/count/abc")) == Router.Found(2, map["anything" := "abc"]);
    expect Router.Resolve(routes, Ask(DELETE, "/count")) == Router.MethodNotAllowed([GET, HEAD]);
    expect Router.Resolve(routes, Ask(HEAD, "/count")) == Router.Found(0, map[]);
    expect Router.Resolve(routes, Ask(PUT, "/count/1")) == Router.MethodNotAllowed([POST, GET, HEAD]);
    expect Router.Resolve(routes, Ask(GET, "/nothing")) == Router.NotFound;
    expect Router.Resolve(routes + routes, Ask(PUT, "/count/1")) == Router.MethodNotAllowed([POST, GET, HEAD]);
    expect Router.Resolve(routes, Ask(GET, "/count/%zz")) == Router.BadPath;

    var (state, response) := Router.Dispatch(routes, 10, Ask(POST, "/count/abc"));
    expect state == 13 && response.status == 204;
    var (same, missing) := Router.Dispatch(routes, 10, Ask(GET, "/nothing"));
    expect same == 10 && missing.status == 404;
    var (_, notAllowed) := Router.Dispatch(routes, 10, Ask(DELETE, "/count"));
    expect notAllowed.status == 405 && notAllowed.Header("Allow") == Some("GET, HEAD");

    var (final, responses) := Router.Run(routes, 0, [Ask(POST, "/count/ab"), Ask(GET, "/x"), Ask(POST, "/count/abc")]);
    expect final == 5;
    expect |responses| == 3 && responses[1].status == 404;
  }

  // ---------------------------------------------------------------- client, failure paths (with a server: plus-http-server/tests)

  method {:test} ClientErrorsAreValues() {
    var notAUrl := Client.Get("not a url");
    expect notAUrl == Failure(Client.InvalidUrl("not a url"));
    var wrongScheme := Client.Get("ftp://example.com/");
    expect wrongScheme == Failure(Client.InvalidUrl("ftp://example.com/"));
    // Port 9 (discard) on this machine: nothing listens there.
    var refused := Client.Send(GET, "http://127.0.0.1:9/", [], [], Client.Options(5000, true));
    expect refused.Failure? && refused.error.ConnectionFailed?;
  }

  // Not one byte of these goes out: a line break in a value would begin a header, or a request, of its own.
  method {:test} HeadersThatCannotBeSent() {
    var headers := [("X-Name", "x\r\n\r\nGET /admin HTTP/1.1"), ("X-Name", "a\nb"), ("X-Name", "a\0"), ("", "a"), ("a b", "c"),
                    ("a:b", "c"), ("X-A\r\nX-Evil", "1"), ("Xñ", "1"), ("Content-Type", "a\r\nb: c")];
    for i := 0 to |headers| {
      var sent := Client.Send(GET, "http://127.0.0.1:9/", [headers[i]], []);
      expect sent.Failure? && sent.error.Other?, sent;
      var answer := Client.Open(GET, "http://127.0.0.1:9/", [headers[i]], []);
      expect answer.Failure? && answer.error.Other?;
      var begun := Client.Begin(PUT, "http://127.0.0.1:9/", [headers[i]]);
      expect begun.Failure? && begun.error.Other?;
    }
  }
}
