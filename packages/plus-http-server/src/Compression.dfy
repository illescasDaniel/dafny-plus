// Plus.Http.Compression: smaller responses for clients that understand them, and requests that come compressed.
//
//   var app := new Compression.Compressed(new Compression.Decompressed(api, 10 * 1024 * 1024));
module Plus.Http.Compression {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Server
  import Handling
  import Compress
  import Text

  // The name of a format in HTTP.
  function Coding(format: Compress.Format): string {
    match format case Gzip => "gzip" case Zlib => "deflate" case Brotli => "br"
  }

  function FormatOf(coding: string): Option<Compress.Format> {
    match Text.ToLowerAscii(coding)
    case "gzip" => Some(Compress.Gzip)
    case "x-gzip" => Some(Compress.Gzip)
    case "deflate" => Some(Compress.Zlib)
    case "br" => Some(Compress.Brotli)
    case _ => None
  }

  // ---------------------------------------------------------------- what the client likes

  // "0.75" is 750. What is no such number is 0.
  function Quality(text: string): (q: nat)
    ensures q <= 1000
  {
    if |text| == 0 || |text| > 5 || text[0] !in "01" || (|text| > 1 && text[1] != '.') then 0
    else if text[0] == '1' then 1000
    else Digit(text, 2) * 100 + Digit(text, 3) * 10 + Digit(text, 4)
  }

  function Digit(text: string, i: nat): (d: nat)
    ensures d <= 9
  {
    if i < |text| && '0' <= text[i] <= '9' then (text[i] - '0') as nat else 0
  }

  // How much the client likes a coding, from 0 (not at all) to 1000. `header` is its Accept-Encoding:
  // "gzip, br;q=0.8, *;q=0".
  function Liking(header: string, coding: string): (q: nat)
    ensures q <= 1000
  {
    var parts := Text.Split(header, ',');
    match LikingOf(parts, coding)
    case Some(q) => q
    case None => LikingOf(parts, "*").GetOr(0)
  }

  // The first q among the parameters.
  function WeightIn(pieces: seq<string>): (q: nat)
    ensures q <= 1000
  {
    if |pieces| == 0 then 1000
    else
      var weight := Text.Trim(pieces[0]);
      if |weight| >= 2 && weight[0] in "qQ" && weight[1] == '=' then
        if |weight| > 2 then Quality(weight[2..]) else 1000
      else WeightIn(pieces[1..])
  }

  // "gzip;q=0.5", when it is about this coding.
  function LikingIn(part: string, coding: string): (r: Option<nat>)
    ensures r.Some? ==> r.value <= 1000
  {
    var pieces := Text.Split(part, ';');
    if !Text.EqualsIgnoreAsciiCase(Text.Trim(pieces[0]), coding) then None
    else Some(WeightIn(pieces[1..]))
  }

  function LikingOf(parts: seq<string>, coding: string): (r: Option<nat>)
    ensures r.Some? ==> r.value <= 1000
  {
    if |parts| == 0 then None
    else
      match LikingIn(parts[0], coding)
      case Some(q) => Some(q)
      case None => LikingOf(parts[1..], coding)
  } by method {
    for i := 0 to |parts|
      invariant LikingOf(parts, coding) == LikingOf(parts[i..], coding)
    {
      assert parts[i..][0] == parts[i] && parts[i..][1..] == parts[i + 1..];
      var q := LikingIn(parts[i], coding);
      if q.Some? { return q; }
    }
    return None;
  }

  // The best of what the client takes; the smaller one when it does not care.
  function Choice(acceptEncoding: Option<string>): Option<Compress.Format> {
    match acceptEncoding
    case None => None
    case Some(header) =>
      var br, gzip := Liking(header, "br"), Liking(header, "gzip");
      if br == 0 && gzip == 0 then None else if br >= gzip then Some(Compress.Brotli) else Some(Compress.Gzip)
  }

  // Never something that the client refuses.
  lemma ChoiceIsLiked(header: string)
    ensures var choice := Choice(Some(header)); choice.Some? ==> Liking(header, Coding(choice.value)) > 0
  {}

  // ---------------------------------------------------------------- what is worth it

  // Pictures, films and archives are compressed already.
  predicate IsText(contentType: string) {
    var kind := Text.ToLowerAscii(Text.Trim(Text.Split(contentType, ';')[0]));
    "text/" <= kind || Text.EndsWith(kind, "json") || Text.EndsWith(kind, "xml") || Text.EndsWith(kind, "javascript")
    || kind in ["application/wasm", "application/x-ndjson", "font/ttf", "font/otf"]
  }

  predicate IsWorthIt(response: Response, leastBytes: nat) {
    && |response.body| >= leastBytes && response.status !in [204, 206, 304]
    && response.Header("Content-Encoding").None? && response.Header("Content-Range").None?
    && IsText(response.Header("Content-Type").GetOr(""))
    && !Text.Contains(Text.ToLowerAscii(HeaderList(response.headers, "Cache-Control").GetOr("")), "no-transform")
  }

  // The same content in another form. Caches keep the forms apart, by Vary; an ETag is for the content, not for the
  // bytes, so it becomes a weak one.
  function InForm(response: Response, format: Compress.Format, body: seq<uint8>): Response {
    var changed := WithVary(response).WithHeader("Content-Encoding", Coding(format)).(body := body);
    match response.Header("ETag")
    case Some(tag) => if "W/" <= tag then changed else changed.WithHeader("ETag", "W/" + tag)
    case None => changed
  }

  function WithVary(response: Response): Response {
    response.WithHeader("Vary", Text.Join(HeaderValues(response.headers, "Vary") + ["Accept-Encoding"], ", "))
  }

  // Compresses the text among the responses, from 1 KiB on. A page that shows a secret next to something that a
  // stranger chose (a search term, for example) should not be compressed: its size tells about the secret. Give it
  // "Cache-Control: no-transform".
  class Compressed extends Server.Handler {
    const next: Handling.Handler
    const leastBytes: nat
    constructor (next: Handling.Handler, leastBytes: nat := 1024) {
      this.next, this.leastBytes := next, leastBytes;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      response := next.Handle(request);
      if !IsWorthIt(response, leastBytes) { return; }
      var choice := Choice(HeaderList(request.headers, "Accept-Encoding"));
      if choice.None? { return WithVary(response); }
      // The best Brotli takes longer than sending the bytes.
      var body := Compress.Compress(response.body, choice.value, Compress.Fast);
      response := if |body| < |response.body| then InForm(response, choice.value, body) else WithVary(response);
    }
  }

  // Unpacks requests with a Content-Encoding for the handler. The limit is for the body that comes out: a small one can
  // hide a very large one.
  class Decompressed extends Server.Handler {
    const next: Handling.Handler
    const maxBodyBytes: nat
    constructor (next: Handling.Handler, maxBodyBytes: nat) {
      this.next, this.maxBodyBytes := next, maxBodyBytes;
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var coding := Text.Trim(HeaderList(request.headers, "Content-Encoding").GetOr("identity"));
      if coding == "" || Text.EqualsIgnoreAsciiCase(coding, "identity") {
        response := next.Handle(request);
        return;
      }
      var format := FormatOf(coding);
      if format.None? {
        return TextResponse(415, "This Content-Encoding is not known here\n").WithHeader("Accept-Encoding", "gzip, deflate, br");
      }
      var body := Compress.Decompress(request.body, format.value, maxBodyBytes);
      if body.Failure? {
        return if body.error.TooLarge? then TextResponse(413, "Payload Too Large\n")
               else BadRequestResponse("the body is not what its Content-Encoding says");
      }
      var headers := RemoveHeader(RemoveHeader(request.headers, "Content-Encoding"), "Content-Length");
      response := next.Handle(request.(headers := headers, body := body.value));
    }
  }
}
