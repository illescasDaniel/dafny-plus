// http-get: a minimal HTTP client.
//   http-get [-X METHOD] [-d BODY] [-H 'Name: value'] URL
// Prints the response body on standard output and the status on standard error.
// Exit code: 0 for a 2xx status, 1 for any other status, 2 when no response was received or it
// could not be written, 64 for wrong usage.
module HttpGet {
  import opened Plus.Http.Message
  import Plus.Http.Client
  import Plus.Console
  import Plus.Env
  import Plus.Text
  import Plus.Utf8
  import Std.Strings
  import opened Std.Wrappers

  datatype Call = Call(verb: Option<Method>, url: string, headers: Headers, body: Option<string>)

  // "Name: value" -> (Name, value)
  function ParseHeader(text: string): Option<(string, string)> {
    match Text.IndexOf(text, ':')
    case None => None
    case Some(i) => if i == 0 then None else Some((Text.Trim(text[..i]), Text.Trim(text[i + 1..])))
  }

  // Reads the command line. The URL is the one argument that is not an option.
  function ParseArguments(arguments: seq<string>, call: Call := Call(None, "", [], None)): Option<Call>
    decreases |arguments|
  {
    if |arguments| == 0 then (if call.url == "" then None else Some(call))
    else if arguments[0] == "-X" && |arguments| >= 2 then
      ParseArguments(arguments[2..], call.(verb := Some(ParseMethod(arguments[1]))))
    else if arguments[0] == "-d" && |arguments| >= 2 then
      ParseArguments(arguments[2..], call.(body := Some(arguments[1])))
    else if arguments[0] == "-H" && |arguments| >= 2 then
      match ParseHeader(arguments[1])
      case None => None
      case Some(header) => ParseArguments(arguments[2..], call.(headers := call.headers + [header]))
    else if Text.StartsWith(arguments[0], "-") || call.url != "" then None
    else ParseArguments(arguments[1..], call.(url := arguments[0]))
  }

  function Describe(error: Client.Error): string {
    match error
    case InvalidUrl(url) => "not an http or https URL: " + url
    case ConnectionFailed(message) => "connection failed: " + message
    case TlsFailed(message) => "TLS failed: " + message
    case Timeout => "timed out"
    case TooLarge(limit) => "the answer is larger than " + Strings.OfNat(limit) + " bytes"
    case Other(message) => message
  }

  method Main() {
    var arguments := Env.Args();
    var parsed := ParseArguments(arguments);
    if parsed.None? {
      var _ := Console.WriteErrorLine("usage: http-get [-X METHOD] [-d BODY] [-H 'Name: value'] URL");
      Env.Exit(64);
    }
    var call := parsed.value;
    var verb := call.verb.GetOr(if call.body.Some? then POST else GET);
    var result := Client.Send(verb, call.url, call.headers, Utf8.Encode(call.body.GetOr("")));
    if result.Failure? {
      var _ := Console.WriteErrorLine("http-get: " + Describe(result.error));
      Env.Exit(2);
    }
    var response := result.value;
    var _ := Console.WriteErrorLine(Strings.OfNat(response.status));
    var written := Console.WriteBytes(response.body);
    if written.Failure? {
      var _ := Console.WriteErrorLine("http-get: cannot write to standard output");
      Env.Exit(2);
    }
    if !response.IsSuccess() {
      Env.Exit(1);
    }
  }
}
