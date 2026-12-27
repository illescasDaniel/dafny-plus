// Forms, files, cookies and raw bodies as inputs, and users known by a cookie.
module FormApiTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import opened Plus.Rest
  import opened Plus.Actions
  import Plus.Http.Forms
  import Plus.Http.Sessions
  import Plus.Json
  import Plus.OpenApi
  import Plus.RestServer
  import Plus.Text
  import Plus.Utf8
  import S = Plus.Schema

  datatype Action =
    | Publish(title: string, year: Option<nat>, photo: Forms.Part, more: seq<Forms.Part>)
    | Rename(title: string)
    | Picture(theme: Option<string>, bytes: seq<uint8>)
    | WhoAmI

  function Endpoints(): seq<Endpoint<Action>> {
    [Post("/photos", Input4(FormField("title", S.StringsBetween(1, 10)), OptionalFormField("year", S.Nats()),
                            FormFile("photo", "The <best> one"), FormFiles("more"),
                            (title, year, photo, more) => Publish(title, year, photo, more))),
     Post("/names", Input1(FormField("title", S.Strings()), title => Rename(title))),
     Put("/picture", Input2(OptionalCookie("theme", S.Strings()), BodyBytes("image/*"), (theme, bytes) => Picture(theme, bytes))),
     Get("/me", NoInput(WhoAmI)).NeedsToken().AnswersWith(200, "text/csv"),
     Post("/me", NoInput(WhoAmI)).NeedsToken()]
  }

  const TheApi := Api("Photos", "1", Endpoints(), Some("__Host-session"))

  function Decided(request: Request): Decision<Action> {
    Decide(Endpoints(), Routes(Endpoints()), request, TheApi.tokenCookie)
  }

  function Form(path: string, parts: seq<Forms.Part>): Request {
    Request(POST, path, "", [("Content-Type", Forms.ContentTypeOf("b"))], Forms.Write(parts, "b"))
  }

  const Photo := Forms.FilePart("photo", "me.png", "image/png", [137, 80])

  method {:test} FormsAreRead() {
    var other := Forms.FilePart("more", "a", "x/y", [1]);
    var full := Decided(Form("/photos", [Forms.TextPart("title", "Año"), Forms.TextPart("year", "2026"), Photo, other, other]));
    expect full == Do(Publish("Año", Some(2026), Photo, [other, other]));
    var little := Decided(Form("/photos", [Forms.TextPart("title", "x"), Forms.TextPart("year", ""), Photo]));
    expect little == Do(Publish("x", None, Photo, []));

    var wrong := Decided(Form("/photos", [Forms.TextPart("title", ""), Forms.TextPart("year", "x")]));
    expect wrong.Respond? && wrong.response.status == 422;
    var text := wrong.response.BodyText().GetOr("");
    expect Text.Contains(text, "{\"in\":\"form\",\"name\":\"title\"") && Text.Contains(text, "\"name\":\"year\"")
        && Text.Contains(text, "\"name\":\"photo\""), text;

    var simple := Request(POST, "/names", "", [("Content-Type", "application/x-www-form-urlencoded")], Utf8.Encode("title=a+b"));
    expect Decided(simple) == Do(Rename("a b"));
    var json := Decided(simple.(headers := [("Content-Type", "application/json")]));
    expect json.Respond? && json.response.status == 415;
    var broken := Decided(Form("/names", []).(body := [1, 2]));
    expect broken.Respond? && broken.response.status == 400;
  }

  method {:test} BytesAndCookies() {
    var request := Request(PUT, "/picture", "", [("Content-Type", "image/png"), ("Cookie", "theme=dark")], [1, 2]);
    expect Decided(request) == Do(Picture(Some("dark"), [1, 2]));
    var text := Decided(request.(headers := [("Content-Type", "text/plain")]));
    expect text.Respond? && text.response.status == 415;
  }

  function Me(verb: Method, headers: Headers): Request { Request(verb, "/me", "", headers, []) }

  method {:test} TokensInCookies() {
    var cookie := ("Cookie", "__Host-session=t0ken");
    expect Decided(Me(GET, [])).Respond?;
    expect Decided(Me(GET, [cookie, ("Sec-Fetch-Site", "cross-site")])) == Do(WhoAmI);
    expect Decided(Me(POST, [cookie, ("Sec-Fetch-Site", "same-origin")])) == Do(WhoAmI);
    var stranger := Decided(Me(POST, [cookie, ("Sec-Fetch-Site", "cross-site")]));
    expect stranger.Respond? && stranger.response.status == 403;
    // A header cannot be sent by a page of another site, so it needs no such check.
    expect Decided(Me(POST, [("Authorization", "Bearer x"), ("Sec-Fetch-Site", "cross-site")])) == Do(WhoAmI);
  }

  method {:test} DocumentedToo() {
    expect Mistakes(TheApi) == [];
    var document := Json.Write(OpenApi.Document(TheApi));
    expect Text.Contains(document, "\"multipart/form-data\":{\"schema\":{\"type\":\"object\",\"properties\":{\"title\":{\"type\":\"string\""), document;
    expect Text.Contains(document, "\"photo\":{\"type\":\"string\",\"format\":\"binary\",\"description\":\"The <best> one\"}"), document;
    expect Text.Contains(document, "\"required\":[\"title\",\"photo\"]") && Text.Contains(document, "\"image/*\":{}");
    expect Text.Contains(document, "\"application/x-www-form-urlencoded\"") && Text.Contains(document, "\"in\":\"cookie\"");
    expect Text.Contains(document, "\"cookie\":{\"type\":\"apiKey\",\"in\":\"cookie\",\"name\":\"__Host-session\"}");
    expect Text.Contains(document, "\"security\":[{\"bearer\":[]},{\"cookie\":[]}]") && Text.Contains(document, "\"text/csv\":{}");
    expect Text.Contains(OpenApi.Page(TheApi, "/x"), "The &lt;best&gt; one");
    var mixed := Api("", "", [Post("/x", Input2(FormField("a", S.Strings()), Body(S.Strings()), (a, b) => Rename(a + b)))]);
    expect Mistakes(mixed) == [TwoBodies("POST /x")];
    var ids := (ids: seq<int>) => Rename("");
    var lists := [Get("/a", Input1(QueryList("ids", S.Ints()), ids)), Get("/b", Input1(QueryOr("ids", S.ListOf(S.Ints()), []), ids)),
                  Get("/c", Input1(OptionalQuery("ids", S.OptionOf(S.ListOf(S.Ints()))), (ids: Option<Option<seq<int>>>) => Rename("")))];
    expect Mistakes(Api("", "", lists)) == [NotAsText("GET /b", "ids"), NotAsText("GET /c", "ids")];
    var who := [Get("/who", Input1(Rest.Me(S.Strings()), (name: string) => Rename(name)))];
    expect UsesOfMe(TheApi.endpoints + who, 0) == [NoNames("GET /who")];
  }

  // Users who log in with a form and are known by a session from then on.
  class Service extends RestServer.UserService<Action, string> {
    const sessions: Sessions.Sessions
    constructor (sessions: Sessions.Sessions) { this.sessions := sessions; }

    ghost predicate Accepts(action: Action, user: Option<string>) { action.WhoAmI? ==> user.Some? }

    method Identify(token: string) returns (r: Result<string, Response>)
      decreases *
    {
      var data := sessions.Of(token);
      return if data.Success? && data.value.Some? then Success(data.value.value) else Failure(UnauthorizedResponse("no"));
    }

    method Handle(action: Action, user: Option<string>, request: Request) returns (response: Response)
      requires Accepts(action, user)
      decreases *
    {
      match action
      case WhoAmI => response := TextResponse(200, user.value);
      case Rename(name) =>
        var begun := sessions.Begin(request, EmptyResponse(204), name);
        response := if begun.Success? then begun.value else EmptyResponse(500);
      case _ => response := EmptyResponse(204);
    }
  }

  lemma EndpointsFit(service: Service)
    ensures RestServer.FitsUsers(Endpoints(), service)
  {
    var endpoints := Endpoints();
    forall i, call: Call, user: Option<string>
      | 0 <= i < |endpoints| && user.Some? == endpoints[i].needsToken && endpoints[i].input.read(call).Success?
      ensures service.Accepts(endpoints[i].input.read(call).value, user)
    {
      if i >= 3 { assert user.Some?; } else { assert !endpoints[i].input.read(call).value.WhoAmI?; }
    }
  }

  method {:test} LoggingIn()
    decreases *
  {
    hide Endpoints;
    var store := new Sessions.Memory();
    var sessions := new Sessions.Sessions(store);
    var service := new Service(sessions);
    EndpointsFit(service);
    var made := RestServer.NewWithUsers(TheApi, service);
    expect made.Success?;
    var login := made.value.Handle(Form("/names", [Forms.TextPart("title", "ana")]));
    expect login.status == 204;
    var cookie := login.Header("Set-Cookie").GetOr("");
    var pair := Text.Split(cookie, ';')[0];
    var me := made.value.Handle(Request(GET, "/me", "", [("Cookie", pair)], []));
    expect me.BodyText() == Success("ana");
    var other := made.value.Handle(Request(GET, "/me", "", [("Cookie", pair + "x")], []));
    expect other.status == 401;
  }
}
