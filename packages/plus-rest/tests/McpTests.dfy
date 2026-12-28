module PlusMcpTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import opened Plus.Json
  import A = Plus.Actions
  import R = Plus.Rest
  import S = Plus.Schema
  import Plus.Clock
  import Plus.Mcp
  import Plus.RestServer
  import Plus.Text
  import Plus.Utf8

  // ---------------------------------------------------------------- an API that says what it was asked

  datatype Item = Item(name: string, count: int)

  datatype Action =
    | FindItems(word: Option<string>, tags: seq<string>, limit: int)
    | ReadItem(name: string, agent: Option<string>)
    | AddItem(shelf: string, item: Item)
    | Total(numbers: seq<int>)
    | RemoveItem(name: string)
    | Picture
    | Page
    | Broken(what: string)
    | Hidden

  function Items(): S.Schema<Item> {
    S.Object2("Item",
      S.Required("name", S.StringsBetween(1, 20), from := (item: Item) => item.name),
      S.Default("count", S.Ints(), 1, from := (item: Item) => item.count),
      make := (name, count) => Item(name, count))
  }

  function Things(): R.Api<Action> {
    R.Api("Things", "2.0", [
      A.Get("/items", R.Input3(R.OptionalQuery("word", S.Strings()), R.QueryList("tag", S.Strings()), R.QueryOr("limit", S.IntsBetween(1, 9), 5),
                               (word: Option<string>, tags: seq<string>, limit: int) => FindItems(word, tags, limit)))
        .Summary("Find items").Answers(200, S.ListOf(Items())).Tool("find_items", "Looks for items by a word in their name."),
      A.Get("/items/{name}", R.Input2(R.Path("name", S.Strings()), R.OptionalHeader("X-Agent", S.Strings()),
                                      (name: string, agent: Option<string>) => ReadItem(name, agent)))
        .Answers(200, Items()).AnswersOnly(404).Tool("read_item"),
      A.Post("/shelves/{shelf}", R.Input2(R.Path("shelf", S.Strings()), R.Body(Items()), (shelf: string, item: Item) => AddItem(shelf, item)))
        .Answers(201, Items()).NeedsToken().Tool("add_item"),
      A.Post("/total", R.Input1(R.Body(S.ListOf(S.Ints())), (numbers: seq<int>) => Total(numbers))).Answers(200, S.Ints()).Tool("total"),
      A.Delete("/items/{name}", R.Input1(R.Path("name", S.Strings()), (name: string) => RemoveItem(name))).AnswersOnly(204).NeedsToken()
        .Tool("remove_item"),
      A.Get("/picture", R.NoInput(Picture)).AnswersWith(200, "image/png").Tool("picture"),
      A.Get("/page", R.NoInput(Page)).AnswersWith(200, "text/plain").Tool("page"),
      A.Post("/broken", R.Input1(R.Query("what", S.Strings()), (what: string) => Broken(what))).Answers(200, Items()).Tool("broken"),
      A.Get("/hidden", R.NoInput(Hidden))])
  }

  class Service extends RestServer.UserService<Action, string> {
    constructor () {}
    ghost predicate Accepts(action: Action, user: Option<string>) { true }

    method Identify(token: string) returns (r: Result<string, Response>)
      decreases *
    {
      return if token == "good" then Success("Ana") else Failure(R.UnauthorizedResponse("Who?"));
    }

    method Handle(action: Action, user: Option<string>, request: Request) returns (response: Response)
      requires Accepts(action, user)
      decreases *
    {
      match action
      case FindItems(word, tags, limit) => return R.Reply(200, S.ListOf(Items()), [Item(word.GetOr("-"), |tags|), Item(request.query, limit)]);
      case ReadItem(name, agent) =>
        return if name == "none" then R.ProblemResponse(404, "There is no such item.") else R.Reply(200, Items(), Item(name + "/" + agent.GetOr("?"), 1));
      case AddItem(shelf, item) => return R.Reply(201, Items(), Item(shelf + "/" + item.name + "/" + user.GetOr("?"), item.count));
      case Total(numbers) => return R.Reply(200, S.Ints(), Sum(numbers));
      case RemoveItem(_) => return R.NoContent();
      case Picture => return BytesResponse(200, "image/png", [1, 2, 3, 4]);
      case Page => return TextResponse(200, "a page");
      case Broken(what) => return if what == "nothing" then R.NoContent() else TextResponse(200, what);
      case Hidden => return TextResponse(200, "hidden");
    }
  }

  function Sum(numbers: seq<int>): int { if |numbers| == 0 then 0 else numbers[0] + Sum(numbers[1..]) }

  type Things_ = Mcp.Server_<Action, string>

  method NewServer() returns (server: Things_)
    decreases *
  {
    var service := new Service();
    var app := RestServer.NewWithUsers(Things(), service);
    expect app.Success?;
    var made := Mcp.New(app.value, "Things in a house.");
    expect made.Success?;
    return made.value;
  }

  // ---------------------------------------------------------------- asking

  const Sent := [("Content-Type", "application/json"), ("Accept", "application/json, text/event-stream")]

  method Ask(server: Things_, headers: Headers, body: string, verb: Method := POST) returns (status: nat, text: string)
    decreases *
  {
    var response := server.Handle(Request(verb, "/mcp", "", Sent + headers, Utf8.Encode(body)));
    var text_ := response.BodyText();
    expect text_.Success?;
    return response.status, Mcp.WithoutLastLineEnd(text_.value);
  }

  // As a client of an older version does it.
  method Use(server: Things_, tool: string, arguments: string, headers: Headers := []) returns (text: string)
    decreases *
  {
    var status;
    status, text := Ask(server, [("MCP-Protocol-Version", "2025-06-18")] + headers,
                        "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"" + tool + "\",\"arguments\":" + arguments + "}}");
    expect status == 200, text;
    var start := "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":";
    expect start <= text && |start| < |text|, text;
    text := text[|start|..|text| - 1];
  }

  const Meta := "\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}"

  // As the version 2026-07-28 wants it.
  method UseModern(server: Things_, name: string, params: string, headers: Headers) returns (status: nat, text: string)
    decreases *
  {
    status, text := Ask(server, [("MCP-Protocol-Version", "2026-07-28"), ("Mcp-Method", name)] + headers,
                        "{\"jsonrpc\":\"2.0\",\"id\":\"x\",\"method\":\"" + name + "\",\"params\":{" + params + Meta + "}}");
  }

  method {:test} McpTools()
    decreases *
  {
    var server := NewServer();
    var status, list := Ask(server, [], "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}");
    expect status == 200;
    var json := Parse(list);
    expect json.Success?;
    var tools := Field(json.value, "result", (result: Json) => Field(result, "tools", (tools: Json) => AsList(tools, (tool: Json) => Success(Write(tool)))));
    expect tools.Success? && |tools.value| == 8, list;
    expect tools.value[0] == "{\"name\":\"find_items\",\"title\":\"Find items\",\"description\":\"Looks for items by a word in their name.\","
      + "\"inputSchema\":{\"type\":\"object\",\"properties\":{\"word\":{\"type\":\"string\"},\"tag\":{\"type\":\"array\",\"items\":{\"type\":\"string\"}},"
      + "\"limit\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":9}},\"additionalProperties\":false},"
      + "\"outputSchema\":{\"type\":\"object\",\"properties\":{\"result\":{\"type\":\"array\",\"items\":{\"$ref\":\"#/$defs/Item\"}}},\"required\":[\"result\"],"
      + "\"$defs\":{\"Item\":{\"type\":\"object\",\"properties\":{\"name\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":20},"
      + "\"count\":{\"type\":\"integer\",\"default\":1}},\"required\":[\"name\"]}}},\"annotations\":{\"readOnlyHint\":true}}", tools.value[0];
    // The properties of a body that is an object stand next to the parameters.
    expect tools.value[2] == "{\"name\":\"add_item\",\"inputSchema\":{\"type\":\"object\",\"properties\":{\"shelf\":{\"type\":\"string\"},"
      + "\"name\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":20},\"count\":{\"type\":\"integer\",\"default\":1}},\"required\":[\"shelf\",\"name\"],"
      + "\"additionalProperties\":false},"
      + "\"outputSchema\":" + "{\"type\":\"object\",\"properties\":{\"name\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":20},\"count\":{\"type\":\"integer\",\"default\":1}},"
      + "\"required\":[\"name\"],\"$defs\":{\"Item\":{\"type\":\"object\",\"properties\":{\"name\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":20},"
      + "\"count\":{\"type\":\"integer\",\"default\":1}},\"required\":[\"name\"]}}},\"annotations\":{\"readOnlyHint\":false}}", tools.value[2];
  }

  method {:test} McpCalls()
    decreases *
  {
    var server := NewServer();
    var found := Use(server, "find_items", "{\"word\":\"a&b=ñ\",\"tag\":[\"x\",null,3,true],\"limit\":7e0}");
    expect found == "{\"content\":[{\"type\":\"text\",\"text\":\"[{\\\"name\\\":\\\"a&b=ñ\\\",\\\"count\\\":3},{\\\"name\\\":\\\"word=a%26b%3D%C3%B1&tag=x&tag=3&tag=true&limit=7\\\",\\\"count\\\":7}]\"}],"
      + "\"structuredContent\":{\"result\":[{\"name\":\"a&b=ñ\",\"count\":3},{\"name\":\"word=a%26b%3D%C3%B1&tag=x&tag=3&tag=true&limit=7\",\"count\":7}]}}", found;
    var nothing := Use(server, "find_items", "{\"word\":null}");
    expect HasText(nothing, "\\\"name\\\":\\\"-\\\",\\\"count\\\":0"), nothing;
    var read := Use(server, "read_item", "{\"name\":\"a/b ?\"}", [("x-agent", "bot")]);   // the header is not for the model
    expect HasText(read, "\"structuredContent\":{\"name\":\"a/b ?/bot\",\"count\":1}"), read;
    var total := Use(server, "total", "{\"body\":[1,2,3]}");
    expect total == "{\"content\":[{\"type\":\"text\",\"text\":\"6\"}],\"structuredContent\":{\"result\":6}}", total;
    var picture := Use(server, "picture", "{}");
    expect picture == "{\"content\":[{\"type\":\"image\",\"data\":\"AQIDBA==\",\"mimeType\":\"image/png\"}]}", picture;
    var page := Use(server, "page", "{}");
    expect page == "{\"content\":[{\"type\":\"text\",\"text\":\"a page\"}]}", page;

    // What a model can put right.
    var wrong := [
      ("read_item", "{\"name\":\"none\"}", "There is no such item."),
      ("find_items", "{\"limit\":10}", "\\\"name\\\":\\\"limit\\\""),
      ("find_items", "{\"wrod\":\"x\"}", "There is no argument \\\"wrod\\\". It takes: word, tag, limit."),
      ("find_items", "{\"word\":{}}", "The argument \\\"word\\\" must be a text"),
      ("find_items", "{\"word\":[\"x\"]}", "The argument \\\"word\\\" must not be a list."),
      ("read_item", "{}", "\\\"name\\\":\\\"name\\\""),
      ("read_item", "{\"X-Agent\":\"me\"}", "There is no argument \\\"X-Agent\\\""),
      ("read_item", "{\"name\":\"\"}", "The argument \\\"name\\\" must not be empty"),
      ("read_item", "{\"name\":\"a\",\"name\":\"b\"}", "An argument is there twice."),
      ("broken", "{\"what\":\"nothing\"}", "with status 204"),
      ("broken", "{\"what\":\"{\"}", "with status 200"),
      ("total", "{}", "422"),
      ("total", "{\"body\":[1,\"x\"]}", "/1")];
    for i := 0 to |wrong| {
      var text := Use(server, wrong[i].0, wrong[i].1);
      expect HasText(text, "\"isError\":true") && HasText(text, wrong[i].2), text;
    }
  }

  method {:test} McpUsers()
    decreases *
  {
    var server := NewServer();
    var call := "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"add_item\",\"arguments\":{\"shelf\":\"top\",\"name\":\"cup\"}}}";
    var response := server.Handle(Request(POST, "/mcp", "", Sent, Utf8.Encode(call)));
    expect response.status == 401 && response.Header("WWW-Authenticate") == Some("Bearer");
    var status, text := Ask(server, [("Authorization", "Bearer bad")], call);
    expect status == 401;
    status, text := Ask(server, [("Authorization", "Bearer good")], call);
    expect status == 200 && HasText(text, "{\"name\":\"top/cup/Ana\",\"count\":1}"), text;
    var removed := Use(server, "remove_item", "{\"name\":\"x\"}", [("Authorization", "Bearer good")]);
    expect removed == "{\"content\":[{\"type\":\"text\",\"text\":\"Done.\"}]}", removed;
    status, text := Ask(server, [("Origin", "http://localhost:8080"), ("Host", "localhost:8080"), ("Authorization", "Bearer good")], call);
    expect status == 403;                                  // even with its own name: see IsAllowed
    var other := server.Handle(Request(GET, "/hidden", "", [], []));
    expect other.status == 200;                            // the app is still there
  }

  method Many(part: string, count: nat) returns (r: string) {
    r := Text.Join(seq(count, i => part), ",");
  }

  // Strangers cannot keep the server busy: who it is comes before the arguments. And long lists are read in a loop.
  method {:test} McpLargeInput()
    decreases *
  {
    var server := NewServer();
    var texts := Many("\"x\"", 200_000);
    var members := Many("\"a\":1", 200_000);
    var before := Clock.Monotonic();
    var found := Use(server, "find_items", "{\"tag\":[" + texts + "]}");
    expect |found| > 0;
    var many := Use(server, "find_items", "{" + members + "}");
    expect HasText(many, "\"isError\":true"), many;
    var status, text := Ask(server, [], "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"add_item\",\"arguments\":{" + members + "}}}");
    expect status == 401;
    var after := Clock.Monotonic();
    expect Clock.MillisecondsBetween(before, after) < 30_000, Clock.MillisecondsBetween(before, after);
  }

  method {:test} McpMessages()
    decreases *
  {
    var server := NewServer();
    var status, text := Ask(server, [], "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\",\"capabilities\":{}}}");
    expect status == 200 && text == "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":\"2025-06-18\",\"serverInfo\":{\"name\":\"Things\",\"version\":\"2.0\"},"
      + "\"capabilities\":{\"tools\":{}},\"instructions\":\"Things in a house.\"}}", text;
    status, text := Ask(server, [], "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}");
    expect status == 202 && text == "";
    var cases := [
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"1.0\"}}", 200, "\"protocolVersion\":\"2025-11-25\""),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"ping\"}", 200, "\"result\":{}"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"prompts/list\"}", 200, "-32601"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{\"cursor\":\"x\"}}", 200, "-32602"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":[]}", 400, "-32602"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"nothing\"}}", 200, "Unknown tool: nothing"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"page\",\"arguments\":3}}", 200, "-32602"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"page\"}}", 200, "a page"),
      ("{\"jsonrpc\":\"2.0\",\"id\":null,\"method\":\"ping\"}", 400, "-32600"),
      ("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{}}", 400, "-32600"),
      ("{\"id\":1,\"method\":\"ping\"}", 400, "-32600"),
      ("[{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"ping\"}]", 400, "-32600"),
      ("{", 400, "-32700")];
    for i := 0 to |cases| {
      status, text := Ask(server, [], cases[i].0);
      expect status == cases[i].1 && HasText(text, cases[i].2), text;
    }
    status, text := Ask(server, [], "", GET);
    expect status == 405;
    var plain := server.Handle(Request(POST, "/mcp", "", [("Content-Type", "text/plain")], Utf8.Encode(cases[1].0)));
    expect plain.status == 415;
  }

  method {:test} McpModern()
    decreases *
  {
    var server := NewServer();
    var status, text := UseModern(server, "server/discover", "", []);
    expect status == 200 && text == "{\"jsonrpc\":\"2.0\",\"id\":\"x\",\"result\":{\"resultType\":\"complete\","
      + "\"supportedVersions\":[\"2026-07-28\",\"2025-11-25\",\"2025-06-18\",\"2025-03-26\"],\"capabilities\":{\"tools\":{}},\"instructions\":\"Things in a house.\","
      + "\"ttlMs\":300000,\"cacheScope\":\"public\",\"_meta\":{\"io.modelcontextprotocol/serverInfo\":{\"name\":\"Things\",\"version\":\"2.0\"}}}}", text;
    status, text := UseModern(server, "tools/list", "", []);
    expect status == 200 && HasText(text, "\"ttlMs\":300000") && HasText(text, "\"resultType\":\"complete\""), text;
    status, text := UseModern(server, "tools/call", "\"name\":\"page\",", [("Mcp-Name", "page")]);
    expect status == 200 && HasText(text, "a page") && HasText(text, "\"resultType\":\"complete\""), text;
    status, text := UseModern(server, "tools/call", "\"name\":\"page\",", [("Mcp-Name", "=?base64?cGFnZQ==?=")]);
    expect status == 200 && HasText(text, "a page"), text;
    status, text := UseModern(server, "tools/call", "\"name\":\"page\",", [("Mcp-Name", "picture")]);
    expect status == 400 && HasText(text, "-32020"), text;
    status, text := UseModern(server, "tools/call", "\"name\":\"page\",", []);
    expect status == 400 && HasText(text, "-32020"), text;
    status, text := UseModern(server, "ping", "", []);
    expect status == 404 && HasText(text, "-32601"), text;

    var list := "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{" + Meta + "}}";
    var unnamed := "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{}}";
    var outdated := "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"1900-01-01\"}}}";
    status, text := Ask(server, [("Mcp-Method", "tools/list")], list);                                           // no version in the header
    expect status == 400 && HasText(text, "-32020"), text;
    status, text := Ask(server, [("MCP-Protocol-Version", "2026-07-28")], list);                                 // no Mcp-Method
    expect status == 400 && HasText(text, "-32020"), text;
    status, text := Ask(server, [("MCP-Protocol-Version", "2026-07-28"), ("Mcp-Method", "tools/list")], unnamed);
    expect status == 400 && HasText(text, "-32602"), text;
    status, text := Ask(server, [("MCP-Protocol-Version", "1900-01-01"), ("Mcp-Method", "tools/list")], outdated);
    expect status == 400 && HasText(text, "-32022") && HasText(text, "\"requested\":\"1900-01-01\""), text;
    status, text := Ask(server, [("MCP-Protocol-Version", "1900-01-01")], unnamed);
    expect status == 400 && HasText(text, "-32022"), text;
  }

  method {:test} McpMistakes()
    decreases *
  {
    var a := A.Get("/a/{x}", R.Input2(R.Path("x", S.Strings()), R.Query("x", S.Strings()), (x: string, y: string) => Hidden)).Tool("a b");
    var b := A.Post("/b", R.Input1(R.FormField("x", S.Strings()), (x: string) => Hidden)).Tool("b");
    var c := A.Post("/c", R.Input2(R.Query("body", S.Strings()), R.Body(S.ListOf(S.Ints())), (x: string, y: seq<int>) => Hidden)).Tool("b");
    var endpoints := [a, b, c];
    var mistakes := Mcp.Mistakes(endpoints, Mcp.ToolsOf(endpoints));
    expect mistakes == [Mcp.BadName("a b"), Mcp.SameArgument("a b", "x"), Mcp.SameName("b"), Mcp.NoJson("b"), Mcp.SameArgument("b", "body")], mistakes;
    expect Mcp.DescribeMistake(mistakes[0]) == "not a name for a tool: a b";
  }

  predicate HasText(text: string, part: string) { exists i | 0 <= i <= |text| :: part <= text[i..] }
}
