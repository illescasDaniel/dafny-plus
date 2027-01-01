// Several inputs put together, all parameters of a query as one value, and answers with several constructors.
module InputTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Rest
  import Plus.Actions
  import Plus.Json
  import Plus.Mcp
  import Plus.OpenApi
  import Plus.Plain
  import Plus.Text
  import Plus.Url
  import S = Plus.Schema

  datatype Sorting = ByAge | ByTitle
  datatype Search = Search(word: Option<string>, tags: seq<string>, before: Option<int>, sort: Sorting, size: nat, done: Option<bool>)

  function Searches(): S.Schema<Search> {
    S.Object6("Search",
      S.Optional("word", S.StringsBetween(1, 10), from := (s: Search) => s.word, description := "In the title"),
      S.Default("tag", S.ListOf(S.StringsBetween(1, 5)), [], from := (s: Search) => s.tags),
      S.Optional("before", S.Times(), from := (s: Search) => s.before),
      S.Default("sort", S.Choice([("age", ByAge), ("title", ByTitle)]), ByAge, from := (s: Search) => s.sort),
      S.Required("size", S.NatsBetween(1, 100), from := (s: Search) => s.size),
      S.Optional("done", S.Bools(), from := (s: Search) => s.done),
      make := (word, tags, before, sort, size, done) => Search(word, tags, before, sort, size, done))
  }

  method Asked(query: string) returns (r: Result<Search, seq<Problem>>) {
    var request := Request(GET, "/", query, [], []);
    var parameters := request.Parameters();
    expect parameters.Success?;
    return QueryOf(Searches()).read(Call(request, map[], parameters.value));
  }

  method {:test} QueriesAsOneValue() {
    var least := Asked("size=3");
    expect least == Success(Search(None, [], None, ByAge, 3, None));
    var all := Search(Some("a&b=ñ"), ["x", "y"], Some(1769850300000), ByTitle, 20, Some(false));
    var query := Url.FormatQuery(Plain.Pairs(Searches(), all));
    expect query == "word=a%26b%3D%C3%B1&tag=x&tag=y&before=2026-01-31T09%3A05%3A00Z&sort=title&size=20&done=false", query;
    var again := Asked(query);
    expect again == Success(all);
    // Everything that is wrong, under the name of its parameter.
    var wrong := Asked("word=&tag=x&tag=toolong&before=soon&sort=size&done=yes");
    expect wrong == Failure([
      WrongParameter(InQuery, "word", S.TooShort(1)), WrongParameter(InQuery, "tag", S.TooLong(5)),
      WrongParameter(InQuery, "before", Plain.Read(S.Times(), "soon").error), WrongParameter(InQuery, "sort", S.NotOneOf(["age", "title"])),
      WrongParameter(InQuery, "size", S.Absent), WrongParameter(InQuery, "done", S.NotOfKind(Json.BoolKind))]), wrong;
  }

  // ---------------------------------------------------------------- several constructors as an answer

  datatype Event = Added(id: nat) | Many(count: nat, near: Option<Event2>)
  datatype Event2 = Event2(name: string)

  function Events(): S.Schema<Event> {
    S.Union("Event", "type", [
      S.CaseOf("added", S.One("id", S.Nats(), None, ""), (id: nat) => Added(id), (x: Event) => if x.Added? then Some(x.id) else None),
      S.CaseOf("many", S.Both(S.One("count", S.Nats(), None, ""), S.One("near", S.OptionOf(Inner()), Some(None), "")),
               (a: (nat, Option<Event2>)) => Many(a.0, a.1), (x: Event) => if x.Many? then Some((x.count, x.near)) else None)])
  }

  function Inner(): S.Schema<Event2> { S.Object1("Event2", S.Required("name", S.Strings(), from := (x: Event2) => x.name), make := name => Event2(name)) }

  function TheApi(): Api<string> {
    Api("Events", "1", [
      Actions.Get("/search", QueryOf(Searches()).And(Me(S.Nats())).To((s: Search, user: nat) => "search")).Answers(200, Events()).Tool("search"),
      Actions.Post("/events", Body(Events()).To((event: Event) => "event")).Answers(200, S.OptionOf(Inner())).Tool("add")])
  }

  method {:test} Documented() {
    expect Mistakes(TheApi()) == [], Mistakes(TheApi());
    var text := Json.Write(OpenApi.Document(TheApi()));
    var parts := [
      "{\"name\":\"word\",\"in\":\"query\",\"required\":false,\"schema\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":10},\"description\":\"In the title\"}",
      "\"enum\":[\"age\",\"title\"],\"default\":\"age\"}}",
      "{\"name\":\"tag\",\"in\":\"query\",\"required\":false,\"schema\":{\"type\":\"array\"",
      "{\"name\":\"size\",\"in\":\"query\",\"required\":true,\"schema\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":100}}",
      "\"schema\":{\"$ref\":\"#/components/schemas/Event\"}", "\"Event\":{\"oneOf\":[", "\"Event2\":{\"type\":\"object\""];
    for i := 0 to |parts| { expect Text.Contains(text, parts[i]), parts[i] + " is not in " + text; }
    // The words of a shape stand next to those of the program.
    var prices: Api<string> := Api("Prices", "1", [Actions.Get("/prices", Query("above", S.Decimals(2), "In euros").To((cents: int) => "prices")).Answers(200, S.Decimals(2))]);
    var costs := Json.Write(OpenApi.Document(prices));
    expect Text.Contains(costs, "\"schema\":{\"type\":\"number\",\"description\":\"at most 2 decimals\"},\"description\":\"In euros\"}"), costs;
    var page := OpenApi.Page(TheApi(), "/openapi.json");
    expect Text.Contains(page, "Event"), page;
    // Two different things with one name.
    var other := S.Object1("Event2", S.Required("id", S.Nats(), from := (n: nat) => n), make := n => n);
    var both := TheApi().(endpoints := TheApi().endpoints + [Actions.Get("/other", NoInput("other")).Answers(200, other)]);
    expect Mistakes(both) == [SameName("Event2")], Mistakes(both);
    // One parameter for two inputs.
    var twice := TheApi().(endpoints := [Actions.Get("/a", QueryOf(Searches()).And(Query("size", S.Nats())).To((s: Search, n: nat) => "a"))]);
    expect Mistakes(twice) == [ReadTwice("GET /a", "size")], Mistakes(twice);
  }

  // A rule about several parameters has no name of one.
  method {:test} RulesOfTheWholeQuery() {
    var fits := S.Where(Searches(), (s: Search) => s.size > 5 || s.word.Some?, "a short list needs a word");
    var read := QueryOf(fits).read(Call(Request(GET, "/", "", [], []), map[], [("size", "3")]));
    expect read.Failure? && |read.error| == 1;
    expect Json.Write(ProblemJson(read.error[0])) == "{\"in\":\"query\",\"message\":\"a short list needs a word\"}", read;
  }

  // Rules of the inputs are rules of what is made of them.
  function Few(): Input<(Option<string>, nat)> {
    OptionalQuery("search", S.StringsBetween(1, 100)).And(QueryOr("limit", S.NatsBetween(1, 100), 20)).To((search, limit) => (search, limit))
  }

  lemma FewAreFew(call: Call)
    ensures var r := Few().read(call); r.Success? ==> 1 <= r.value.1 <= 100
  {
    QueryOrHolds("limit", S.NatsBetween(1, 100), 20, "", call, (n: nat) => 1 <= n <= 100);
    TwoRead(OptionalQuery("search", S.StringsBetween(1, 100)), QueryOr("limit", S.NatsBetween(1, 100), 20), (search, limit) => (search, limit), call);
  }

  method {:test} ToolsWithUnions() {
    var tools := Mcp.ToolsOf(TheApi().endpoints);
    expect |tools| == 2;
    var schema := Mcp.OutputSchema(TheApi().endpoints[0].answers);
    expect schema.Some? && Text.StartsWith(Json.Write(schema.value),
      "{\"type\":\"object\",\"allOf\":[{\"$ref\":\"#/$defs/Event\"}],\"$defs\":{\"Event\":{\"oneOf\":["), schema;
    var event := JsonResponse(200, Events().write(Added(7)));
    var result := Json.Write(Json.Object(Mcp.ResultOf(event, "/search", Some(Events().shape))));
    expect Text.EndsWith(result, "\"structuredContent\":{\"type\":\"added\",\"id\":7}}"), result;
    // What can be null is in a "result", also when it is an object this time.
    var inner := JsonResponse(200, Inner().write(Event2("x")));
    result := Json.Write(Json.Object(Mcp.ResultOf(inner, "/events", Some(S.OptionOf(Inner()).shape))));
    expect Text.EndsWith(result, "\"structuredContent\":{\"result\":{\"name\":\"x\"}}}"), result;
  }

  // ---------------------------------------------------------------- eight inputs

  method {:test} EightInputs() {
    var q := (name: string) => Query(name, S.Nats());
    var all := q("a").And(q("b")).And(q("c")).And(q("d")).And(q("e")).And(q("f")).And(q("g")).And(q("h"))
      .To((a, b, c, d, e, f, g, h) => [a, b, c, d, e, f, g, h]);
    var request := Request(GET, "/", "", [], []);
    expect all.read(Call(request, map[], [("h", "8"), ("a", "1"), ("b", "2"), ("c", "3"), ("d", "4"), ("e", "5"), ("f", "6"), ("g", "7")]))
      == Success([1, 2, 3, 4, 5, 6, 7, 8]);
    var none := all.read(Call(request, map[], []));
    expect none.Failure? && |none.error| == 8;
    expect none.error[0] == WrongParameter(InQuery, "a", S.Absent) && none.error[7] == WrongParameter(InQuery, "h", S.Absent);
  }
}
