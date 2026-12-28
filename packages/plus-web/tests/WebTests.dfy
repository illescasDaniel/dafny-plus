// A site without a database, asked without a network. With a database, and with logins, it is tested by templates/service
// and examples/tasks-server.
module Plus.WebTests {
  import opened Std.Wrappers
  import opened Http.Message
  import opened Rest
  import opened Schema
  import opened Plans
  import opened W = Web
  import RateLimit = Http.RateLimit
  import Db
  import Format
  import Text

  datatype Item = Item(id: nat, name: string)

  function Items(): Schema<Item> {
    Object2("Item",
      Required("id", Ids(), from := (item: Item) => item.id),
      Required("name", StringsBetween(1, 5), from := (item: Item) => item.name),
      make := (id, name) => Item(id, name))
  }

  // Positive says that there is no division by zero, so nothing has to be checked or proved here.
  function Share(cents: nat, people: Positive): nat { cents / people }

  function Look_(id: nat): Plan<Item> {
    if id == 6 then Stop(Refused(410, "Gone for good."))
    else if id == 7 then Done(Item(7, "seven"))
    else if id == 8 then Stop(Taken("Taken."))
    else if id == 9 then Stop(Forbidden("Not yours."))
    else if id == 10 then Stop(NotValid("Not ten."))
    else if id == 11 then Stop(Broken(Db.Other("secret")))
    else if id == 12 then Stop(Broken(Db.Duplicate("secret")))
    else Stop(Missing("There is no such item."))
  }

  function Mine(user: nat, greeting: string): Plan<string> {
    Tell(Format.Nat(user), "asked").As(greeting + " " + Format.Nat(user))
  }

  function NeedsDatabase(): Plan<nat> { Run([]) }

  function Where(item: Item): string { "/items/" + Format.Nat(item.id) }

  function TagOf(item: Item): Headers { [("ETag", "\"" + Format.Nat(item.id) + "\"")] }

  function PageOf(name: string): Response { TextResponse(500, name).WithHeader("X-Name", name) }

  function Things(): Endpoints {
    [W.Get("/share", Pure(Input2(Query("cents", Nats()), Query("people", Positives(100)), Share))).Returns(Nats()).Tool("share"),
     W.Get("/items/{id}", Input1(Path("id", Ids()), Look_)).Returns(Items(), headers := TagOf).AnswersOnly(404),
     W.Post("/items", Pure(Body(Items()))).Creates(Items(), Where),
     W.Delete("/items/{id}", Input1(Path("id", Ids()), Look_)).ReturnsNothing(),
     W.Get("/me", Input2(Me(Nats()), QueryOr("greeting", Strings(), "Hello"), Mine)).Returns(Strings()).Tool("me"),
     W.Get("/page/{name}", Pure(Path("name", Strings()))).Responds(200, "text/html", PageOf),
     W.Post("/work", NoInput(NeedsDatabase())).Returns(Nats())]
  }

  function WhoIs(token: string): Plan<Option<string>> {
    if token == "broken" then Stop(Broken(Db.Closed)) else Done(if token == "seven" then Some("7") else if token == "x" then Some("x") else None)
  }

  const TheApp := App("Things", "1.0", Things(), login := Some(WhoIs), cookie := Some("who"))

  method {:test} Answers()
    decreases *
  {
    var made := NewSite(TheApp);
    expect made.Success?, made.error;
    var site := made.value;
    var cases := [
      (GET, "/share", "cents=1000&people=3", "", "", 200, "333\n"),
      (GET, "/share", "cents=1000&people=0", "", "", 422, "\"name\":\"people\",\"message\":\"must be at least 1\""),
      (GET, "/share", "cents=-1&people=101", "", "", 422, "\"name\":\"people\",\"message\":\"must be at most 100\""),
      (GET, "/items/7", "", "", "", 200, "{\"id\":7,\"name\":\"seven\"}\n"),
      (GET, "/items/1", "", "", "", 404, "There is no such item."),
      (GET, "/items/6", "", "", "", 410, "Gone for good."),
      (GET, "/items/8", "", "", "", 409, "Taken."),
      (GET, "/items/9", "", "", "", 403, "Not yours."),
      (GET, "/items/10", "", "", "", 422, "Not ten."),
      (GET, "/items/11", "", "", "", 500, "Something went wrong here."),
      (GET, "/items/12", "", "", "", 409, "This is there already."),
      (POST, "/items", "", "", "{\"id\":3,\"name\":\"three\"}", 201, "\"three\""),
      (POST, "/items", "", "", "{\"id\":3,\"name\":\"three!\"}", 422, "\"pointer\":\"/name\""),
      (DELETE, "/items/7", "", "", "", 204, ""),
      (DELETE, "/items/1", "", "", "", 404, ""),
      (GET, "/page/a%20b", "", "", "", 200, "a b"),
      (POST, "/work", "", "", "", 503, "Please try again later."),
      (GET, "/me", "", "", "", 401, "This needs a bearer token."),
      (GET, "/me", "", "stranger", "", 401, "This token is not known."),
      (GET, "/me", "", "broken", "", 503, ""),
      (GET, "/me", "", "x", "", 401, "must say who you are"),    // not a number, though somebody
      (GET, "/me", "greeting=Hi", "seven", "", 200, "\"Hi 7\"\n")];
    for i := 0 to |cases| {
      var (verb, path, query, token, body, status, part) := cases[i];
      var answer := site.Ask(verb, if query == "" then path else path + "?" + query, body, token);
      expect answer.status == status && Text.Contains(answer.text, part), (path, query, answer.status, answer.text);
      expect !Text.Contains(answer.text, "secret"), answer.text;
    }
    var created := site.Ask(POST, "/items", "{\"id\":3,\"name\":\"three\"}");
    expect created.Header("Location") == Some("/items/3"), created;
    var seven := site.Ask(GET, "/items/7");
    expect seven.Header("ETag") == Some("\"7\"") && seven.Header("Content-Type") == Some("application/json"), seven;
    var page := site.Ask(GET, "/page/x");
    expect page.Header("Content-Type") == Some("text/html") && page.Header("X-Name") == Some("x"), page;
  }

  // With the cookie, only pages of this site can change something; and what a GET wants to change is changed.
  method {:test} Cookies()
    decreases *
  {
    var asked := ["same-origin", "cross-site"];
    var site := NewSite(TheApp.(endpoints := [W.Get("/me", Input1(Me(Nats()), (user: nat) => Done(user))).Returns(Nats()),
                                              W.Post("/me", Input1(Me(Nats()), (user: nat) => Done(user))).Returns(Nats())]));
    expect site.Success?, site.error;
    for i := 0 to |asked| {
      var headers := [("Cookie", "who=seven"), ("Sec-Fetch-Site", asked[i])];
      var read := site.value.Ask(GET, "/me", headers := headers);
      expect read.status == 200, read;
      var written := site.value.Ask(POST, "/me", headers := headers);
      expect written.status == (if i == 0 then 200 else 403), written;
    }
  }

  // However the path is written, and also as a tool.
  method {:test} Limits()
    decreases *
  {
    var site := NewSite(App("x", "1", [
      W.Post("/a/b", NoInput(Done(1))).Returns(Nats()).Tool("ab").Limited(RateLimit.PerHour(3)),
      W.Get("/a/b", NoInput(Done(1))).Returns(Nats())]));
    expect site.Success?, site.error;
    var paths := ["/a/b", "/a/b/", "//a/%62", "/a/b"];
    for i := 0 to |paths| {
      var answer := site.value.Ask(POST, paths[i]);
      expect answer.status == (if i < 3 then 200 else 429), (paths[i], answer.text);
      if i == 3 { expect answer.Header("Retry-After") == Some("1200"), answer; }
    }
    var other := site.value.Ask(GET, "/a/b");
    expect other.status == 200, other;
    var tool := site.value.Ask(POST, "/mcp", ToolCall("ab", "{}"), headers := [("Accept", "application/json, text/event-stream")]);
    expect Text.Contains(tool.text, "Too many requests."), tool;
    var document := site.value.Ask(GET, "/openapi.json");
    expect Text.Contains(document.text, "\"429\""), document.text;
  }

  function ToolCall(name: string, arguments: string): string {
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"" + name + "\",\"arguments\":" + arguments + "}}"
  }

  method {:test} Helpers() {
    var made := Response(201, [("Location", "12"), ("Set-Cookie", "a=1; Path=/"), ("Set-Cookie", "ab=2=3")], []);
    expect Placed(made, "/x/7/files").Header("Location") == Some("/x/7/files/12");
    expect Placed(made, "/x/").Header("Location") == Some("/x/12");
    var whole := ["/12", "https://example.com/12", ""];
    for i := 0 to |whole| {
      var place := made.WithHeader("Location", whole[i]);
      expect Placed(place, "/x") == place;
    }
    var answer := W.Answer.Answer(201, "", made);
    expect answer.Cookie("a") == Some("1") && answer.Cookie("ab") == Some("2=3") && answer.Cookie("b") == None;
  }

  method {:test} DocumentsWhatItAnswers()
    decreases *
  {
    var site := NewSite(TheApp);
    expect site.Success?, site.error;
    var document := site.value.Ask(GET, "/openapi.json");
    var text := document.text;
    var parts := ["\"/share\":{\"get\"", "\"maximum\":100", "\"text/html\"", "\"201\"", "\"204\"", "\"security\""];
    for i := 0 to |parts| { expect Text.Contains(text, parts[i]), parts[i]; }
    // The same functions, for language models.
    var answer := site.value.Ask(POST, "/mcp", ToolCall("share", "{\"cents\":1000,\"people\":3}"),
                                 headers := [("Accept", "application/json, text/event-stream")]);
    expect answer.status == 200 && Text.Contains(answer.text, "333"), answer.text;
  }

  method {:test} RefusesMistakes()
    decreases *
  {
    var wrong := NewSite(App("x", "1", [W.Get("/items", Input1(Path("id", Ids()), Look_)).Returns(Items())]));
    expect wrong.Failure? && Text.Contains(wrong.error, "{id}"), "the path has no {id}";
    var alone := NewSite(App("x", "1", [], migrations := [Db.Migration("a", [])]));
    expect alone.Failure?;
    // Me needs somebody.
    var nobody := NewSite(App("x", "1", Things()));
    expect nobody.Failure? && Text.Contains(nobody.error, "no login"), "there is no login";
  }
}
