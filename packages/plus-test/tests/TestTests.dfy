// A small service without a database, and what plus-test says about it. Some of its endpoints are wrong on purpose. With a database, and for a service
// that runs somewhere, plus-test is tried by templates/service and examples/tasks-server.
module Plus.TestTests {
  import opened Std.Wrappers
  import opened Like
  import opened Test
  import opened Plans
  import Db
  import Json
  import Message = Http.Message
  import Rest
  import S = Schema
  import TestRun
  import Text
  import Web

  datatype Item = Item(id: nat, name: string, tags: seq<string>)

  function Items(): S.Schema<Item> {
    S.Object3("Item",
      S.Required("id", S.Ids(), from := (item: Item) => item.id),
      S.Required("name", S.StringsBetween(1, 5), from := (item: Item) => item.name),
      S.Required("tags", S.ListOf(S.Strings()), from := (item: Item) => item.tags),
      make := (id, name, tags) => Item(id, name, tags))
  }

  function Same(item: Item): Plan<Item> { Done(item) }
  function Look_(id: nat): Plan<Item> { if id == 404 then Stop(Missing("There is none.")) else Done(Item(id, "milk", ["cold", "white"])) }
  function Me(user: string, greeting: string): Plan<string> { Done(greeting + ", " + user) }
  function Token(name: string): Plan<string> { Done("token of " + name) }
  function UserOf(token: string): Plan<Option<string>> { Done(if Text.StartsWith(token, "token of ") then Some(token[9..]) else None) }

  const Keep := Web.Post("/items", Rest.Body(Items()).To(Same)).Creates(Items(), (item: Item) => "/items/1")
  const Look := Web.Get("/items/{id}", Rest.Path("id", S.Ids()).To(Look_)).Returns(Items()).AnswersOnly(404)
  const Greet := Web.Get("/hello", Rest.Me(S.Strings()).And(Rest.QueryOr("greeting", S.StringsBetween(1, 9), "Hello")).To(Me)).Returns(S.Strings())
  const LogsIn := Web.Post("/session", Rest.Query("name", S.StringsBetween(1, 20)).To(Token)).Returns(S.Strings())
  const Sound := Web.App("Items", "1", [Keep, Look, Greet, LogsIn], login := Some(UserOf))

  method {:site} Open() returns (site: Site)
    decreases *
  {
    site := WithoutDatabase(Sound);
  }

  // ---------------------------------------------------------------- steps of our own

  function LoggedIn(name: string): Step {
    Call(LogsIn).With("name", name).Then(S.Strings(), (token: string) => LogIn(name, token))
  }

  function KeepItem(name: string): Step { Call(Keep).Json(Items(), Item(1, name, [])) }

  // ---------------------------------------------------------------- scenarios

  function {:scenario} NamesTheEndpoint(): Scenario {
    Scenario("an endpoint of the API is called with its value")
      .When(KeepItem("tea"))
      .Then(Status(201))
      .Then(Header("location", "/items/1"))
      .Then(BodyIs(Items(), Item(1, "tea", [])))
      .Then(Body(Items(), (item: Item) => item.name == "tea"))
  }

  function {:scenario} LooksAtSomePlaces(): Scenario {
    Scenario("only what is named matters")
      .When(Call(Look).With("id", "7"))
      .Then(Has([("id", IsNumber(7)), ("name", AnyText), ("tags[1]", Is("white")), ("tags", Count(2)), ("price", NotThere),
                 ("tags", Each([("", AnyText)])), ("", AnyObject), ("name", So((json: Json.Json) => json != Json.Null, "something"))]))
  }

  function {:scenario} UsesTheLastAnswer(): Scenario {
    Scenario("a value of one answer is in the next request")
      .Given(KeepItem("tea"))
      .When(Answered(Items(), (item: Item) => Call(Look).With("id", Str(item.id))))
      .Then(Has([("id", IsNumber(1))]))
  }

  function {:scenario} KnowsWhoAsks(): Scenario {
    Scenario("each one with their own token")
      .Given(LoggedIn("ana"))
      .Given(LoggedIn("o'neil & co"))
      .When(Call(Greet))
      .Then(BodyIs(S.Strings(), "Hello, o'neil & co"))
      .When(By("ana", Call(Greet).With("greeting", "a b&c=d")))
      .Then(BodyIs(S.Strings(), "a b&c=d, ana"))
      .When(By("", Call(Greet)))
      .Then(Status(401))
  }

  // Texts of Dafny in the cases, also those with an @, and brackets and commas inside of them.
  function {:scenario} {:cases [("a", 201), (@"\""]", 201), ("a,(", 201), ("", 422), (@"{""a"":[", 422)]} TakesNames(name: string, status: nat): Scenario {
    Scenario("the name of an item").When(Post("/items", Names(), name)).Then(Status(status))
  }

  // An item with only its name in it.
  function Names(): S.Schema<string> {
    S.Object3("Named", S.Required("id", S.Ids(), from := (_: string) => 3), S.Required("name", S.Strings(), from := (name: string) => name),
      S.Required("tags", S.ListOf(S.Strings()), from := (_: string) => []), make := (_, name, _) => name)
  }

  const BrokenBodies := ["", "{", "[]", "null", "{\"id\":1}", "{\"id\":1,\"name\":\"a\",\"tags\":[],}"]

  function {:scenario} {:cases BrokenBodies} RefusesBrokenJson(body: string): Scenario {
    Scenario("what is no item").When(PostText("/items", body)).Then(Body(S.Anything(), (json: Json.Json) => true)).Then(Has([("status", AnyNumber)]))
  }

  function {:scenario} NothingBreaks(): Scenario {
    Scenario("whatever is asked").Given(LoggedIn("ana")).When(Explore(Sound))
  }

  // ---------------------------------------------------------------- when something is wrong

  // The first thing that is said to be wrong, or "" when nothing is.
  method Said(site: Site, scenario: Scenario) returns (words: string)
    decreases *
  {
    var done := TestRun.Try(site, scenario);
    return match done case Success(_) => "" case Failure(wrong) => (if wrong.problems == [] then "nothing" else wrong.problems[0]);
  }

  method {:test} SaysWhatIsWrong()
    decreases *
  {
    var site := Open();
    var start := Scenario("");
    var wrong: seq<(Scenario, string)> := [
      (start.When(Call(Look).With("id", "7")).Then(Status(201)), "the status is 200"),
      (start.When(Call(Look).With("id", "7")).Then(Has([("name", Is("tea"))])), "name should be \"tea\", and is \"milk\""),
      (start.When(Call(Look).With("id", "7")).Then(Has([("tags[2]", AnyText)])), "tags[2] should be a text, and is not there"),
      (start.When(KeepItem("tea")).Then(BodyIs(Items(), Item(1, "tea", ["a"]))), "tags should have 1 item, and has 0"),
      (start.When(Get("/nothing")).Then(Header("Location", "x")), "it is not there"),
      (start.When(Get("/nothing")).Then(Body(Items(), (item: Item) => true)), "the body does not follow its schema: id is missing; name is missing; tags is missing"),
      (start.Given(Get("/nothing")), "what is given has to go well"),
      (start.When(Call(Look)).Then(Status(200)), "there is no value for a {name} in the path: say With(name, value)"),
      (start.When(Call(Look).With("key", "7")).Then(Status(200)), "GET /items/{id} has no parameter \"key\", but id"),
      (start.When(Call(Look).Json(Items(), Item(1, "a", []))), "GET /items/{id} takes no JSON"),
      (start.When(Call(Keep).Json(S.Strings(), "a")), "POST /items takes JSON of another schema"),
      (start.When(By("ana", Get("/hello"))), "ana did not log in"),
      (start.When(LogIn("ana", "x")), "this When sends no request: use Given for it"),
      (start.Given(Answered(Items(), (item: Item) => Get("/"))), "there is no answer yet to go on from"),
      (start.Given(Stored(Done(1))), "the service has no database"),
      (start.When(LogIn("ana", "x").With("id", "1")), "With is for a request, right after it"),
      (start.When(Explore(Sound).Without("GET /nothing")), "there is no endpoint GET /nothing to leave out"),
      (start.When(Explore(Sound, requests := 2)), "there is nothing to explore, or fewer requests than endpoints")];
    for i := 0 to |wrong| {
      var said := Said(site, wrong[i].0);
      expect said == wrong[i].1, (i, said);
    }
    var said := Said(Site.Nowhere("it is closed"), start.When(Get("/")));
    expect said == "it is closed", said;
    said := Said(Remote("http://127.0.0.1:1/"), start.Given(Stored(Done(1))));
    expect Text.StartsWith(said, "http://127.0.0.1:1 is somewhere else"), said;
    said := Said(Remote("http://127.0.0.1:1/"), start.When(Get("/")));
    expect Text.StartsWith(said, "http://127.0.0.1:1 does not answer"), said;
  }

  // ---------------------------------------------------------------- what Explore finds

  function Breaks(id: nat): Plan<Item> { if id > 5 then Stop(Broken(Db.Other("secret"))) else Done(Item(id, "a", [])) }
  function Hides(id: nat): Plan<Item> { if id > 5 then Stop(Taken("Taken.")) else Done(Item(id, "a", [])) }
  function TooLong(id: nat): Plan<Item> { Done(Item(id, "much too long", [])) }
  // Its documentation says less than what it takes.
  function Loose(): S.Schema<nat> { S.Ids().(shape := S.IntShape(Some(1), Some(5)), scan := None) }

  method {:test} FindsWhatIsWrong()
    decreases *
  {
    var id := Rest.Path("id", S.Ids());
    var apps: seq<(Rest.Endpoint<Plan<Message.Response>>, string)> := [
      (Web.Get("/a/{id}", id.To(Breaks)).Returns(Items()), "GET /a/{id}: it answers 500"),
      (Web.Get("/a/{id}", id.To(Hides)).Returns(Items()), "GET /a/{id}: it answers 409, which it does not say: add .AnswersOnly(409)"),
      (Web.Get("/a/{id}", id.To(TooLong)).Returns(Items()), "GET /a/{id}: the answer does not follow its schema: name should have at most 5 characters"),
      (Web.Get("/a", Rest.Query("n", Loose()).To((n: nat) => Done(n))).Returns(S.Nats()), "GET /a: it accepts this, and its schema does not: n is \"6\"")];
    for i := 0 to |apps| {
      var site := WithoutDatabase(Web.App("Wrong", "1", [apps[i].0]));
      var said := Said(site, Scenario("").When(Explore(Web.App("Wrong", "1", [apps[i].0]))));
      expect said == apps[i].1, said;
    }
    // Without a login nothing is accepted.
    var closed := Web.App("Closed", "1", [Greet], login := Some(UserOf));
    var site := WithoutDatabase(closed);
    var said := Said(site, Scenario("").When(Explore(closed)));
    expect said == "every request was refused: does somebody have to log in first?", said;
  }
}
