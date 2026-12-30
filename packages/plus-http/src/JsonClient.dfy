// Plus.Http.JsonClient: talks to HTTP APIs that take and answer JSON. With a Plus.Schema for each value,
// there is no JSON in the program that uses it. For APIs made with Plus.Rest, and most others.
//
//   var service := Service("https://example.com/api", Some(token));
//   var note :- AskWith(service, POST, "/notes", NewNote(), "Buy milk", NoteSchema());
module Plus.Http.JsonClient {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Client
  import Forms
  import Json
  import S = Schema
  import Utf8
  import Text
  import Format

  datatype Service = Service(base: string, token: Option<string> := None, options: Client.Options := Client.DefaultOptions)
  {
    // "https://example.com/api/" and "https://example.com/api" are the same service, "/notes" and "notes" the same path.
    // There is always a '/' in between: a path cannot become a part of the host.
    function Url(path: string): string {
      if path == "" || path[0] == '?' then base + path
      else (if |base| > 0 && base[|base| - 1] == '/' then base[..|base| - 1] else base)
           + (if path[0] == '/' then "" else "/") + path
    }

    function Headers(): Message.Headers {
      [("Accept", "application/json")]
      + if token.Some? then [("Authorization", "Bearer " + token.value)] else []
    }
  }

  datatype Error =
    | NoAnswer(error: Client.Error)
    // The answer has another status than 200 to 299. `message` and `problems` are from the problem details
    // (RFC 9457) in it, if any.
    | Refused(status: nat, message: string, problems: seq<string>)
    // The answer is not the JSON that was expected.
    | WrongAnswer(status: nat, reason: string)

  // A request without a body, for a JSON answer.
  method Ask<T>(service: Service, verb: Method, path: string, answer: S.Schema<T>) returns (r: Result<T, Error>) {
    var response :- Exchange(service, verb, path, [], []);
    r := ReadAnswer(response, answer);
  }

  // A request with a JSON body, for a JSON answer.
  method AskWith<A, T>(service: Service, verb: Method, path: string, schema: S.Schema<A>, body: A, answer: S.Schema<T>)
    returns (r: Result<T, Error>)
  {
    var response :- Exchange(
      service, verb, path, [("Content-Type", "application/json")], Utf8.Encode(S.ToText(schema, body)));
    r := ReadAnswer(response, answer);
  }

  // A request with a form, which can have files, for a JSON answer. `boundary`: see Forms.Write.
  method AskWithForm<T>(service: Service, verb: Method, path: string, parts: seq<Forms.Part>, boundary: string, answer: S.Schema<T>)
    returns (r: Result<T, Error>)
  {
    var response :- Exchange(
      service, verb, path, [("Content-Type", Forms.ContentTypeOf(boundary))], Forms.Write(parts, boundary));
    r := ReadAnswer(response, answer);
  }

  // A request without a body, for an answer that is not JSON or does not matter.
  method Tell(service: Service, verb: Method, path: string) returns (r: Result<Response, Error>) {
    r := Exchange(service, verb, path, [], []);
  }

  method Exchange(service: Service, verb: Method, path: string, headers: Headers, body: seq<uint8>)
    returns (r: Result<Response, Error>)
    ensures r.Success? ==> 200 <= r.value.status < 300
  {
    var sent := Client.Send(verb, service.Url(path), service.Headers() + headers, body, service.options);
    return match sent
      case Failure(error) => Failure(NoAnswer(error))
      case Success(response) =>
        if 200 <= response.status < 300 then Success(response) else Failure(RefusalOf(response));
  }

  function ReadAnswer<T>(response: Response, schema: S.Schema<T>): Result<T, Error> {
    match response.BodyText()
    case Failure(_) => Failure(WrongAnswer(response.status, "it is not text"))
    case Success(text) =>
      match S.OfText(schema, text)
      case Success(value) => Success(value)
      case Failure(error) => Failure(WrongAnswer(response.status, S.DescribeReadError(error)))
  } by method {
    // The same from the bytes, without making the text or the tree of JSON: see Schema.OfBytes.
    match S.OfBytes(schema, response.body) {
      case Success(value) => return Success(value);
      case Failure(NotText(_)) => return Failure(WrongAnswer(response.status, "it is not text"));
      case Failure(NotValue(error)) => return Failure(WrongAnswer(response.status, S.DescribeReadError(error)));
    }
  }

  function Member(json: Json.Json, name: string): Option<Json.Json> {
    if json.Object? then Json.Get(json.fields, name) else None
  }

  function TextOf(json: Json.Json, name: string): string {
    match Member(json, name)
    case Some(String(text)) => text
    case _ => ""
  }

  // {"in": "query", "name": "limit", "message": "must be at most 100"} as "limit must be at most 100".
  function ProblemText(json: Json.Json): string {
    var name := TextOf(json, "name");
    var place := if name != "" then name else TextOf(json, "pointer");
    (if place == "" then "" else place + " ") + TextOf(json, "message")
  }

  function RefusalOf(response: Response): Error {
    match response.BodyText()
    case Failure(_) => Refused(response.status, "", [])
    case Success(text) =>
      match Json.Parse(text)
      case Failure(_) => Refused(response.status, "", [])
      case Success(json) =>
        var problems := match Member(json, "errors")
          case Some(Array(items)) => seq(|items|, i requires 0 <= i < |items| => ProblemText(items[i]))
          case _ => [];
        Refused(response.status, TextOf(json, "detail"), problems)
  }

  function Describe(error: Error): string {
    match error
    case NoAnswer(InvalidUrl(url)) => "not a usable address: " + url
    case NoAnswer(ConnectionFailed(message)) => "no connection: " + message
    case NoAnswer(TlsFailed(message)) => "no secure connection: " + message
    case NoAnswer(Timeout) => "no answer in time"
    case NoAnswer(TooLarge(_)) => "the answer is too large"
    case NoAnswer(Other(message)) => message
    case Refused(status, message, problems) =>
      (if message == "" then "the server answered with status " + Format.Nat(status) else message)
      + (if problems == [] then "" else " " + Text.Join(problems, "; "))
    case WrongAnswer(_, reason) => "the server's answer was not the expected one: " + reason
  }
}
