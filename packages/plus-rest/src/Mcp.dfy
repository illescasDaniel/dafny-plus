// Plus.Mcp: endpoints of Plus.Rest as tools for language models (Model Context Protocol, over Streamable HTTP):
//
//   Get("/notes", ListInput()).Summary("Your notes").Tool("list_notes")
//
//   var app := RestServer.New(api, service);
//   var mcp := Mcp.New(app.value);            // answers POST /mcp, and gives everything else to the app
//   var failure := Server.ServeHandler(config, mcp.value);
//
// A tool is no second way in: a call enters the app where a request does, so the token, the rules of the inputs and
// what the service takes for granted are checked by the same code. Everything but that call is pure.
//
// Speaks the versions 2026-07-28 (every request stands alone), 2025-11-25, 2025-06-18 and 2025-03-26 (`initialize`).
module Plus.Mcp {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Http.Message
  import opened Json
  import Std.Base64
  import Forms = Http.Forms
  import Router = Http.Router
  import Server = Http.Server
  import S = Schema
  import Format
  import Rest
  import RestServer
  import Text
  import Url
  import Utf8

  const Modern := "2026-07-28"
  const Legacy := ["2025-11-25", "2025-06-18", "2025-03-26"]

  // ---------------------------------------------------------------- tools

  // Where the JSON of a body comes from.
  datatype BodySource =
    | Nowhere
    // The arguments that are no parameters are the properties of the body. Models do better without one more level.
    | FromRest
    // The argument "body": the body is no object, or has a property with the name of a parameter.
    | FromBody

  // An endpoint with a name for models. `arguments` are its parameters in the path and the query. Those in headers and
  // cookies are read from the request that brought the call: they are for the program of the user, not for the model.
  datatype Tool = Tool(
    name: string, index: nat, verb: Method, pattern: Router.Pattern, arguments: seq<Rest.Parameter>, body: BodySource,
    properties: seq<string>)   // names that an argument can have

  function BodyArgument(): string { "body" }

  function FromPathOrQuery(parameters: seq<Rest.Parameter>): seq<Rest.Parameter> {
    if |parameters| == 0 then []
    else (if parameters[0].place in [Rest.InPath, Rest.InQuery] then [parameters[0]] else []) + FromPathOrQuery(parameters[1..])
  }

  function NamesOf(parameters: seq<Rest.Parameter>): seq<string> {
    seq(|parameters|, i requires 0 <= i < |parameters| => parameters[i].name)
  }

  function PropertyNames(properties: seq<S.Property>): seq<string> {
    seq(|properties|, i requires 0 <= i < |properties| => properties[i].name)
  }

  function SourceOf(body: Rest.BodyShape, names: seq<string>): BodySource {
    match body
    case JsonBody(ObjectShape(_, properties)) =>
      if exists i | 0 <= i < |properties| :: properties[i].name in names then FromBody else FromRest
    case JsonBody(_) => FromBody
    case _ => Nowhere
  }

  function ToolOf<Action>(endpoint: Rest.Endpoint<Action>, index: nat): Tool {
    var arguments := FromPathOrQuery(endpoint.input.parameters);
    var names := NamesOf(arguments);
    var source := SourceOf(endpoint.input.body, names);
    Tool(endpoint.tool, index, endpoint.verb, Router.P(endpoint.path), arguments, source,
         names + (match source
                  case Nowhere => []
                  case FromBody => [BodyArgument()]
                  case FromRest => PropertyNames(endpoint.input.body.shape.properties)))
  }

  // The endpoints with a name, from number `i` on.
  function ToolsOf<Action>(endpoints: seq<Rest.Endpoint<Action>>, i: nat := 0): (tools: seq<Tool>)
    requires i <= |endpoints|
    ensures forall tool <- tools :: tool.index < |endpoints| && tool == ToolOf(endpoints[tool.index], tool.index)
    decreases |endpoints| - i
  {
    if i == |endpoints| then []
    else (if endpoints[i].tool == "" then [] else [ToolOf(endpoints[i], i)]) + ToolsOf(endpoints, i + 1)
  }

  function Find(tools: seq<Tool>, name: string): (r: Option<Tool>)
    ensures r.Some? ==> r.value in tools && r.value.name == name
    ensures r.None? ==> forall tool <- tools :: tool.name != name
  {
    if |tools| == 0 then None else if tools[0].name == name then Some(tools[0]) else Find(tools[1..], name)
  }

  // ---------------------------------------------------------------- mistakes

  datatype Mistake =
    // Letters, digits, '_', '-' and '.', 1 to 128 of them.
    | BadName(tool: string)
    | SameName(tool: string)
    // Two arguments with this name: in the path and the query, or a parameter "body" next to a body.
    | SameArgument(tool: string, name: string)
    // It takes a form or a file, which a model cannot send.
    | NoJson(tool: string)

  predicate IsNameCharacter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "_-." }

  predicate IsName(name: string) { 1 <= |name| <= 128 && forall c <- name :: IsNameCharacter(c) }

  function Repeated(names: seq<string>): seq<string> {
    if |names| == 0 then [] else (if names[0] in names[1..] then [names[0]] else []) + Repeated(names[1..])
  }

  function MistakesOf<Action>(endpoint: Rest.Endpoint<Action>, tool: Tool, others: seq<Tool>): seq<Mistake> {
    var body := endpoint.input.body;
    var twice := Repeated(tool.properties);
    (if IsName(tool.name) then [] else [BadName(tool.name)])
    + (if Find(others, tool.name).Some? then [SameName(tool.name)] else [])
    + (if body.NoBody? || body.JsonBody? then [] else [NoJson(tool.name)])
    + seq(|twice|, i requires 0 <= i < |twice| => SameArgument(tool.name, twice[i]))
  }

  function Mistakes<Action>(endpoints: seq<Rest.Endpoint<Action>>, tools: seq<Tool>): seq<Mistake>
    requires forall tool <- tools :: tool.index < |endpoints|
  {
    if |tools| == 0 then []
    else MistakesOf(endpoints[tools[0].index], tools[0], tools[1..]) + Mistakes(endpoints, tools[1..])
  }

  function DescribeMistake(mistake: Mistake): string {
    match mistake
    case BadName(tool) => "not a name for a tool: " + tool
    case SameName(tool) => "two tools are called " + tool
    case SameArgument(tool, name) => "the tool " + tool + " has two arguments called " + name
    case NoJson(tool) => "the tool " + tool + " takes a form or a file"
  }

  // ---------------------------------------------------------------- what models get to know

  const Prefix := "#/$defs/"

  function PropertiesJson(parameters: seq<Rest.Parameter>): seq<(string, Json)> {
    seq(|parameters|, i requires 0 <= i < |parameters| =>
      S.DocumentProperty(S.Property(parameters[i].name, parameters[i].shape, parameters[i].required, parameters[i].description), Prefix))
  }

  function Required(parameters: seq<Rest.Parameter>): seq<string> {
    if |parameters| == 0 then []
    else (if parameters[0].required then [parameters[0].name] else []) + Required(parameters[1..])
  }

  function ShapeDefinitions(shapes: seq<S.Shape>, done: seq<(string, Json)>): seq<(string, Json)> {
    if |shapes| == 0 then done else ShapeDefinitions(shapes[1..], S.Definitions(shapes[0], Prefix, done))
  }

  function Shapes(properties: seq<S.Property>): seq<S.Shape> {
    seq(|properties|, i requires 0 <= i < |properties| => properties[i].shape)
  }

  function ObjectJson(properties: seq<(string, Json)>, required: seq<string>, definitions: seq<(string, Json)>): Json {
    S.OfType("object",
      (if properties == [] then [] else [("properties", Json.Object(properties))])
      + (if required == [] then [] else [("required", S.StringArray(required))])
      + [("additionalProperties", Bool(false))]
      + (if definitions == [] then [] else [("$defs", Json.Object(definitions))]))
  }

  function InputSchema(tool: Tool, body: Rest.BodyShape): Json {
    var properties, required := PropertiesJson(tool.arguments), Required(tool.arguments);
    match (tool.body, body)
    case (FromRest, JsonBody(ObjectShape(_, more))) =>
      ObjectJson(properties + seq(|more|, i requires 0 <= i < |more| => S.DocumentProperty(more[i], Prefix)),
                 required + S.RequiredNames(more), ShapeDefinitions(Shapes(more), []))
    case (FromBody, JsonBody(shape)) =>
      ObjectJson(properties + [(BodyArgument(), S.Document(shape, Prefix))], required + [BodyArgument()],
                 S.Definitions(shape, Prefix))
    case _ => ObjectJson(properties, required, [])
  }

  function Good(answers: seq<Rest.Answer>): seq<Rest.Answer> {
    if |answers| == 0 then []
    else (if 200 <= answers[0].status < 300 then [answers[0]] else []) + Good(answers[1..])
  }

  // Older versions want an object as the result of a tool, so anything else is put in one.
  const ResultName := "result"

  // What a tool returns, when the endpoint documents one good answer and that is JSON. The result has to be like it, and
  // that is as true as the documentation of the endpoint.
  function OutputShape(answers: seq<Rest.Answer>): Option<S.Shape> {
    var good := Good(answers);
    if |good| != 1 then None else good[0].body
  }

  // The result of a tool has to be an object. What always is one is the result itself, anything else is in one, as "result".
  predicate IsResult(shape: S.Shape) { shape.ObjectShape? || shape.UnionShape? }

  function OutputSchema(answers: seq<Rest.Answer>): Option<Json> {
    match OutputShape(answers)
    case None => None
    case Some(shape) =>
      var definitions := S.Definitions(shape, Prefix);
      Some(match shape
           case ObjectShape(_, properties) =>
             S.OfType("object",
               [("properties", Json.Object(seq(|properties|, i requires 0 <= i < |properties| => S.DocumentProperty(properties[i], Prefix)))),
                ("required", S.StringArray(S.RequiredNames(properties))), ("$defs", Json.Object(definitions))])
           case UnionShape(_, _, _) => S.OfType("object", [("allOf", Array([S.Document(shape, Prefix)])), ("$defs", Json.Object(definitions))])
           case _ =>
             S.OfType("object",
               [("properties", Json.Object([(ResultName, S.Document(shape, Prefix))])), ("required", S.StringArray([ResultName]))]
               + (if definitions == [] then [] else [("$defs", Json.Object(definitions))])))
  }

  // What a method of HTTP says about its effects. Nothing for POST and PATCH: those can do anything.
  function Hints(verb: Method): seq<(string, Json)> {
    match verb
    case GET => [("readOnlyHint", Bool(true))]
    case PUT => [("readOnlyHint", Bool(false)), ("idempotentHint", Bool(true))]
    case DELETE => [("readOnlyHint", Bool(false)), ("destructiveHint", Bool(true)), ("idempotentHint", Bool(true))]
    case _ => [("readOnlyHint", Bool(false))]
  }

  function ToolJson<Action>(endpoint: Rest.Endpoint<Action>, tool: Tool): Json {
    var description := if endpoint.toolDescription == "" then endpoint.summary else endpoint.toolDescription;
    var output := OutputSchema(endpoint.answers);
    Json.Object([("name", String(tool.name))]
      + (if endpoint.summary == "" then [] else [("title", String(endpoint.summary))])
      + (if description == "" then [] else [("description", String(description))])
      + [("inputSchema", InputSchema(tool, endpoint.input.body))]
      + (if output.None? then [] else [("outputSchema", output.value)])
      + [("annotations", Json.Object(Hints(endpoint.verb)))])
  }

  function ToolList<Action>(endpoints: seq<Rest.Endpoint<Action>>, tools: seq<Tool>): seq<Json>
    requires forall tool <- tools :: tool.index < |endpoints|
  {
    seq(|tools|, i requires 0 <= i < |tools| => assert tools[i] in tools; ToolJson(endpoints[tools[i].index], tools[i]))
  }

  // ---------------------------------------------------------------- from arguments to a request

  // An argument as the text that it would be in a URL. None: it is not there. Models often write null for that.
  function TextOf(json: Json): Result<Option<string>, string> {
    match json
    case Null => Success(None)
    case String(text) => Success(Some(text))
    case Bool(b) => Success(Some(if b then "true" else "false"))
    case Number(_, _) =>
      (match AsInt(json) case Success(n) => Success(Some(Format.Int(n))) case Failure(_) => Success(Some(Write(json))))
    case _ => Failure("must be a text, a number or a boolean")
  }

  // The texts of the items from number i on, after those that are done.
  function {:tailrecursion} TextsOf(items: seq<Json>, i: nat := 0, done: seq<string> := []): Result<seq<string>, string>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Success(done)
    else
      match TextOf(items[i])
      case Failure(reason) => Failure(reason)
      case Success(None) => TextsOf(items, i + 1, done)
      case Success(Some(text)) => TextsOf(items, i + 1, done + [text])
  }

  function WithName(name: string, texts: seq<string>): seq<(string, string)> {
    seq(|texts|, i requires 0 <= i < |texts| => (name, texts[i]))
  }

  function About(name: string, reason: string): string { "The argument \"" + name + "\" " + reason + "." }

  // The parameters of the path, and those of the query.
  function Parameters(wanted: seq<Rest.Parameter>, given: seq<(string, Json)>)
    : (r: Result<(Router.Parameters, seq<(string, string)>), string>)
  {
    if |wanted| == 0 then Success((map[], []))
    else
      var name := wanted[0].name;
      var rest :- Parameters(wanted[1..], given);
      match Get(given, name)
      case None => Success(rest)
      case Some(Array(items)) =>
        if !wanted[0].place.InQuery? || !wanted[0].shape.ListShape? then Failure(About(name, "must not be a list"))
        else
          (match TextsOf(items)
           case Failure(reason) => Failure(About(name, "has an item that is no text, number or boolean"))
           case Success(texts) => Success((rest.0, WithName(name, texts) + rest.1)))
      case Some(json) =>
        match TextOf(json)
        case Failure(reason) => Failure(About(name, reason))
        case Success(None) => Success(rest)
        case Success(Some(text)) =>
          // No request can have an empty part in its path.
          if wanted[0].place.InPath? && text == "" then Failure(About(name, "must not be empty")) else
          Success(if wanted[0].place.InPath? then (rest.0[name := text], rest.1) else (rest.0, [(name, text)] + rest.1))
  }

  function Others(given: seq<(string, Json)>, names: seq<string>): seq<(string, Json)> {
    if |given| == 0 then []
    else (if given[0].0 in names then [] else [given[0]]) + Others(given[1..], names)
  } by method {
    var others: seq<(string, Json)> := [];
    for i := 0 to |given|
      invariant Others(given, names) == others + Others(given[i..], names)
    {
      assert given[i..][0] == given[i] && given[i..][1..] == given[i + 1..];
      if given[i].0 !in names { others := others + [given[i]]; }
    }
    assert given[|given|..] == [] && others + [] == others;
    return others;
  }

  // The body, if the endpoint has one. A missing one is null, and then the endpoint says what it wants.
  function BodyOf(tool: Tool, given: seq<(string, Json)>): Option<Json> {
    match tool.body
    case Nowhere => None
    case FromRest => Some(Json.Object(Others(given, NamesOf(tool.arguments))))
    case FromBody => Some(Get(given, BodyArgument()).GetOr(Null))
  }

  function FirstUnknown(given: seq<(string, Json)>, names: seq<string>): (r: Option<string>)
    ensures r.None? ==> forall field <- given :: field.0 in names
  {
    if |given| == 0 then None
    else if given[0].0 !in names then Some(given[0].0) else FirstUnknown(given[1..], names)
  } by method {
    for i := 0 to |given|
      invariant FirstUnknown(given, names) == FirstUnknown(given[i..], names)
    {
      assert given[i..][0] == given[i] && given[i..][1..] == given[i + 1..];
      if given[i].0 !in names { return Some(given[i].0); }
    }
    return None;
  }

  // Headers that say something about the body of the request, which is another one now.
  predicate IsAboutBody(name: string) {
    var lower := Text.ToLowerAscii(name);
    "content-" <= lower || lower in ["transfer-encoding", "expect", "trailer"]
  }

  function WithoutBodyHeaders(headers: Headers): Headers {
    if |headers| == 0 then []
    else (if IsAboutBody(headers[0].0) then [] else [headers[0]]) + WithoutBodyHeaders(headers[1..])
  }

  // JSON does not say which of two members with the same name counts, and others may choose another one than Get.
  predicate HasTwice(given: seq<(string, Json)>) { Repeated(seq(|given|, i requires 0 <= i < |given| => given[i].0)) != [] }

  // What the endpoint gets: as if somebody had sent this request to it, with the token, the cookies and the other
  // headers of the one that brought the call. Or what is wrong with the arguments, in words for the model.
  function RequestOf(tool: Tool, given: seq<(string, Json)>, outer: Request): (r: Result<(Router.Parameters, Request), string>)
    ensures r.Success? ==> r.value.1.verb == tool.verb && r.value.1.client == outer.client
  {
    match FirstUnknown(given, tool.properties)
    case Some(name) => Failure("There is no argument \"" + name + "\". It takes: " + Text.Join(tool.properties, ", ") + ".")
    case None =>
      // The first comparison is quick when there are very many.
      if |given| > |tool.properties| || HasTwice(given) then Failure("An argument is there twice.") else
      match Parameters(tool.arguments, given)
      case Failure(reason) => Failure(reason)
      case Success((path, query)) =>
        var body := BodyOf(tool, given);
        var headers := WithoutBodyHeaders(outer.headers);
        var segments := Router.Fill(tool.pattern, path).GetOr([]);
        Success((path, Request(
          tool.verb, Url.FormatPath(segments), Url.FormatQuery(query),
          if body.Some? then headers + [("Content-Type", "application/json")] else headers,
          if body.Some? then Utf8.Encode(Write(body.value)) else [],
          outer.client)))
  }

  // ---------------------------------------------------------------- from a response to a result

  function TextContent(text: string): Json { Json.Object([("type", String("text")), ("text", String(text))]) }

  function Failed(text: string): seq<(string, Json)> {
    [("content", Array([TextContent(text)])), ("isError", Bool(true))]
  }

  // A picture, a sound or some other file.
  function FileContent(kind: string, path: string, body: seq<uint8>): Json {
    var data := String(Base64.Encode(body));
    if "image/" <= kind then Json.Object([("type", String("image")), ("data", data), ("mimeType", String(kind))])
    else if "audio/" <= kind then Json.Object([("type", String("audio")), ("data", data), ("mimeType", String(kind))])
    else Json.Object([("type", String("resource")),
                      ("resource", Json.Object([("uri", String("file://" + path)), ("mimeType", String(kind)), ("blob", data)]))])
  }

  function WithoutLastLineEnd(text: string): string {
    if |text| > 0 && text[|text| - 1] == '\n' then text[..|text| - 1] else text
  }

  // The tool has an output schema, and the endpoint answered with something else than it documents.
  function Undocumented(status: nat): seq<(string, Json)> {
    Failed("This was done, with status " + Format.Nat(status) + ", but the server did not answer as it should. Do not repeat it.")
  }

  // `output`: what the tool says that it answers.
  function ResultOf(response: Response, path: string, output: Option<S.Shape>): seq<(string, Json)> {
    var kind := Forms.MediaType(response.Header("Content-Type").GetOr(""));
    var text := response.BodyText();
    var isJson := kind == "application/json" || (|kind| > 5 && kind[|kind| - 5..] == "+json");
    var isText := text.Success? && (isJson || "text/" <= kind || kind == "");
    var content := if text.Success? then WithoutLastLineEnd(text.value) else "";
    if !(200 <= response.status < 300) then
      Failed(if isText && content != "" then content else "This failed with status " + Format.Nat(response.status) + ".")
    else if output.Some? && !(isJson && isText) then Undocumented(response.status)
    else if response.body == [] then [("content", Array([TextContent("Done.")]))]
    else if !isText then [("content", Array([FileContent(kind, path, response.body)]))]
    else
      var shown := [("content", Array([TextContent(content)]))];
      if output.None? then shown
      else
        match Parse(text.value)
        case Failure(_) => Undocumented(response.status)
        case Success(json) =>
          if !IsResult(output.value) then shown + [("structuredContent", Json.Object([(ResultName, json)]))]
          else if json.Object? then shown + [("structuredContent", json)] else Undocumented(response.status)
  }

  // ---------------------------------------------------------------- messages

  // An error of JSON-RPC, for the program that asks, not for the model.
  function ErrorResponse(status: nat, id: Json, code: int, message: string, data: seq<(string, Json)> := []): (r: Response)
    ensures r.status == status
  {
    JsonResponse(status, Json.Object([("jsonrpc", String("2.0")), ("id", id), ("error", Json.Object(
      [("code", OfInt(code)), ("message", String(message))]
      + (if data == [] then [] else [("data", Json.Object(data))])))]))
  }

  function ResultResponse(id: Json, result: seq<(string, Json)>): (r: Response)
    ensures r.status == 200
  {
    JsonResponse(200, Json.Object([("jsonrpc", String("2.0")), ("id", id), ("result", Json.Object(result))]))
  }

  // Who answers. The list of tools never changes while the program runs.
  datatype Host = Host(name: string, version: string, instructions: string, origins: seq<string>, tools: seq<Tool>, list: Json)
  {
    function Info(): Json { Json.Object([("name", String(name)), ("version", String(version))]) }

    // What every result has since 2026-07-28.
    function Dressed(result: seq<(string, Json)>, isModern: bool): seq<(string, Json)> {
      if !isModern then result
      else [("resultType", String("complete"))] + result
           + [("_meta", Json.Object([("io.modelcontextprotocol/serverInfo", Info())]))]
    }

    function Introduction(): seq<(string, Json)> {
      [("capabilities", Json.Object([("tools", Json.Object([]))]))]
      + (if instructions == "" then [] else [("instructions", String(instructions))])
    }
  }

  // For five minutes; everybody gets the same.
  const Cacheable := [("ttlMs", OfInt(300_000)), ("cacheScope", String("public"))]

  // What to do with a request to /mcp.
  datatype Step =
    | Answer(response: Response)
    | Call(id: Json, tool: Tool, arguments: seq<(string, Json)>, isModern: bool)

  function StringIn(fields: seq<(string, Json)>, name: string): Option<string> {
    match Get(fields, name) case Some(String(text)) => Some(text) case _ => None
  }

  function FieldsIn(fields: seq<(string, Json)>, name: string): Option<seq<(string, Json)>> {
    match Get(fields, name) case Some(Object(inner)) => Some(inner) case _ => None
  }

  // Pages of other sites cannot come here, not even under a name that suddenly means this computer (DNS rebinding). So a
  // page counts as another site unless it is listed, whatever its Host.
  predicate IsAllowed(request: Request, origins: seq<string>) {
    match request.Header("Origin") case None => true case Some(origin) => origin in origins || "*" in origins
  }

  function Receive(host: Host, request: Request): (step: Step)
    ensures step.Call? ==> step.tool in host.tools && request.verb == POST && IsAllowed(request, host.origins)
    ensures step.Call? && step.isModern ==> request.Header("MCP-Protocol-Version") == Some(Modern)
    ensures step.Call? && step.isModern ==> HeaderName(request) == Some(step.tool.name)
  {
    if !IsAllowed(request, host.origins) then
      Answer(ErrorResponse(403, Null, -32600, "This request comes from a page of another site."))
    else if request.verb != POST then
      Answer(ErrorResponse(405, Null, -32600, "Only POST is used here.").WithHeader("Allow", "POST"))
    else if !Rest.IsJson(request.Header("Content-Type")) then
      Answer(ErrorResponse(415, Null, -32600, "The message must be application/json."))
    else
      var message: Result<Json, BodyError> := request.BodyJson((json: Json) => Success(json));
      match message
      case Failure(_) => Answer(ErrorResponse(400, Null, -32700, "The message is not JSON."))
      case Success(Object(message)) =>
        (match (StringIn(message, "jsonrpc"), StringIn(message, "method"), Get(message, "id"))
         case (Some("2.0"), Some(_), None) => Answer(EmptyResponse(202))   // a notification: there is nothing to do
         case (Some("2.0"), Some(name), Some(id)) =>
           if !(id.String? || id.Number?) then Answer(ErrorResponse(400, Null, -32600, "The id must be a text or a number."))
           else if Get(message, "params").Some? && FieldsIn(message, "params").None? then
             Answer(ErrorResponse(400, id, -32602, "The parameters must be an object."))
           else ReadRequest(host, request, id, name, FieldsIn(message, "params").GetOr([]))
         case _ => Answer(ErrorResponse(400, Null, -32600, "This is no request of JSON-RPC 2.0.")))
      case Success(_) => Answer(ErrorResponse(400, Null, -32600, "The message must be one object."))
  }

  const Base64Start := "=?base64?"
  const Base64End := "?="

  // The header Mcp-Name, which can be encoded.
  function HeaderName(request: Request): Option<string> {
    match request.Header("Mcp-Name")
    case None => None
    case Some(value) =>
      if |value| < |Base64Start| + |Base64End| || !(Base64Start <= value) || value[|value| - |Base64End|..] != Base64End then Some(value)
      else
        match Base64.Decode(value[|Base64Start|..|value| - |Base64End|])
        case Failure(_) => None
        case Success(bytes) => match Utf8.Decode(bytes) case Success(text) => Some(text) case Failure(_) => None
  }

  function ReadRequest(host: Host, request: Request, id: Json, name: string, params: seq<(string, Json)>): (step: Step)
    requires request.verb == POST && IsAllowed(request, host.origins)
    ensures step.Call? ==> step.tool in host.tools
    ensures step.Call? && step.isModern ==> request.Header("MCP-Protocol-Version") == Some(Modern)
    ensures step.Call? && step.isModern ==> HeaderName(request) == Some(step.tool.name)
  {
    var meta := FieldsIn(params, "_meta").GetOr([]);
    var header := request.Header("MCP-Protocol-Version");
    match StringIn(meta, "io.modelcontextprotocol/protocolVersion")
    case Some(version) =>
      if header != Some(version) then Mismatch(id, "MCP-Protocol-Version")
      else if version != Modern then Unsupported(id, version)
      else if FieldsIn(meta, "io.modelcontextprotocol/clientCapabilities").None? then
        Answer(ErrorResponse(400, id, -32602, "_meta needs io.modelcontextprotocol/clientCapabilities."))
      else if request.Header("Mcp-Method") != Some(name) then Mismatch(id, "Mcp-Method")
      else if name == "tools/call" && (HeaderName(request).None? || HeaderName(request) != StringIn(params, "name")) then
        Mismatch(id, "Mcp-Name")
      else if name == "server/discover" then
        Answer(ResultResponse(id, host.Dressed(
          [("supportedVersions", S.StringArray([Modern] + Legacy))] + host.Introduction() + Cacheable, true)))
      else Common(host, id, name, params, true)
    case None =>
      if header == Some(Modern) then
        Answer(ErrorResponse(400, id, -32602, "_meta needs io.modelcontextprotocol/protocolVersion."))
      else if name == "initialize" then
        var version := StringIn(params, "protocolVersion").GetOr("");
        Answer(ResultResponse(id,
          [("protocolVersion", String(if version in Legacy then version else Legacy[0])), ("serverInfo", host.Info())]
          + host.Introduction()))
      else if header.Some? && header.value !in Legacy then Unsupported(id, header.value)
      else if name == "ping" then Answer(ResultResponse(id, []))
      else Common(host, id, name, params, false)
  }

  function Mismatch(id: Json, header: string): Step {
    Answer(ErrorResponse(400, id, -32020, "Header mismatch: " + header + " is missing or differs from the message."))
  }

  function Unsupported(id: Json, version: string): Step {
    Answer(ErrorResponse(400, id, -32022, "Unsupported protocol version",
                         [("supported", S.StringArray([Modern] + Legacy)), ("requested", String(version))]))
  }

  // The methods that are the same in all versions.
  function Common(host: Host, id: Json, name: string, params: seq<(string, Json)>, isModern: bool): (step: Step)
    ensures step.Call? ==> step.tool in host.tools && step.isModern == isModern
    ensures step.Call? ==> StringIn(params, "name") == Some(step.tool.name)
  {
    if name == "tools/list" then
      if Get(params, "cursor") !in [None, Some(Null)] then Answer(ErrorResponse(200, id, -32602, "Invalid cursor"))   // there is one page
      else Answer(ResultResponse(id, host.Dressed([("tools", host.list)] + (if isModern then Cacheable else []), isModern)))
    else if name == "tools/call" then
      match StringIn(params, "name")
      case None => Answer(ErrorResponse(200, id, -32602, "The name of the tool is missing."))
      case Some(tool) =>
        match Find(host.tools, tool)
        case None => Answer(ErrorResponse(200, id, -32602, "Unknown tool: " + tool))
        case Some(tool) =>
          match Get(params, "arguments")
          case None => Call(id, tool, [], isModern)
          case Some(Null) => Call(id, tool, [], isModern)
          case Some(Object(given)) => Call(id, tool, given, isModern)
          case Some(_) => Answer(ErrorResponse(200, id, -32602, "The arguments must be an object."))
    else
      // Before 2026-07-28, 404 meant that a session was over.
      Answer(ErrorResponse(if isModern then 404 else 200, id, -32601, "Method not found: " + name))
  }

  // ---------------------------------------------------------------- lemmas

  // No argument is ignored and none is there twice, and the query that the endpoint reads has the texts that were given.
  lemma ArgumentsArrive(tool: Tool, given: seq<(string, Json)>, outer: Request)
    requires RequestOf(tool, given, outer).Success?
    ensures (forall field <- given :: field.0 in tool.properties) && !HasTwice(given)
    ensures Parameters(tool.arguments, given).Success?
    ensures var (path, inner) := RequestOf(tool, given, outer).value;
            && path == Parameters(tool.arguments, given).value.0
            && inner.Parameters() == Success(Parameters(tool.arguments, given).value.1)
  {
    Url.ParseQueryFormatQuery(Parameters(tool.arguments, given).value.1);
  }

  // The endpoint sees the same user as if the request had come to it: the same token in the header, and the same cookies.
  lemma SameCaller(tool: Tool, given: seq<(string, Json)>, outer: Request)
    requires RequestOf(tool, given, outer).Success?
    ensures var inner := RequestOf(tool, given, outer).value.1;
            inner.Header("Authorization") == outer.Header("Authorization") && inner.Header("Cookie") == outer.Header("Cookie")
  {
    HeaderStays(outer.headers, "Authorization");
    HeaderStays(outer.headers, "Cookie");
  }

  lemma HeaderStays(headers: Headers, name: string)
    requires name in ["Authorization", "Cookie"]
    ensures HeaderValue(WithoutBodyHeaders(headers), name) == HeaderValue(headers, name)
    ensures HeaderValue(WithoutBodyHeaders(headers) + [("Content-Type", "application/json")], name) == HeaderValue(headers, name)
  {
    var type_ := [("Content-Type", "application/json")];
    if |headers| == 0 {
      assert WithoutBodyHeaders(headers) + type_ == type_;
      assert !SameHeaderName(type_[0].0, name) by {
        assert Text.ToLowerAscii("Content-Type")[2] == 'n';
        assert Text.ToLowerAscii("Authorization")[2] == 't' && Text.ToLowerAscii("Cookie")[2] == 'o';
      }
    } else {
      HeaderStays(headers[1..], name);
      var rest := WithoutBodyHeaders(headers[1..]);
      if IsAboutBody(headers[0].0) {
        NotAboutBody(headers[0].0, name);
        assert WithoutBodyHeaders(headers) == rest;
      } else {
        assert WithoutBodyHeaders(headers) + type_ == [headers[0]] + (rest + type_);
      }
    }
  }

  lemma NotAboutBody(header: string, name: string)
    requires IsAboutBody(header) && name in ["Authorization", "Cookie"]
    ensures !SameHeaderName(header, name)
  {
    var lower := Text.ToLowerAscii(header);
    assert Text.ToLowerAscii("Authorization") == "authorization";
    assert Text.ToLowerAscii("Cookie") == "cookie";
    if "content-" <= lower { assert lower[2] == 'n'; }
  }

  // ---------------------------------------------------------------- the handler

  class Server_<!Action, !User(!new)> extends Server.Handler {
    const app: RestServer.App<Action, User>
    const host: Host
    const path: string

    // Use New, which also looks for mistakes.
    constructor (app: RestServer.App<Action, User>, instructions: string, path: string) {
      this.app, this.path := app, path;
      var tools := ToolsOf(app.parts.endpoints);
      host := Host(app.title, app.version, instructions, app.origins, tools, Array(ToolList(app.parts.endpoints, tools)));
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path != path {
        response := app.Handle(request);
        return;
      }
      match Receive(host, request)
      case Answer(answer) => return answer;
      case Call(id, tool, arguments, isModern) =>
        if tool.index >= |app.parts.endpoints| { return ErrorResponse(500, id, -32603, "Internal error"); }
        // First of all who it is, as for a request: only then the arguments, which can be large.
        var output := OutputShape(app.parts.endpoints[tool.index].answers);
        var user := app.Admit(tool.index, request.(verb := tool.verb));
        if user.Failure? {
          // Without a good token, the program has to do something, not the model.
          return if user.error.status == 401 then user.error
                 else ResultResponse(id, host.Dressed(ResultOf(user.error, request.path, output), isModern));
        }
        match RequestOf(tool, arguments, request) {
          case Failure(reason) => return ResultResponse(id, host.Dressed(Failed(reason), isModern));
          case Success((parameters, inner)) =>
            var answer := app.Enter(tool.index, parameters, inner, user.value);
            if answer.status == 401 { return answer; }
            return ResultResponse(id, host.Dressed(ResultOf(answer, inner.path, output), isModern));
        }
    }
  }

  // The app with its tools at `path`. `instructions` can tell models what this server is for, and what to do first.
  method New<Action, User(!new)>(app: RestServer.App<Action, User>, instructions: string := "", path: string := "/mcp")
    returns (r: Result<Server_<Action, User>, seq<Mistake>>)
  {
    var mistakes := Mistakes(app.parts.endpoints, ToolsOf(app.parts.endpoints));
    if mistakes != [] { return Failure(mistakes); }
    var server := new Server_(app, instructions, path);
    return Success(server);
  }
}
