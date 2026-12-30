// Plus.Http.Message: HTTP requests and responses as plain immutable data, with helpers.
// Pure and verified; no networking here (see Plus.Http.Client and Plus.Http.Server).
module Plus.Http.Message {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Json
  import JsonBytes
  import Text
  import Utf8
  import Url

  // ---------------------------------------------------------------- methods

  datatype Method = GET | HEAD | POST | PUT | PATCH | DELETE | OPTIONS | Custom(name: string)

  function MethodName(verb: Method): string {
    match verb
    case GET => "GET"
    case HEAD => "HEAD"
    case POST => "POST"
    case PUT => "PUT"
    case PATCH => "PATCH"
    case DELETE => "DELETE"
    case OPTIONS => "OPTIONS"
    case Custom(name) => name
  }

  // Method names are case-sensitive: "get" is Custom("get").
  function ParseMethod(name: string): Method {
    if name == "GET" then GET
    else if name == "HEAD" then HEAD
    else if name == "POST" then POST
    else if name == "PUT" then PUT
    else if name == "PATCH" then PATCH
    else if name == "DELETE" then DELETE
    else if name == "OPTIONS" then OPTIONS
    else Custom(name)
  }

  lemma MethodNameOfParse(name: string)
    ensures MethodName(ParseMethod(name)) == name
  {}

  // ---------------------------------------------------------------- headers

  // Header fields in order. Names compare without regard to ASCII case; a name may repeat.
  type Headers = seq<(string, string)>

  predicate SameHeaderName(a: string, b: string) {
    Text.EqualsIgnoreAsciiCase(a, b)
  }

  // The value of the first header called `name`.
  function HeaderValue(headers: Headers, name: string): (r: Option<string>)
    ensures r.None? ==> forall h <- headers :: !SameHeaderName(h.0, name)
  {
    if |headers| == 0 then None
    else if SameHeaderName(headers[0].0, name) then Some(headers[0].1)
    else HeaderValue(headers[1..], name)
  } by method {
    var n := Size(headers);
    assert headers[0..] == headers;
    for i: uint32 := 0 to n
      invariant HeaderValue(headers, name) == HeaderValue(headers[i..], name)
    {
      assert headers[i..][1..] == headers[i + 1..];
      if SameHeaderName(headers[i].0, name) { return Some(headers[i].1); }
    }
    return None;
  }

  // The values of all headers called `name`, in order.
  function HeaderValues(headers: Headers, name: string): seq<string> {
    if |headers| == 0 then []
    else (if SameHeaderName(headers[0].0, name) then [headers[0].1] else []) + HeaderValues(headers[1..], name)
  }

  // All of them as one value: "a, b". For headers that are lists, which may come in several lines.
  function HeaderList(headers: Headers, name: string): Option<string> {
    var values := HeaderValues(headers, name);
    if |values| == 0 then None else Some(Text.Join(values, ", "))
  }

  // Without the headers called `name`.
  function RemoveHeader(headers: Headers, name: string): (r: Headers)
    ensures forall h <- r :: !SameHeaderName(h.0, name) && h in headers
  {
    if |headers| == 0 then []
    else (if SameHeaderName(headers[0].0, name) then [] else [headers[0]]) + RemoveHeader(headers[1..], name)
  } by method {
    // Most of the time there is nothing to remove.
    if HeaderValue(headers, name).None? {
      NothingToRemove(headers, name);
      return headers;
    }
    r := [];
    var n := Size(headers);
    assert headers[0..] == headers;
    for i: uint32 := 0 to n
      invariant RemoveHeader(headers, name) == r + RemoveHeader(headers[i..], name)
    {
      assert headers[i..][1..] == headers[i + 1..];
      if !SameHeaderName(headers[i].0, name) { r := r + [headers[i]]; }
    }
  }

  lemma NothingToRemove(headers: Headers, name: string)
    requires forall h <- headers :: !SameHeaderName(h.0, name)
    ensures RemoveHeader(headers, name) == headers
  {
    if |headers| > 0 {
      assert headers[0] in headers;
      NothingToRemove(headers[1..], name);
    }
  }

  // With exactly one header called `name`.
  function SetHeader(headers: Headers, name: string, value: string): Headers {
    RemoveHeader(headers, name) + [(name, value)]
  }

  // ---------------------------------------------------------------- bodies

  // Why a body is not the JSON that was expected.
  datatype BodyError = NotText(textError: Utf8.Error) | NotJson(jsonError: Json.Error)

  function JsonOfBytes<T>(body: seq<uint8>, decoder: Json.Decoder<T>): Result<T, BodyError> {
    match Utf8.Decode(body)
    case Failure(error) => Failure(NotText(error))
    case Success(text) =>
      match Json.Parse(text)
      case Failure(error) => Failure(NotJson(error))
      case Success(json) =>
        match decoder(json)
        case Failure(error) => Failure(NotJson(error))
        case Success(x) => Success(x)
  } by method {
    // The same from the bytes, without making the text: see JsonBytes.Parse.
    match JsonBytes.Parse(body) {
      case Failure(NotText(error)) => return Failure(NotText(error));
      case Failure(NotJson(error)) => return Failure(NotJson(error));
      case Success(json) =>
        match decoder(json) {
          case Failure(error) => return Failure(NotJson(error));
          case Success(x) => return Success(x);
        }
    }
  }

  function DescribeBodyError(error: BodyError): string {
    match error
    case NotText(_) => "the body is not UTF-8 text"
    case NotJson(jsonError) => Json.Describe(jsonError)
  }

  // ---------------------------------------------------------------- request

  datatype Request = Request(
    verb: Method,
    path: string,      // as sent, still percent-encoded: "/users/42"
    query: string,     // as sent, without the '?': "page=2&sort=name"
    headers: Headers,
    body: seq<uint8>,
    client: string := "")   // the IP address it came from, "" when unknown; behind a proxy, the address of the proxy
  {
    function Header(name: string): Option<string> {
      HeaderValue(headers, name)
    }

    // The decoded path segments: "/users/a%20b" gives ["users", "a b"].
    function Segments(): Result<seq<string>, Url.Error> {
      Url.PathSegments(path)
    }

    function Parameters(): Result<seq<(string, string)>, Url.Error> {
      Url.ParseQuery(query)
    }

    // The value of a query parameter; None when it is absent or the query is malformed.
    function Parameter(name: string): Option<string> {
      match Parameters()
      case Success(parameters) => Url.Parameter(parameters, name)
      case Failure(_) => None
    }

    function BodyText(): Result<string, Utf8.Error> {
      Utf8.Decode(body)
    }

    // The body as JSON, read with a decoder of Plus.Json: BodyJson(Json.AsString), BodyJson(DecodeUser).
    function BodyJson<T>(decoder: Json.Decoder<T>): Result<T, BodyError> {
      JsonOfBytes(body, decoder)
    }
  }

  // ---------------------------------------------------------------- response

  datatype Response = Response(status: nat, headers: Headers, body: seq<uint8>)
  {
    function Header(name: string): Option<string> {
      HeaderValue(headers, name)
    }

    function WithHeader(name: string, value: string): (r: Response)
      ensures r.status == status && r.body == body
    {
      this.(headers := SetHeader(headers, name, value))
    }

    // One more header, after those with the same name: for Set-Cookie, which can repeat.
    function AddHeader(name: string, value: string): (r: Response)
      ensures r.status == status && r.body == body
    {
      this.(headers := headers + [(name, value)])
    }

    function BodyText(): Result<string, Utf8.Error> {
      Utf8.Decode(body)
    }

    // The body as JSON, read with a decoder of Plus.Json: BodyJson(Json.AsString), BodyJson(DecodeUser).
    function BodyJson<T>(decoder: Json.Decoder<T>): Result<T, BodyError> {
      JsonOfBytes(body, decoder)
    }

    predicate IsSuccess() {
      200 <= status < 300
    }
  }

  // A response without a body.
  function EmptyResponse(status: nat): (r: Response)
    ensures r.status == status
  {
    Response(status, [], [])
  }

  function BytesResponse(status: nat, contentType: string, body: seq<uint8>): (r: Response)
    ensures r.status == status && r.body == body
  {
    Response(status, [("Content-Type", contentType)], body)
  }

  // A text/plain response in UTF-8.
  function TextResponse(status: nat, text: string): (r: Response)
    ensures r.status == status
  {
    BytesResponse(status, "text/plain; charset=utf-8", Utf8.Encode(text))
  }

  // An application/json response, with a line break after the JSON.
  function JsonResponse(status: nat, json: Json.Json): (r: Response)
    ensures r.status == status
  {
    BytesResponse(status, "application/json", JsonBytes.WriteLine(json))
  }

  function NotFoundResponse(): (r: Response)
    ensures r.status == 404
  {
    TextResponse(404, "Not Found\n")
  }

  function BadRequestResponse(reason: string): (r: Response)
    ensures r.status == 400
  {
    TextResponse(400, reason + "\n")
  }

  function MethodNames(verbs: seq<Method>): seq<string> {
    seq(|verbs|, i requires 0 <= i < |verbs| => MethodName(verbs[i]))
  }

  // 405 with the Allow header that the status requires.
  function MethodNotAllowedResponse(allowed: seq<Method>): (r: Response)
    ensures r.status == 405
  {
    TextResponse(405, "Method Not Allowed\n").WithHeader("Allow", Text.Join(MethodNames(allowed), ", "))
  }

  // ---------------------------------------------------------------- lemmas

  lemma SameHeaderNameIsEquivalence(a: string, b: string, c: string)
    ensures SameHeaderName(a, a)
    ensures SameHeaderName(a, b) ==> SameHeaderName(b, a)
    ensures SameHeaderName(a, b) && SameHeaderName(b, c) ==> SameHeaderName(a, c)
  {}

  lemma HeaderValueOfConcat(a: Headers, b: Headers, name: string)
    ensures HeaderValue(a + b, name) == if HeaderValue(a, name).Some? then HeaderValue(a, name) else HeaderValue(b, name)
  {
    if |a| == 0 {
      assert a + b == b;
    } else {
      assert (a + b)[1..] == a[1..] + b;
      HeaderValueOfConcat(a[1..], b, name);
    }
  }

  lemma HeaderValueOfRemove(headers: Headers, removed: string, name: string)
    ensures HeaderValue(RemoveHeader(headers, removed), name)
         == if SameHeaderName(removed, name) then None else HeaderValue(headers, name)
  {
    if |headers| > 0 {
      HeaderValueOfRemove(headers[1..], removed, name);
      var first := if SameHeaderName(headers[0].0, removed) then [] else [headers[0]];
      HeaderValueOfConcat(first, RemoveHeader(headers[1..], removed), name);
    }
  }

  // After SetHeader the header has the new value, under any spelling of its name; other headers
  // are as before.
  lemma HeaderValueOfSet(headers: Headers, changed: string, value: string, name: string)
    ensures HeaderValue(SetHeader(headers, changed, value), name)
         == if SameHeaderName(changed, name) then Some(value) else HeaderValue(headers, name)
  {
    HeaderValueOfRemove(headers, changed, name);
    HeaderValueOfConcat(RemoveHeader(headers, changed), [(changed, value)], name);
  }
}
