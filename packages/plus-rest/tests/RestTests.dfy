module RestTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened R = Plus.Rest
  import Plus.RestServer
  import Plus.OpenApi
  import Plus.Shared
  import Plus.Json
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
    S.Object2("Note", S.Required("id", S.Nats()), S.Required("title", S.Strings()),
              (id, title) => Note(id, title), (note: Note) => (note.id, note.title))
  }

  function NewNote(): S.Schema<string> {
    S.Object1("NewNote", S.Required("title", S.StringsBetween(1, 10), "Shown <in> lists"), title => title, (title: string) => title)
  }

  function ListInput(): Input<Action> {
    Input3(QueryOr("limit", IntsBetween(1, 100), 20), QueryOr("order", Choice([("id", ById), ("title", ByTitle)]), ById),
           QueryList("tag", StringsBetween(1, 5)), (limit, order, tags) => ListNotes(limit, order, tags))
  }

  function CreateInput(): Input<Action> { Input1(Body(NewNote()), title => CreateNote(title)) }
  function ReadInput(): Input<Action> { Input1(Path("id", Nats()), id => ReadNote(id)) }
  function DeleteInput(): Input<Action> {
    Input2(Path("id", Nats()), OptionalHeader("If-Match", Strings()), (id, version) => DeleteNote(id, version))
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
    S.Object1IsCorrect("NewNote", S.Required("title", S.StringsBetween(1, 10), "Shown <in> lists"),
                       title => title, (title: string) => title);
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

  method NewApp() returns (app: RestServer.App<Action>) {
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

  method Ask(app: RestServer.App<Action>, verb: Method, target: string, headers: Headers := [], body: string := "")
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
    exists i | 0 <= i <= |text| - |part| :: text[i..i + |part|] == part
  }

  method {:test} FindsMistakes() {
    var id := Input1(Path("id", Nats()), id => ReadNote(id));
    var api := Api("", "", [Get("/a/{id}", id), Get("/a/{name}", id), Get("/a/b", NoInput(ReadNote(0))),
                            Post("/a/b", NoInput(ReadNote(0))), Get("c", NoInput(ReadNote(0)))]);
    var mistakes := Mistakes(api);
    expect mistakes == [
      NotInPath("GET /a/{name}", "id"), NotRead("GET /a/{name}", "name"), Unreachable("GET /a/{name}", "GET /a/{id}"),
      Unreachable("GET /a/b", "GET /a/{id}"), NotAPath("GET c")], mistakes;
    expect Mistakes(Notes()) == [];
  }

  method {:test} Documentation() decreases * {
    var app := NewApp();
    var status, text := Ask(app, GET, "/openapi.json");
    expect status == 200;
    var parsed := Json.Parse(text);
    expect parsed.Success?;
    var parts := [
      "\"openapi\":\"3.1.0\"", "\"/notes\":{\"get\":{\"summary\":\"All notes\"", "\"/notes/{id}\":{\"get\":", "\"delete\":{",
      "{\"name\":\"tag\",\"in\":\"query\",\"required\":false,\"schema\":{\"type\":\"array\"",
      "\"NewNote\":{\"type\":\"object\"", "\"security\":[{\"bearer\":[]}]"];
    for i := 0 to |parts| {
      expect HasPart(text, parts[i]), parts[i];
    }
    var pageStatus, page := Ask(app, GET, "/docs");
    expect pageStatus == 200 && HasPart(page, "Shown &lt;in&gt; lists") && HasPart(page, "Notes &amp; more");
  }
}
