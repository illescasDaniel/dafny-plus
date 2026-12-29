module RestTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened R = Plus.Rest
  import opened Plus.Actions
  import Plus.RestServer
  import Plus.OpenApi
  import Plus.Shared
  import Plus.Json
  import Plus.Plain
  import Plus.Text
  import Plus.Clock
  import Plus.Utf8
  import S = Plus.Schema

  // ---------------------------------------------------------------- a small API

  datatype Note = Note(id: nat, title: string)
  datatype Order = ById | ByTitle

  datatype Action =
    | ListNotes(limit: int, order: Order, tags: seq<string>)
    | CreateNote(title: string)
    | ReadNote(id: nat)
    | DeleteNote(id: nat, version: Option<string>)

  function NoteSchema(): S.Schema<Note> {
    S.Object2("Note",
      S.Required("id", S.Nats(), from := (note: Note) => note.id),
      S.Required("title", S.Strings(), from := (note: Note) => note.title),
      make := (id, title) => Note(id, title))
  }

  function NewNote(): S.Schema<string> {
    S.Object1("NewNote", NewTitle(), make := title => title)
  }

  function NewTitle(): S.Field<string, string> {
    S.Required("title", S.StringsBetween(1, 10), from := (title: string) => title, description := "Shown <in> lists")
  }

  function ListInput(): Input<Action> {
    QueryOr("limit", S.IntsBetween(1, 100), 20).And(QueryOr("order", S.Choice([("id", ById), ("title", ByTitle)]), ById))
           .And(QueryList("tag", S.StringsBetween(1, 5))).To((limit, order, tags) => ListNotes(limit, order, tags))
  }

  function CreateInput(): Input<Action> { Body(NewNote()).To(title => CreateNote(title)) }
  function ReadInput(): Input<Action> { Path("id", S.Nats()).To(id => ReadNote(id)) }
  function DeleteInput(): Input<Action> {
    Path("id", S.Nats()).And(OptionalHeader("If-Match", S.Strings())).To((id, version) => DeleteNote(id, version))
  }

  function Notes(): Api<Action> {
    Api("Notes & more", "1.0", Group("Notes", "/notes", [
      Get("", ListInput()).Summary("All notes").Answers(200, S.ListOf(NoteSchema())),
      Post("", CreateInput()).Answers(201, NoteSchema(), "The new note").NeedsToken(),
      Get("/{id}", ReadInput()).Answers(200, NoteSchema()).AnswersOnly(404),
      Delete("/{id}", DeleteInput()).AnswersOnly(204).NeedsToken()]))
  }

  class Service extends RestServer.Service<Action> {
    const titles: Shared.Variable<seq<string>>
    constructor (titles: Shared.Variable<seq<string>>) { this.titles := titles; }

    ghost predicate Accepts(action: Action) {
      action.CreateNote? ==> action.title != ""
    }

    method Handle(action: Action, request: Request) returns (response: Response)
      requires Accepts(action)
    {
      match action
      case CreateNote(title) =>
        assert title != "";                       // no need to check it again
        var id := titles.Update((titles: seq<string>) => (titles + [title], |titles|));
        response := Created("/notes/1", NoteSchema(), Note(id, title));
      case ReadNote(id) =>
        var all := titles.Read();
        response := if id < |all| then Reply(200, NoteSchema(), Note(id, all[id]))
                    else ProblemResponse(404, "There is no such note.");
      case ListNotes(_, _, _) =>
        var all := titles.Read();
        var notes := seq(|all|, i requires 0 <= i < |all| => Note(i, all[i]));
        response := Reply(200, S.ListOf(NoteSchema()), notes);
      case DeleteNote(_, _) => response := NoContent();
    }
  }

  // The rules of the schema are what the service relies on.
  lemma NewNoteIsCorrect()
    ensures S.Correct(NewNote())
    ensures forall title: string :: NewNote().holds(title) ==> title != ""
  {
    S.BetweenIsCorrect(0, 0, 1, 10);
    S.OneIsCorrect("title", S.StringsBetween(1, 10), None, "Shown <in> lists");
    S.Object1IsCorrect("NewNote", NewTitle(), title => title);
  }

  lemma NotesFit(service: Service)
    ensures RestServer.Fits(Notes().endpoints, service)
  {
    NewNoteIsCorrect();
    forall call: Call ensures CreateInput().read(call).Success? ==> service.Accepts(CreateInput().read(call).value) {
      BodyHolds(NewNote(), call);
    }
    var endpoints := Notes().endpoints;
    assert endpoints[0].input == ListInput() && endpoints[1].input == CreateInput()
        && endpoints[2].input == ReadInput() && endpoints[3].input == DeleteInput();
  }

  method NewApp() returns (app: RestServer.App<Action, ()>) {
    var titles := Shared.NewVariable([]);
    var service := new Service(titles);
    NotesFit(service);
    var made := RestServer.New(Notes(), service);
    expect made.Success?;
    app := made.value;
  }

  // ---------------------------------------------------------------- tests, without a network

  const Json_ := ("Content-Type", "application/json; charset=utf-8")
  const Token := ("authorization", "bearer t0ken")

  method Ask(app: RestServer.App<Action, ()>, verb: Method, target: string, headers: Headers := [], body: string := "")
    returns (status: nat, text: string)
    decreases *
  {
    var at := IndexOf(target, '?', 0);
    var request := Request(verb, target[..at], if at < |target| then target[at + 1..] else "", headers, Utf8.Encode(body));
    var response := app.Handle(request);
    var decoded := response.BodyText();
    expect decoded.Success?;
    return response.status, decoded.value;
  }

  function IndexOf(s: string, c: char, i: nat): (r: nat)
    requires i <= |s|
    ensures i <= r <= |s|
    decreases |s| - i
  {
    if i == |s| || s[i] == c then i else IndexOf(s, c, i + 1)
  }

  method {:test} Requests() decreases * {
    var app := NewApp();
    var cases := [
      (POST, "/notes", [Json_, Token], "{\"title\":\"Milk\"}", 201, "{\"id\":0,\"title\":\"Milk\"}\n"),
      (GET, "/notes/0", [], "", 200, "{\"id\":0,\"title\":\"Milk\"}\n"),
      (HEAD, "/notes/0", [], "", 200, "{\"id\":0,\"title\":\"Milk\"}\n"),
      (GET, "/notes?limit=5&order=title&tag=a&tag=b", [], "", 200, "[{\"id\":0,\"title\":\"Milk\"}]\n"),
      (DELETE, "/notes/0", [Token], "", 204, "")];
    for i := 0 to |cases| {
      var (verb, target, headers, body, status, text) := cases[i];
      var gotStatus, gotText := Ask(app, verb, target, headers, body);
      expect (gotStatus, gotText) == (status, text), (gotStatus, gotText);
    }
  }

  // The status, and the part of the body that says what is wrong.
  method {:test} Refusals() decreases * {
    var app := NewApp();
    var cases := [
      (GET, "/notes?limit=0&order=x&tag=abcdef&tag=", [], "", 422,
       "\"errors\":[{\"in\":\"query\",\"name\":\"limit\",\"message\":\"must be at least 1\"}," +
       "{\"in\":\"query\",\"name\":\"order\",\"message\":\"must be one of: id, title\"}," +
       "{\"in\":\"query\",\"name\":\"tag\",\"message\":\"must have a length of at most 5\"}," +
       "{\"in\":\"query\",\"name\":\"tag\",\"message\":\"must have at least 1 character\"}]"),
      (GET, "/notes/-1", [], "", 422, "{\"in\":\"path\",\"name\":\"id\",\"message\":\"must be at least 0\"}"),
      (GET, "/notes/x", [], "", 422, "must be a whole number"),
      (POST, "/notes", [Token], "{\"title\":\"\"}", 422,
       "{\"in\":\"body\",\"pointer\":\"/title\",\"message\":\"must have at least 1 character\"}"),
      (POST, "/notes", [Token], "[]", 422, "\"pointer\":\"\",\"message\":\"must be an object\""),
      (POST, "/notes", [Token], "{", 400, "the JSON text ends too early"),
      (POST, "/notes", [Token, ("content-type", "text/plain")], "{}", 415, "must be application/json"),
      (POST, "/notes", [Json_], "{\"title\":\"x\"}", 401, "This needs a bearer token."),
      (POST, "/notes", [("Authorization", "Basic abc")], "{}", 401, "\"title\":\"Unauthorized\""),
      (PUT, "/notes", [], "", 405, "This path does not take PUT."),
      (POST, "/docs", [], "", 405, "This path does not take this method."),
      (OPTIONS, "/openapi.json", [], "", 405, "\"status\":405"),
      (GET, "/nothing", [], "", 404, "\"status\":404"),
      (GET, "/notes?a=%zz", [], "", 400, "The query is not well formed."),
      (GET, "/%ff", [], "", 400, "The path is not well formed.")];
    for i := 0 to |cases| {
      var (verb, target, headers, body, status, part) := cases[i];
      var gotStatus, gotText := Ask(app, verb, target, headers, body);
      expect gotStatus == status, (target, gotStatus, gotText);
      expect HasPart(gotText, part), gotText;
    }
  }

  predicate HasPart(text: string, part: string) {
    Text.Contains(text, part)
  }

  method {:test} FindsMistakes() {
    var id := Path("id", S.Nats()).To(id => ReadNote(id));
    var api := Api("", "", [Get("/a/{id}", id), Get("/a/{name}", id), Get("/a/b", NoInput(ReadNote(0))),
                            Post("/a/b", NoInput(ReadNote(0))), Get("c", NoInput(ReadNote(0)))]);
    var mistakes := Mistakes(api);
    expect mistakes == [
      NotInPath("GET /a/{name}", "id"), NotRead("GET /a/{name}", "name"), Unreachable("GET /a/{name}", "GET /a/{id}"),
      OtherNames("GET /a/{name}", "GET /a/{id}"), Unreachable("GET /a/b", "GET /a/{id}"), NotAPath("GET c")], mistakes;
    expect Mistakes(Notes()) == [];
    var other := S.Object1("Note", S.Required("other", S.Strings(), from := (text: string) => text), make := text => text);
    var twice := Api("", "", [Get("/a", NoInput(ReadNote(0))).Answers(200, S.ListOf(NoteSchema())),
                              Get("/b", NoInput(ReadNote(0))).Answers(200, NoteSchema()).Answers(201, other)]);
    expect Mistakes(twice) == [SameName("Note")];
    var odd := S.Object1("Page<Note>", S.Required("other", S.Strings(), from := (text: string) => text), make := text => text);
    expect Mistakes(Api("", "", [Get("/a", NoInput(ReadNote(0))).Answers(200, S.ListOf(odd))])) == [WrongName("Page<Note>")];
    var name := Path("name", S.Nats()).To(id => ReadNote(id));
    var names := Api("", "", [Get("/x/{id}/y", id), Put("/x/{name}/y", name), Put("/x/{id}/z", id)]);
    expect Mistakes(names) == [OtherNames("PUT /x/{name}/y", "GET /x/{id}/y")];
  }

  // What generated clients and checkers ask of the document: names that are there once, and methods that OpenAPI knows.
  method {:test} NamesInTheDocument() {
    var id := Path("id", S.Nats()).To(id => ReadNote(id));
    var none := NoInput(ReadNote(0));
    var own := S.Object1("Problem", S.Required("mine", S.Strings(), from := (text: string) => text), make := text => text);
    var api := Api("", "", [Get("/a/id", none).Answers(200, own), Get("/a/{id}", id), Get("/a-id", none), Get("/a_id_2", none),
                            Get("/a-id", none).(verb := Custom("SEARCH")), Get("/only", none).(verb := Custom("SEARCH"))]);
    expect Mistakes(api) == [];
    var text := Json.Write(OpenApi.Document(api));
    var ids := ["\"get_a_id\"", "\"get_a_id_2\"", "\"get_a_id_3\"", "\"get_a_id_2_2\""];
    for i := 0 to |ids| {
      var first := Text.Find(text, "\"operationId\":" + ids[i]);
      expect first.Some? && Text.Find(text, "\"operationId\":" + ids[i], first.value + 1).None?, (ids[i], text);
    }
    expect !HasPart(text, "search");
    expect HasPart(text, "\"Problem\":{\"type\":\"object\",\"properties\":{\"mine\"") && HasPart(text, "\"Problem_2\":{\"type\":\"object\",\"properties\":{\"title\"")
      && HasPart(text, "\"$ref\":\"#/components/schemas/Problem_2\""), text;
  }

  method {:test} Places() {
    expect Created("/notes/a b\r\nX: ñ%20/?q=1", S.Strings(), "").Header("Location") == Some("/notes/a%20b%0D%0AX:%20%C3%B1%20/?q=1");
  }

  // Many problems, which must not take long, and only the first are told.
  method {:test} ManyProblems() decreases * {
    var input := Body(S.ListOf(NewNote()));
    var bad := Text.Join(seq(20_000, _ => "{\"title\":1}"), ",");
    var read := input.read(Call(Request(POST, "/", "", [], Utf8.Encode("[" + bad + "]")), map[], []));
    expect read.Failure? && |read.error| == 20_000;
    var before := Clock.Monotonic();
    var response := RefusalResponse(read.error);
    var text := response.BodyText();
    var after := Clock.Monotonic();
    expect response.status == 422 && text.Success? && |text.value| < 20_000;
    expect HasPart(text.value, "These are the first 100 of 20000 problems.");
    var took := Clock.MillisecondsBetween(before, after);
    expect took < 2000, took;
  }

  method {:test} ContentTypes() {
    var cases := [
      ("application/json", true), ("Application/JSON ; Charset=UTF-8", true), ("application/merge-patch+json", true),
      ("application/json; charset=\"utf-8\"", true), ("application/json; charset=utf-16", false), ("+json", false),
      ("application/x-www-form-urlencoded", false), ("", false)];
    for i := 0 to |cases| {
      expect IsJson(Some(cases[i].0)) == cases[i].1, cases[i].0;
    }
    expect BearerToken(Request(GET, "/", "", [("Authorization", "Bearer   ")], [])) == None;
    expect Plain.Read(S.Times(), "0000-01-01T00:00:00+01:00").Failure?;
    expect Plain.Read(S.Times(), "2026-01-31T09:05:00Z").Success?;
  }

  // A form on a page of another site can be sent here without the browser asking first.
  method {:test} FormsOfOtherSites() decreases * {
    var api := Api("", "", [Get("/open", NoInput(Open)), Post("/open", NoInput(Open)), Put("/open", NoInput(Open))], None, ["https://friend.example"]);
    var identified := Shared.NewVariable(0);
    var service := new Answers(identified);
    var made := RestServer.NewWithUsers(api, service);
    expect made.Success?;
    var there := ("Origin", "https://bad.example");
    var cases := [
      (GET, [there], 200), (POST, [], 200), (POST, [there], 403), (POST, [there, ("Content-Type", "Text/Plain; charset=utf-8")], 403),
      (POST, [("Sec-Fetch-Site", "cross-site"), ("Content-Type", "multipart/form-data; boundary=x")], 403),
      (POST, [("Origin", "https://friend.example")], 200),
      (POST, [there, ("Content-Type", "application/json")], 200),        // the browser asked before: see Middleware.Cors
      (POST, [there, ("Authorization", "Bearer x")], 200), (PUT, [there], 200)];
    for i := 0 to |cases| {
      var response := made.value.Handle(Request(cases[i].0, "/open", "", [("Host", "here.example")] + cases[i].1, []));
      expect response.status == cases[i].2, (i, response.status);
    }
  }

  method {:test} Ids_() {
    expect Plain.Read(S.Ids(), "9223372036854775807") == Success(S.MostId);
    expect Plain.Read(S.Ids(), "9223372036854775808") == Failure(S.TooLarge(S.MostId));
    expect Plain.Read(S.Ids(), "-1").Failure? && Plain.Read(S.Ids(), "x").Failure?;
  }

  // ---------------------------------------------------------------- users

  datatype Question = Open | Mine(text: string)

  // Knows one token.
  class Answers extends RestServer.UserService<Question, nat> {
    const identified: Shared.Variable<nat>
    constructor (identified: Shared.Variable<nat>) { this.identified := identified; }

    ghost predicate Accepts(question: Question, user: Option<nat>) { question.Mine? ==> user.Some? }

    method Identify(token: string) returns (r: Result<nat, Response>) {
      var _ := identified.Update((n: nat) => (n + 1, ()));
      return if token == "seven" then Success(7) else Failure(UnauthorizedResponse("Who are you?"));
    }

    method Handle(question: Question, user: Option<nat>, request: Request) returns (response: Response)
      requires Accepts(question, user)
    {
      match question
      case Open => return TextResponse(200, if user.Some? then "you" else "anybody");
      case Mine(text) => return TextResponse(200, if user.value == 7 then "7 " + text else "?");
    }
  }

  function MineInput(): Input<Question> { Body(NewNote()).To(text => Mine(text)) }

  method {:test} Users() decreases * {
    var api := Api("", "", [Get("/open", NoInput(Open)), Post("/mine", MineInput()).NeedsToken()]);
    var identified := Shared.NewVariable(0);
    var service := new Answers(identified);
    assert RestServer.FitsUsers(api.endpoints, service) by {
      assert api.endpoints[0].input == NoInput(Open) && !api.endpoints[0].needsToken && api.endpoints[1].needsToken;
    }
    var made := RestServer.NewWithUsers(api, service);
    expect made.Success?;
    var app := made.value;
    var good, bad := [("Authorization", "Bearer seven")], [("Authorization", "Bearer x")];
    var cases := [
      (GET, "/open", bad, "", 200, "anybody", 0),                       // nobody asks who it is
      (POST, "/mine", [], "{", 401, "This needs a bearer token.", 0),
      (POST, "/mine", bad, "{", 401, "Who are you?", 1),                // and the body was not looked at
      (POST, "/mine", good, "{", 400, "ends too early", 2),
      (POST, "/mine", good, "{\"title\":\"x\"}", 200, "7 x", 3)];
    for i := 0 to |cases| {
      var (verb, target, headers, body, status, part, count) := cases[i];
      var request := Request(verb, target, "", headers, Utf8.Encode(body));
      var response := app.Handle(request);
      var text := response.BodyText();
      expect response.status == status && text.Success? && HasPart(text.value, part), (target, status, text);
      var asked := identified.Read();
      expect asked == count, asked;
    }
  }

  method {:test} Documentation() decreases * {
    var app := NewApp();
    var status, text := Ask(app, GET, "/openapi.json");
    expect status == 200;
    var parsed := Json.Parse(text);
    expect parsed.Success?;
    var parts := [
      "\"openapi\":\"3.1.0\"", "\"/notes\":{\"get\":{\"operationId\":\"get_notes\",\"summary\":\"All notes\"", "\"get_notes_id\"", "\"415\":{", "\"/notes/{id}\":{\"get\":", "\"delete\":{",
      "{\"name\":\"tag\",\"in\":\"query\",\"required\":false,\"schema\":{\"type\":\"array\"",
      "\"NewNote\":{\"type\":\"object\"", "\"security\":[{\"bearer\":[]}]"];
    for i := 0 to |parts| {
      expect HasPart(text, parts[i]), parts[i];
    }
    var pageStatus, page := Ask(app, GET, "/docs");
    expect pageStatus == 200 && HasPart(page, "Shown &lt;in&gt; lists") && HasPart(page, "Notes &amp; more");
  }
}
