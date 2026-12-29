// Plus.OpenApi: the documentation of an API of Plus.Rest, as an OpenAPI 3.1 document and as a web page.
// Pure: both are made from the same table of endpoints that answers the requests, so they cannot differ
// from it.
module Plus.OpenApi {
  import opened Std.Wrappers
  import opened Json
  import Http.Message
  import Router = Http.Router
  import S = Schema
  import Rest
  import Format
  import Text

  const Prefix := "#/components/schemas/"

  // ---------------------------------------------------------------- the document

  function Document<Action>(api: Rest.Api<Action>): Json {
    var known := EndpointDefinitions(api.endpoints, []);
    var problem := Free("Problem", seq(|known|, i requires 0 <= i < |known| => known[i].0));   // the API may have a Problem of its own
    var schemas := [(problem, ProblemSchema())] + known;
    var ids := OperationIds(api.endpoints, 0, []);
    var token := Json.Object(
      [("bearer", Json.Object([("type", String("http")), ("scheme", String("bearer"))]))]
      + (match api.tokenCookie
         case None => []
         case Some(name) =>
           [("cookie", Json.Object([("type", String("apiKey")), ("in", String("cookie")), ("name", String(name))]))]));
    var ways := [Json.Object([("bearer", Array([]))])]
      + if api.tokenCookie.Some? then [Json.Object([("cookie", Array([]))])] else [];
    Json.Object([
      ("openapi", String("3.1.0")),
      ("info", Json.Object([("title", String(api.title)), ("version", String(api.version))])),
      ("paths", Json.Object(Paths(api.endpoints, Shared(ways, problem, ids), 0, []))),
      ("components", Json.Object([("schemas", Json.Object(schemas))]
        + if exists i | 0 <= i < |api.endpoints| :: api.endpoints[i].needsToken then [("securitySchemes", token)] else []))])
  }

  // What Rest.ProblemResponse and Rest.RefusalResponse send.
  function ProblemSchema(): Json {
    var text := S.OfType("string", []);
    var problem := S.OfType("object", [("properties", Json.Object([
      ("in", text), ("name", text), ("pointer", text), ("message", text)]))]);
    S.OfType("object", [
      ("properties", Json.Object([("title", text), ("status", S.OfType("integer", [])), ("detail", text),
                             ("errors", S.OfType("array", [("items", problem)]))])),
      ("required", S.StringArray(["title", "status", "detail"]))])
  }

  // The first of name, name_2, name_3, ... that is not taken.
  function Free(name: string, taken: seq<string>): string { if name in taken then Numbered(name, taken, 2, |taken|) else name }

  // There are at most |taken| numbers to skip.
  function Numbered(name: string, taken: seq<string>, n: nat, more: nat): string
    decreases more
  {
    var next := name + "_" + Format.Nat(n);
    if more > 0 && next in taken then Numbered(name, taken, n + 1, more - 1) else next
  }

  // A name for each operation, which no other has.
  function OperationIds<Action>(endpoints: seq<Rest.Endpoint<Action>>, i: nat, done: seq<string>): (ids: seq<string>)
    requires i == |done| <= |endpoints|
    ensures |ids| == |endpoints|
    decreases |endpoints| - i
  {
    if i == |endpoints| then done else OperationIds(endpoints, i + 1, done + [Free(OperationId(endpoints[i]), done)])
  }

  // What the parts of the document have in common. `ways`: how a user can be known, for the endpoints that need one.
  datatype Shared = Shared(ways: seq<Json>, problem: string, ids: seq<string>)

  // OpenAPI knows these methods only. An endpoint with another one works, and is on the page, but not in the document.
  predicate IsKnownMethod(name: string) { name in ["get", "put", "post", "delete", "options", "head", "patch", "trace"] }

  // The operations of each path together, in the order in which the paths first appear.
  function Paths<Action>(endpoints: seq<Rest.Endpoint<Action>>, shared: Shared, i: nat, done: seq<string>)
    : seq<(string, Json)>
    requires i <= |endpoints| == |shared.ids|
    decreases |endpoints| - i
  {
    if i == |endpoints| then []
    else
      var path := endpoints[i].path;
      if path in done then Paths(endpoints, shared, i + 1, done)
      else [(path, Json.Object(Operations(endpoints, shared, i, path, [])))] + Paths(endpoints, shared, i + 1, done + [path])
  }

  function Operations<Action>(endpoints: seq<Rest.Endpoint<Action>>, shared: Shared, i: nat, path: string, done: seq<string>)
    : seq<(string, Json)>
    requires i <= |endpoints| == |shared.ids|
    decreases |endpoints| - i
  {
    if i == |endpoints| then []
    else
      var name := Text.ToLowerAscii(Message.MethodName(endpoints[i].verb));
      if endpoints[i].path != path || name in done || !IsKnownMethod(name) then Operations(endpoints, shared, i + 1, path, done)
      else [(name, Operation(endpoints[i], shared.ids[i], shared.ways, shared.problem))] + Operations(endpoints, shared, i + 1, path, done + [name])
  }

  function Operation<Action>(endpoint: Rest.Endpoint<Action>, id: string, ways: seq<Json>, problem: string): Json {
    var parameters := endpoint.input.parameters;
    var takesInput := parameters != [] || !endpoint.input.body.NoBody?;
    Json.Object(
      [("operationId", String(id))]
      + (if endpoint.summary == "" then [] else [("summary", String(endpoint.summary))])
      + (if endpoint.group == "" then [] else [("tags", S.StringArray([endpoint.group]))])
      + (if parameters == [] then [] else [("parameters", Array(
           seq(|parameters|, i requires 0 <= i < |parameters| => ParameterJson(parameters[i]))))])
      + (match endpoint.input.body
         case NoBody => []
         case body => [("requestBody", Json.Object([("required", Bool(true)), ("content", BodyContent(body))]))])
      + [("responses", Json.Object(
           Answers(endpoint.answers, [], problem)
           + (if takesInput && !Documents(endpoint, 400) then [("400", ProblemAnswer("The request is not well formed", problem))] else [])
           + (if !endpoint.input.body.NoBody? && !Documents(endpoint, 415)
              then [("415", ProblemAnswer("The body is not sent as "
                + if endpoint.input.body.JsonBody? then "JSON" else if endpoint.input.body.FormBody? then "a form" else "what it should be", problem))]
              else [])
           + (if takesInput && !Documents(endpoint, 422) then [("422", ProblemAnswer("The input is not valid", problem))] else [])
           + (if endpoint.needsToken && !Documents(endpoint, 401) then [("401", ProblemAnswer("No valid token", problem))] else [])
           + (if !takesInput && !endpoint.needsToken && endpoint.answers == []
              then [("default", Json.Object([("description", String("Any response"))]))] else [])))]
      + (if endpoint.needsToken then [("security", Array(ways))] else []))
  }

  // A name for generated clients: "get_notes_id" for GET /notes/{id}.
  function OperationId<Action>(endpoint: Rest.Endpoint<Action>): string {
    var path := endpoint.path;
    Text.ToLowerAscii(Message.MethodName(endpoint.verb))
    + Text.Join(seq(|path|, i requires 0 <= i < |path| =>
        if path[i] in "{}" then "" else if IsNameCharacter(path[i]) then [path[i]] else "_"), "")
  }

  predicate IsNameCharacter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' }

  predicate Documents<Action>(endpoint: Rest.Endpoint<Action>, status: nat) {
    exists answer <- endpoint.answers :: answer.status == status
  }

  // The name and the schema, with the description and the default.
  function Described(p: Rest.Parameter): (string, Json) {
    S.DocumentProperty(S.Property(p.name, p.shape, p.required, p.description, p.absent), Prefix)
  }

  function ParameterJson(parameter: Rest.Parameter): Json {
    Json.Object([("name", String(parameter.name)), ("in", String(Rest.PlaceName(parameter.place))),
            ("required", Bool(parameter.required || parameter.place.InPath?)),
            ("schema", Described(parameter.(description := "")).1)]
           + if parameter.description == "" then [] else [("description", String(parameter.description))])
  }

  function Content(shape: S.Shape): Json {
    Json.Object([("application/json", Json.Object([("schema", S.Document(shape, Prefix))]))])
  }

  function BodyContent(body: Rest.BodyShape): Json {
    match body
    case JsonBody(shape) => Content(shape)
    case FormBody(fields) =>
      var schema := Json.Object([("schema", S.OfType("object",
        [("properties", Json.Object(seq(|fields|, i requires 0 <= i < |fields| => Described(fields[i])))),
         ("required", S.StringArray(RequiredNames(fields)))]))]);
      Json.Object([("multipart/form-data", schema)]
        + if exists field <- fields :: IsFile(field.shape) then [] else [("application/x-www-form-urlencoded", schema)])
    case BytesBody(contentType) => Json.Object([(contentType, Json.Object([]))])
    case _ => Json.Object([])
  }

  predicate IsFile(shape: S.Shape) {
    shape == Rest.FileShape || (shape.ListShape? && shape.item == Rest.FileShape)
  }

  function RequiredNames(fields: seq<Rest.Parameter>): seq<string> {
    if |fields| == 0 then [] else (if fields[0].required then [fields[0].name] else []) + RequiredNames(fields[1..])
  }

  function ProblemAnswer(description: string, problem: string): Json {
    Json.Object([("description", String(description)),
            ("content", Json.Object([("application/problem+json",
              Json.Object([("schema", Json.Object([("$ref", String(Prefix + problem))]))]))]))])
  }

  // The first answer documented for a status counts.
  function Answers(answers: seq<Rest.Answer>, done: seq<nat>, problem: string): seq<(string, Json)>
    decreases |answers|
  {
    if |answers| == 0 then []
    else
      var answer := answers[0];
      if answer.status in done then Answers(answers[1..], done, problem)
      else
        var description := if answer.description == "" then Rest.ReasonPhraseOf(answer.status) else answer.description;
        var json :=
          if answer.body.Some? then
            Json.Object([("description", String(description)), ("content", Content(answer.body.value))])
          else if answer.contentType != "" then
            Json.Object([("description", String(description)),
                         ("content", Json.Object([(answer.contentType, Json.Object([]))]))])
          else if answer.status >= 400 then ProblemAnswer(description, problem)
          else Json.Object([("description", String(description))]);
        [(Format.Nat(answer.status), json)] + Answers(answers[1..], done + [answer.status], problem)
  }

  function EndpointDefinitions<Action>(endpoints: seq<Rest.Endpoint<Action>>, done: seq<(string, Json)>)
    : seq<(string, Json)>
    decreases |endpoints|
  {
    if |endpoints| == 0 then done
    else
      var withBody := match endpoints[0].input.body
        case JsonBody(shape) => S.Definitions(shape, Prefix, done)
        case _ => done;
      EndpointDefinitions(endpoints[1..], AnswerDefinitions(endpoints[0].answers, withBody))
  }

  function AnswerDefinitions(answers: seq<Rest.Answer>, done: seq<(string, Json)>): seq<(string, Json)>
    decreases |answers|
  {
    if |answers| == 0 then done
    else
      AnswerDefinitions(answers[1..],
        match answers[0].body
        case None => done
        case Some(shape) => S.Definitions(shape, Prefix, done))
  }

  // ---------------------------------------------------------------- the web page

  function EscapeCharacter(c: char): string {
    match c
    case '&' => "&amp;"
    case '<' => "&lt;"
    case '>' => "&gt;"
    case '"' => "&quot;"
    case '\'' => "&#39;"
    case _ => [c]
  }

  // Text as HTML: nothing in it is read as a tag or ends an attribute.
  function Escape(text: string): string {
    Text.Join(seq(|text|, i requires 0 <= i < |text| => EscapeCharacter(text[i])), "")
  }

  function ShapeText(shape: S.Shape): string
    decreases shape
  {
    match shape
    case AnyShape => "anything"
    case BoolShape => "true or false"
    case IntShape(minimum, maximum) =>
      "whole number" + (if minimum.Some? then ", at least " + Format.Int(minimum.value) else "")
      + (if maximum.Some? then ", at most " + Format.Int(maximum.value) else "")
    case DecimalShape(places) => "number with at most " + Format.Nat(places) + " decimals"
    case StringShape(minLength, maxLength, format) =>
      (if format == "" then "text" else format)
      + (if minLength > 0 then ", at least " + Format.Nat(minLength) + " characters" else "")
      + (if maxLength.Some? then ", at most " + Format.Nat(maxLength.value) + " characters" else "")
    case ChoiceShape(names) => "one of: " + Text.Join(names, ", ")
    case ListShape(item, _) => "list of " + ShapeText(item)
    case OptionShape(inner) => ShapeText(inner) + ", or null"
    case ObjectShape(name, _) => name
    case UnionShape(name, _, _) => name
  }

  function Row(name: string, about: string, shape: S.Shape, required: bool, description: string): string {
    "<tr><td><code>" + Escape(name) + "</code></td><td>" + about + "</td><td>" + Escape(ShapeText(shape))
    + (if required then "" else " <i>(optional)</i>") + "</td><td>" + Escape(description) + "</td></tr>\n"
  }

  function ParameterRows(parameters: seq<Rest.Parameter>): string {
    if |parameters| == 0 then ""
    else
      var p := parameters[0];
      Row(p.name, Rest.PlaceName(p.place), p.shape, p.required, p.description) + ParameterRows(parameters[1..])
  }

  function PropertyRows(properties: seq<S.Property>): string {
    if |properties| == 0 then ""
    else
      var p := properties[0];
      Row(p.name, "body", p.shape, p.required, p.description) + PropertyRows(properties[1..])
  }

  function AnswerRows(answers: seq<Rest.Answer>): string {
    if |answers| == 0 then ""
    else
      "<li><b>" + Format.Nat(answers[0].status) + "</b> "
      + Escape(if answers[0].description == "" then Rest.ReasonPhraseOf(answers[0].status) else answers[0].description)
      + (if answers[0].body.Some? then ": " + Escape(ShapeText(answers[0].body.value))
         else if answers[0].contentType != "" then ": " + Escape(answers[0].contentType) else "") + "</li>\n"
      + AnswerRows(answers[1..])
  }

  function EndpointHtml<Action>(endpoint: Rest.Endpoint<Action>): string {
    var rows := ParameterRows(endpoint.input.parameters)
      + (match endpoint.input.body
         case JsonBody(ObjectShape(_, properties)) => PropertyRows(properties)
         case JsonBody(shape) => Row("", "body", shape, true, "")
         case FormBody(fields) => ParameterRows(fields)
         case BytesBody(contentType) => Row("", "body", S.StringShape(0, None, contentType), true, "")
         case _ => "");
    "<section><h3><b>" + Escape(Message.MethodName(endpoint.verb)) + "</b> <code>" + Escape(endpoint.path) + "</code>"
    + (if endpoint.needsToken then " <small>needs a token</small>" else "") + "</h3>\n"
    + (if endpoint.summary == "" then "" else "<p>" + Escape(endpoint.summary) + "</p>\n")
    + (if rows == "" then "" else "<table>\n" + rows + "</table>\n")
    + (if endpoint.answers == [] then "" else "<ul>\n" + AnswerRows(endpoint.answers) + "</ul>\n") + "</section>\n"
  }

  function EndpointsHtml<Action>(endpoints: seq<Rest.Endpoint<Action>>, group: string): string {
    if |endpoints| == 0 then ""
    else
      (if endpoints[0].group == group || endpoints[0].group == "" then ""
       else "<h2>" + Escape(endpoints[0].group) + "</h2>\n")
      + EndpointHtml(endpoints[0]) + EndpointsHtml(endpoints[1..], endpoints[0].group)
  }

  const Style :=
    "body{font:16px/1.5 system-ui,sans-serif;max-width:56rem;margin:2rem auto;padding:0 1rem;color:#1c2230;background:#fff}"
    + "section{border-top:1px solid #d5dae3;padding:.5rem 0}h3{margin:.5rem 0;font-weight:400}h3 b{color:#0a5c8c}"
    + "small{color:#8a4b00}table{border-collapse:collapse}td{padding:.2rem .8rem .2rem 0;vertical-align:top}"
    + "@media(prefers-color-scheme:dark){body{color:#dfe4ee;background:#14171d}section{border-color:#333a47}"
    + "h3 b{color:#6cc0f0}a{color:#6cc0f0}small{color:#e0a050}}"

  // One page without scripts or anything from other servers. `document` is where the OpenAPI document is.
  function Page<Action>(api: Rest.Api<Action>, document: string): string {
    "<!DOCTYPE html>\n<html lang=\"en\"><head><meta charset=\"utf-8\"><title>" + Escape(api.title)
    + "</title><meta name=\"viewport\" content=\"width=device-width\"><style>" + Style + "</style></head><body>\n<h1>"
    + Escape(api.title) + " <small>" + Escape(api.version) + "</small></h1>\n<p><a href=\"" + Escape(document)
    + "\">OpenAPI document</a></p>\n" + EndpointsHtml(api.endpoints, "") + "</body></html>\n"
  }
}
