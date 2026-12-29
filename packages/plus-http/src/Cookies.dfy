// Plus.Http.Cookies: reads and makes cookies. Pure and verified.
//
//   request:   CookieValue(request, "theme")                              Some("dark")
//   response:  SetCookie(response, Cookie("theme", "dark").For(3600))     one more Set-Cookie header
//
// Names and values can be any text: they are percent-encoded, so no value can end its cookie or its header
// (lemma TextIsPlain), and what was set is what is read (lemma ReadsBack).
module Plus.Http.Cookies {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Format
  import Text
  import Url
  import Utf8

  // When a browser sends the cookie with requests that a page of another site causes.
  datatype SameSite =
    // Never.
    | Strict
    // Only when the user follows a link to this site.
    | Lax
    // Always. Browsers take only a Secure one, so ToText says that, whatever `secure` is.
    | Always

  // The defaults are the careful ones: until the browser is closed, for this host only, over HTTPS only (browsers
  // take localhost for safe, except Safari), and out of reach of the scripts of a page.
  datatype Cookie = Cookie(
    name: string,
    value: string,
    maxAgeSeconds: Option<nat> := None,   // None: until the browser is closed; Some(0): forget it now
    path: string := "/",
    domain: Option<string> := None,       // Some("example.com"): its subdomains get it too
    secure: bool := true,
    httpOnly: bool := true,
    sameSite: SameSite := Lax)
  {
    function For(seconds: nat): Cookie { this.(maxAgeSeconds := Some(seconds)) }
  }

  // ---------------------------------------------------------------- setting

  predicate EndsAttribute(c: char) { c == ';' || c == ',' || c < ' ' || c >= '\U{7f}' }

  // The path and the domain are part of the program, not of its data. What would end them is left out.
  function Attribute(text: string): (r: string)
    ensures forall c <- r :: !EndsAttribute(c)
  {
    if |text| == 0 then "" else (if EndsAttribute(text[0]) then "" else [text[0]]) + Attribute(text[1..])
  }

  // The value of a Set-Cookie header.
  function ToText(cookie: Cookie): string {
    Pair(cookie.name, cookie.value) + "; Path=" + Attribute(cookie.path)
    + (match cookie.domain case Some(domain) => "; Domain=" + Attribute(domain) case None => "")
    + (match cookie.maxAgeSeconds case Some(seconds) => "; Max-Age=" + Format.Nat(seconds) case None => "")
    + (if cookie.secure || cookie.sameSite.Always? then "; Secure" else "") + (if cookie.httpOnly then "; HttpOnly" else "")
    + (match cookie.sameSite case Strict => "; SameSite=Strict" case Lax => "; SameSite=Lax" case Always => "; SameSite=None")
  }

  function Pair(name: string, value: string): string { Url.PercentEncode(name) + "=" + Url.PercentEncode(value) }

  function SetCookie(response: Response, cookie: Cookie): (r: Response)
    ensures r.status == response.status && r.body == response.body
  {
    response.AddHeader("Set-Cookie", ToText(cookie))
  }

  // Makes the browser forget a cookie. Name, path and domain must be those that it was set with.
  function ForgetCookie(response: Response, cookie: Cookie): (r: Response)
    ensures r.status == response.status && r.body == response.body
  {
    SetCookie(response, cookie.(value := "", maxAgeSeconds := Some(0)))
  }

  // ---------------------------------------------------------------- reading

  // Some programs put a value in quotes; they are not part of it.
  function Unquoted(value: string): string {
    if |value| >= 2 && value[0] == '"' && value[|value| - 1] == '"' then value[1..|value| - 1] else value
  }

  // Cookies of other programs may have a '%' that is no escape: then the text is as it was sent.
  function Decoded(text: string): string { Url.PercentDecode(text).GetOr(text) }

  // The name of a cookie, from what was sent. Only the exact encoding of a name stands for it: otherwise
  // "__Host%2Dsession", which any neighbour may set, would count as "__Host-session", which none can.
  function NameOf(sent: string): string {
    var name := Decoded(sent);
    if Url.PercentEncode(name) == sent then name else sent
  }

  // "a=1" as ("a", "1"). A part without '=' is no cookie.
  function OfPart(part: string): seq<(string, string)> {
    match Text.IndexOf(part, '=')
    case None => []
    case Some(i) => [(NameOf(Text.Trim(part[..i])), Decoded(Unquoted(Text.Trim(part[i + 1..]))))]
  }

  function OfParts(parts: seq<string>): seq<(string, string)> {
    if |parts| == 0 then [] else OfPart(parts[0]) + OfParts(parts[1..])
  } by method {
    var cookies: seq<(string, string)> := [];
    for i := 0 to |parts|
      invariant OfParts(parts) == cookies + OfParts(parts[i..])
    {
      assert parts[i..][0] == parts[i] && parts[i..][1..] == parts[i + 1..];
      cookies := cookies + OfPart(parts[i]);
    }
    assert parts[|parts|..] == [] && cookies + [] == cookies;
    return cookies;
  }

  // The cookies in the value of a Cookie header, in order.
  function OfText(header: string): seq<(string, string)> { OfParts(Text.Split(header, ';')) }

  function OfTexts(headers: seq<string>): seq<(string, string)> {
    if |headers| == 0 then [] else OfText(headers[0]) + OfTexts(headers[1..])
  }

  // All cookies of a request.
  function All(request: Request): seq<(string, string)> { OfTexts(HeaderValues(request.headers, "Cookie")) }

  // The value of the first cookie with this name: browsers send those with the longest path first.
  function CookieValue(request: Request, name: string): Option<string> { Url.Parameter(All(request), name) }

  // ---------------------------------------------------------------- for clients

  // The cookies that a client has from a server, exactly as they came: it has to send them back like that.
  // The attribute with this name, in the attributes of a Set-Cookie header. The last one counts.
  function AttributeOf(parts: seq<string>, name: string): Option<string> {
    if |parts| == 0 then None
    else
      match AttributeOf(parts[1..], name)
      case Some(value) => Some(value)
      case None =>
        var i :- Text.IndexOf(parts[0], '=');
        if Text.EqualsIgnoreAsciiCase(Text.Trim(parts[0][..i]), name) then Some(Text.Trim(parts[0][i + 1..])) else None
  }

  // Whether these attributes forget the cookie: a Max-Age of nothing or less; without one, a date in 1970, which is what
  // programs write for that. Any other date is not looked at.
  predicate IsOver(attributes: seq<string>) {
    match AttributeOf(attributes, "max-age")
    case Some(age) => age != "" && (age[0] == '-' || forall c <- age :: c == '0')
    case None => match AttributeOf(attributes, "expires") case Some(date) => Text.Contains(date, "1970") case None => false
  }

  datatype Jar = Jar(cookies: seq<(string, string)> := [])
  {
    // The header for the next request.
    function Header(): (string, string) {
      ("Cookie", Text.Join(seq(|cookies|, i requires 0 <= i < |cookies| => cookies[i].0 + "=" + cookies[i].1), "; "))
    }

    // What the cookie with this name says, if there is one.
    function Value(name: string): Option<string> { Url.Parameter(OfText(Header().1), name) }

    function Without(name: string, i: nat := 0): (r: Jar)
      requires i <= |cookies|
      decreases |cookies| - i
    {
      if i == |cookies| then Jar([])
      else Jar((if cookies[i].0 == name then [] else [cookies[i]]) + Without(name, i + 1).cookies)
    }

    // With what one Set-Cookie header says.
    function With(header: string): Jar {
      var parts := Text.Split(header, ';');
      match Text.IndexOf(parts[0], '=')
      case None => this
      case Some(i) =>
        var name := Text.Trim(parts[0][..i]);
        var others := Without(name);
        if IsOver(parts[1..]) then others
        else Jar(others.cookies + [(name, Text.Trim(parts[0][i + 1..]))])
    }

    function WithAll(headers: seq<string>): Jar
      decreases |headers|
    {
      if |headers| == 0 then this else With(headers[0]).WithAll(headers[1..])
    }

    // With what this response sets. Knows nothing of paths, domains and times, except how a server forgets a
    // cookie (IsOver): enough for one server.
    function After(response: Response): Jar { WithAll(HeaderValues(response.headers, "Set-Cookie")) }
  }

  // The Cookie header with these cookies, which the program itself has chosen. For those of a server, see Jar.
  function CookieHeader(cookies: seq<(string, string)>): (string, string) {
    ("Cookie", Text.Join(seq(|cookies|, i requires 0 <= i < |cookies| => Pair(cookies[i].0, cookies[i].1)), "; "))
  }

  // ---------------------------------------------------------------- lemmas

  // Characters that mean nothing in a header, a cookie or its attributes.
  predicate IsPlain(c: char) {
    'A' <= c <= 'Z' || 'a' <= c <= 'z' || '0' <= c <= '9' || c in "-._~%"
  }

  // However odd the name and the value are, the pair is one name, one '=' and one value.
  lemma TextIsPlain(text: string)
    ensures forall c <- Url.PercentEncode(text) :: IsPlain(c)
  {
    BytesArePlain(Utf8.Encode(text));
  }

  lemma BytesArePlain(bytes: seq<uint8>)
    ensures forall c <- Url.EncodeBytes(bytes) :: IsPlain(c)
  {
    if |bytes| > 0 {
      BytesArePlain(bytes[1..]);
    }
  }

  // A cookie that was set is read as the name and the value that it was set with.
  lemma ReadsBack(name: string, value: string)
    ensures OfText(Pair(name, value)) == [(name, value)]
  {
    var pair := Pair(name, value);
    forall c <- pair ensures c != ';' {
      TextIsPlain(name);
      TextIsPlain(value);
    }
    Text.SplitWithoutSeparator(pair, Text.IsChar(';'));
    PairIsPart(name, value);
    assert [pair][1..] == [];
    assert OfParts([]) == [];
  }

  lemma PairIsPart(name: string, value: string)
    ensures OfPart(Pair(name, value)) == [(name, value)]
  {
    var first, second := Url.PercentEncode(name), Url.PercentEncode(value);
    var pair := (first + ['=']) + second;
    TextIsPlain(name);
    TextIsPlain(value);
    Url.CutAt(first, '=', second);
    assert '=' !in first;
    assert pair[..|first|] == first && pair[|first| + 1..] == second;
    Text.IndexOfUnique(pair, '=', |first|);
    assert Pair(name, value) == pair;
    TrimOfPlain(first);
    TrimOfPlain(second);
    Url.PercentDecodeEncode(name);
    Url.PercentDecodeEncode(value);
  }

  lemma TrimOfPlain(text: string)
    requires forall c <- text :: IsPlain(c)
    ensures Text.Trim(text) == text && Unquoted(text) == text
  {
    if |text| > 0 {
      assert IsPlain(text[0]) && IsPlain(text[|text| - 1]);
    }
    Text.TrimStartIsIdentity(text);
    Text.TrimEndIsIdentity(text);
  }
}
