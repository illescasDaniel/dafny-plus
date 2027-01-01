// Plus.Url: whole URLs, percent-encoding, query strings and path segments (RFC 3986).
// Pure and verified.
module Plus.Url {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Parse
  import Text
  import Utf8

  datatype Error =
    // A '%' that is not followed by two hexadecimal digits.
    | InvalidEscape
    // The decoded bytes are not UTF-8 text.
    | InvalidText
    // The rest is about whole URLs (ParseUrl).
    // A character that must be escaped in a URL: spaces, quotes, anything that is not ASCII, ...
    | InvalidCharacter(position: nat)
    // No "scheme://" at the start.
    | InvalidScheme
    | InvalidHost
    // Not a number, or above 65535.
    | InvalidPort

  // ---------------------------------------------------------------- hexadecimal

  function HexDigit(n: nat): char
    requires n < 16
  {
    if n < 10 then ('0' as int + n) as char else ('A' as int + n - 10) as char
  }

  function HexValue(c: char): (r: Option<nat>)
    ensures r.Some? ==> r.value < 16
  {
    if '0' <= c <= '9' then Some(c as int - '0' as int)
    else if 'A' <= c <= 'F' then Some(c as int - 'A' as int + 10)
    else if 'a' <= c <= 'f' then Some(c as int - 'a' as int + 10)
    else None
  }

  // ---------------------------------------------------------------- percent-encoding

  // The bytes that are never escaped: A-Z a-z 0-9 - . _ ~
  predicate IsUnreserved(b: uint8) {
    var c := b as char;
    'A' <= c <= 'Z' || 'a' <= c <= 'z' || '0' <= c <= '9' || c == '-' || c == '.' || c == '_' || c == '~'
  }

  function EncodeByte(b: uint8): (r: string)
    ensures |r| == 1 || |r| == 3
  {
    if IsUnreserved(b) then [b as char] else ['%', HexDigit(b as nat / 16), HexDigit(b as nat % 16)]
  }

  function EncodeBytes(bytes: seq<uint8>): (r: string) {
    if |bytes| == 0 then "" else EncodeByte(bytes[0]) + EncodeBytes(bytes[1..])
  } by method {
    var n := Size(bytes);
    var text := new Buffer<char>();
    assert bytes[0..] == bytes;
    for i: uint32 := 0 to n
      invariant text.Valid() && fresh(text.Own())
      invariant EncodeBytes(bytes) == text.all + EncodeBytes(bytes[i..])
    {
      var b := bytes[i];
      ghost var before := text.all;
      assert bytes[i..][1..] == bytes[i + 1..];
      if IsUnreserved(b) {
        text.Put(b as char);
      } else {
        text.Put('%');
        text.Put(SmallHexDigit(b / 16));
        text.Put(SmallHexDigit(b % 16));
      }
      assert text.all == before + EncodeByte(b);
    }
    r := text.Contents();
  }

  // HexDigit, for a machine integer.
  function SmallHexDigit(n: uint8): (c: char)
    requires n < 16
    ensures c == HexDigit(n as nat)
  {
    if n < 10 then (n + 48) as char else (n + 55) as char
  }

  // Whether every '%' is followed by two hexadecimal digits.
  predicate HasGoodEscapes(s: string) {
    forall i | 0 <= i < |s| && s[i] == '%' ::
      i + 2 < |s| && HexValue(s[i + 1]).Some? && HexValue(s[i + 2]).Some?
  }

  // Undoes percent-encoding. Characters that are not escaped stand for their UTF-8 bytes, so text
  // that was never encoded passes through.
  function DecodeBytes(s: string): Result<seq<uint8>, Error>
    decreases |s|
  {
    if |s| == 0 then Success([])
    else if s[0] == '%' then
      if |s| >= 3 && HexValue(s[1]).Some? && HexValue(s[2]).Some? then
        var rest :- DecodeBytes(s[3..]);
        Success([(HexValue(s[1]).value * 16 + HexValue(s[2]).value) as uint8] + rest)
      else
        Failure(InvalidEscape)
    else
      var rest :- DecodeBytes(s[1..]);
      Success(Utf8.EncodeChar(s[0]) + rest)
  } by method {
    var n := Size(s);
    var bytes := new Buffer<uint8>();
    var i: uint32 := 0;
    AfterNothing(DecodeBytes(s));
    assert s[0..] == s;
    while i < n
      invariant i <= n && bytes.Valid() && fresh(bytes.Own())
      invariant DecodeBytes(s) == After(bytes.all, DecodeBytes(s[i..]))
      decreases n - i
    {
      ghost var left, before := s[i..], bytes.all;
      var c := s[i];
      if c == '%' {
        if n - i < 3 { return Failure(InvalidEscape); }
        var high, low := HexValue(s[i + 1]), HexValue(s[i + 2]);
        if high.None? || low.None? { return Failure(InvalidEscape); }
        assert left[3..] == s[i + 3..];
        bytes.Put((high.value * 16 + low.value) as uint8);
        i := i + 3;
      } else {
        assert left[1..] == s[i + 1..];
        if c < '\U{80}' { bytes.Put(c as uint8); } else { bytes.PutAll(Utf8.EncodeChar(c)); }
        assert bytes.all == before + Utf8.EncodeChar(c);
        i := i + 1;
      }
      ghost var some := bytes.all[|before|..];
      assert bytes.all == before + some;
      AfterTwice(before, some, DecodeBytes(s[i..]));
      assert DecodeBytes(left) == After(some, DecodeBytes(s[i..]));
    }
    assert bytes.all + [] == bytes.all;
    var all := bytes.Contents();
    return Success(all);
  }

  // A result with `first` before it.
  ghost function After<T>(first: seq<T>, r: Result<seq<T>, Error>): Result<seq<T>, Error> {
    match r
    case Success(rest) => Success(first + rest)
    case Failure(error) => Failure(error)
  }

  lemma AfterNothing<T>(r: Result<seq<T>, Error>)
    ensures After([], r) == r
  {
    if r.Success? { assert [] + r.value == r.value; }
  }

  lemma AfterTwice<T>(a: seq<T>, b: seq<T>, r: Result<seq<T>, Error>)
    ensures After(a, After(b, r)) == After(a + b, r)
  {
    if r.Success? { assert a + (b + r.value) == (a + b) + r.value; }
  }

  // Escapes everything except unreserved characters: PercentEncode("a b/ñ") == "a%20b%2F%C3%B1".
  function PercentEncode(s: string): string {
    EncodeBytes(Utf8.Encode(s))
  } by method {
    if Text.SkipWhile(s, 0, IsPlainChar) == |s| {
      EncodePlain(s);
      return s;
    }
    return EncodeBytes(Utf8.Encode(s));
  }

  // A whole URL or path, as it can stand in a header: characters that no URL has, such as spaces, line breaks and letters
  // with accents, are escaped. The rest stays, with the escapes that are there already.
  function EscapeForeign(url: string): string {
    if forall c <- url :: IsUrlCharacter(c) then url
    else Text.Join(seq(|url|, i requires 0 <= i < |url| => if IsUrlCharacter(url[i]) then [url[i]] else PercentEncode([url[i]])), "")
  }

  predicate IsUrlCharacter(c: char) { (' ' < c <= 'z' && c != '"' && c != '<' && c != '>' && c != '\\' && c != '^' && c != '`') || c == '~' }

  predicate IsPlainChar(c: char) {
    'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' || c == '.' || c == '_' || c == '~'
  }

  // Text without anything to escape stays as it is.
  lemma EncodePlain(s: string)
    requires forall c <- s :: IsPlainChar(c)
    ensures EncodeBytes(Utf8.Encode(s)) == s
  {
    if |s| > 0 {
      assert s[0] in s;
      assert Utf8.Encode(s) == Utf8.EncodeChar(s[0]) + Utf8.Encode(s[1..]) by { Utf8.EncodeFirst(s, 0); assert s[0..] == s; }
      assert Utf8.EncodeChar(s[0]) == [s[0] as uint8];
      assert Utf8.Encode(s)[1..] == Utf8.Encode(s[1..]);
      assert IsUnreserved(s[0] as uint8);
      EncodePlain(s[1..]);
      assert [s[0]] + s[1..] == s;
    }
  }

  // PercentDecode("a%20b") == Success("a b").
  function PercentDecode(s: string): Result<string, Error> {
    var bytes :- DecodeBytes(s);
    match Utf8.Decode(bytes)
    case Success(text) => Success(text)
    case Failure(_) => Failure(InvalidText)
  } by method {
    if Text.SkipWhile(s, 0, IsNotPercent) == |s| {
      DecodePlain(s);
      Utf8.DecodeEncode(s);
      return Success(s);
    }
    var bytes := DecodeBytes(s);
    if bytes.Failure? { return Failure(bytes.error); }
    var text := Utf8.Decode(bytes.value);
    return if text.Success? then Success(text.value) else Failure(InvalidText);
  }

  predicate IsNotPercent(c: char) { c != '%' }

  // Text without escapes stands for itself.
  lemma DecodePlain(s: string)
    requires '%' !in s
    ensures DecodeBytes(s) == Success(Utf8.Encode(s))
  {
    if |s| > 0 {
      assert Utf8.Encode(s) == Utf8.EncodeChar(s[0]) + Utf8.Encode(s[1..]) by { Utf8.EncodeFirst(s, 0); assert s[0..] == s; }
      DecodePlain(s[1..]);
    }
  }

  // ---------------------------------------------------------------- paths

  function DecodeAll(parts: seq<string>): (r: Result<seq<string>, Error>)
    ensures r.Success? ==> |r.value| == |parts|
  {
    if |parts| == 0 then Success([])
    else
      var first :- PercentDecode(parts[0]);
      var rest :- DecodeAll(parts[1..]);
      Success([first] + rest)
  } by method {
    var done := new Buffer<string>();
    AfterNothing(DecodeAll(parts));
    assert parts[0..] == parts;
    for i := 0 to |parts|
      invariant done.Valid() && fresh(done.Own())
      invariant DecodeAll(parts) == After(done.all, DecodeAll(parts[i..]))
    {
      assert parts[i..][1..] == parts[i + 1..];
      var first := PercentDecode(parts[i]);
      if first.Failure? { return Failure(first.error); }
      AfterTwice(done.all, [first.value], DecodeAll(parts[i + 1..]));
      done.Put(first.value);
    }
    assert done.all + [] == done.all;
    var all := done.Contents();
    return Success(all);
  }

  // The decoded, non-empty segments of a path: PathSegments("/users//a%20b/") == Success(["users", "a b"]).
  // A segment may contain '/' after decoding ("a%2Fb").
  function PathSegments(path: string): Result<seq<string>, Error> {
    DecodeAll(Text.NonEmpty(Text.Split(path, '/')))
  }

  // The path with these segments: FormatPath(["users", "a/b"]) == "/users/a%2Fb". No text in a segment can
  // add another one. Empty segments are written, but PathSegments skips them.
  function FormatPath(segments: seq<string>): string {
    "/" + Text.Join(EncodeAll(segments), "/")
  }

  function EncodeAll(parts: seq<string>): seq<string> {
    seq(|parts|, i requires 0 <= i < |parts| => PercentEncode(parts[i]))
  }

  // ---------------------------------------------------------------- query strings

  // In a query string '+' stands for a space.
  function PlusToSpace(s: string): (r: string)
    ensures |r| == |s|
  {
    seq(|s|, i requires 0 <= i < |s| => SpaceForPlus(s[i]))
  } by method {
    r := Text.Changed(s, SpaceForPlus);
  }

  function SpaceForPlus(c: char): char { if c == '+' then ' ' else c }

  function DecodeQueryComponent(s: string): Result<string, Error> {
    PercentDecode(PlusToSpace(s))
  }

  // "name=value" -> (name, value); without '=' the value is "".
  function DecodeParameter(text: string): Result<(string, string), Error> {
    match Text.IndexOf(text, '=')
    case None =>
      var name :- DecodeQueryComponent(text);
      Success((name, ""))
    case Some(i) =>
      var name :- DecodeQueryComponent(text[..i]);
      var value :- DecodeQueryComponent(text[i + 1..]);
      Success((name, value))
  }

  function DecodeParameters(parts: seq<string>): Result<seq<(string, string)>, Error> {
    if |parts| == 0 then Success([])
    else
      var first :- DecodeParameter(parts[0]);
      var rest :- DecodeParameters(parts[1..]);
      Success([first] + rest)
  } by method {
    var done := new Buffer<(string, string)>();
    AfterNothing(DecodeParameters(parts));
    assert parts[0..] == parts;
    for i := 0 to |parts|
      invariant done.Valid() && fresh(done.Own())
      invariant DecodeParameters(parts) == After(done.all, DecodeParameters(parts[i..]))
    {
      assert parts[i..][1..] == parts[i + 1..];
      var first := DecodeParameter(parts[i]);
      if first.Failure? { return Failure(first.error); }
      AfterTwice(done.all, [first.value], DecodeParameters(parts[i + 1..]));
      done.Put(first.value);
    }
    assert done.all + [] == done.all;
    var all := done.Contents();
    return Success(all);
  }

  // The parameters of a query string (without the leading '?'), in order, duplicates kept:
  //   ParseQuery("q=a+b&lang=es&flag") == Success([("q", "a b"), ("lang", "es"), ("flag", "")])
  function ParseQuery(query: string): Result<seq<(string, string)>, Error> {
    DecodeParameters(Text.NonEmpty(Text.Split(query, '&')))
  }

  // The value of the first parameter called `name`.
  function Parameter(parameters: seq<(string, string)>, name: string): (r: Option<string>)
    ensures r.Some? ==> (name, r.value) in parameters
    ensures r.None? ==> forall p <- parameters :: p.0 != name
  {
    if |parameters| == 0 then None
    else if parameters[0].0 == name then Some(parameters[0].1)
    else Parameter(parameters[1..], name)
  } by method {
    for i := 0 to |parameters|
      invariant Parameter(parameters, name) == Parameter(parameters[i..], name)
    {
      assert parameters[i..][1..] == parameters[i + 1..];
      if parameters[i].0 == name { return Some(parameters[i].1); }
    }
    return None;
  }

  function FormatParameters(parameters: seq<(string, string)>): seq<string> {
    seq(|parameters|, i requires 0 <= i < |parameters| =>
      PercentEncode(parameters[i].0) + "=" + PercentEncode(parameters[i].1))
  }

  // Writes parameters as a query string: FormatQuery([("q", "a b")]) == "q=a%20b".
  function FormatQuery(parameters: seq<(string, string)>): string {
    Text.Join(FormatParameters(parameters), "&")
  }

  // ---------------------------------------------------------------- whole URLs

  // The parts of an absolute URL, scheme://userInfo@host:port/path?query#fragment, still encoded: use
  // PathSegments, ParseQuery and PercentDecode on them. `path` is "" or starts with '/'.
  datatype Url = Url(
    scheme: string,             // lower case
    userInfo: Option<string>,
    host: string,               // lower case; an IPv6 address keeps its brackets
    port: Option<nat>,
    path: string,
    query: Option<string>,      // without the '?'
    fragment: Option<string>)   // without the '#'
  {
    // What ParseUrl returns, and what FormatUrl can write without changing its meaning.
    predicate Valid() {
      && IsScheme(scheme) && Text.ToLowerAscii(scheme) == scheme
      && (userInfo.Some? ==> AllowedWithout(userInfo.value, "/?#@"))
      && IsHost(host) && Text.ToLowerAscii(host) == host
      && (port.Some? ==> port.value <= 65535)
      && AllowedWithout(path, "?#") && (path == "" || path[0] == '/')
      && (query.Some? ==> AllowedWithout(query.value, "#"))
      && (fragment.Some? ==> AllowedWithout(fragment.value, "#"))
      && EscapesAreGood()
    }

    predicate EscapesAreGood() {
      && (userInfo.Some? ==> HasGoodEscapes(userInfo.value)) && HasGoodEscapes(host) && HasGoodEscapes(path)
      && (query.Some? ==> HasGoodEscapes(query.value)) && (fragment.Some? ==> HasGoodEscapes(fragment.value))
    }
  }

  // The characters that can be in a URL without being escaped (RFC 3986), and '%'.
  predicate IsUrlChar(c: char) {
    '!' <= c <= '~' && c !in "\"<>\\^`{|}"
  }

  predicate AllowedWithout(s: string, excluded: string) {
    forall c <- s :: IsUrlChar(c) && c !in excluded
  }

  predicate IsLetter(c: char) {
    'a' <= c <= 'z' || 'A' <= c <= 'Z'
  }

  predicate IsScheme(s: string) {
    && |s| > 0 && IsLetter(s[0])
    && forall c <- s :: IsLetter(c) || Parse.IsDigit(c) || c == '+' || c == '-' || c == '.'
  }

  // A name or IPv4 address, or an IPv6 address in brackets. Names are not checked further.
  predicate IsHost(s: string) {
    if Text.StartsWith(s, "[") then
      && |s| > 2 && s[|s| - 1] == ']'
      && forall c <- s[1..|s| - 1] :: Parse.IsDigitIn(c, 16) || c == ':' || c == '.'
    else
      |s| > 0 && AllowedWithout(s, "/?#@:[]")
  }

  // What is before and after the first `c`.
  function Cut(s: string, c: char): (r: (string, Option<string>))
    ensures c !in r.0
    ensures s == if r.1.Some? then r.0 + [c] + r.1.value else r.0
  {
    match Text.IndexOf(s, c)
    case None => (s, None)
    case Some(i) => (s[..i], Some(s[i + 1..]))
  }

  // "host", "host:port", "[::1]" or "[::1]:port", in lower case. An empty port counts as none.
  function ParseHostAndPort(s: string): (r: Result<(string, Option<nat>), Error>)
    ensures r.Success? ==> IsHost(r.value.0) && Text.ToLowerAscii(r.value.0) == r.value.0
    ensures r.Success? ==> r.value.1.Some? ==> r.value.1.value <= 65535
  {
    if Text.StartsWith(s, "[") then
      var (address, after) := Cut(s, ']');
      if after.None? then Failure(InvalidHost)
      else if after.value == "" then ParsePort(s, None)
      else if after.value[0] != ':' then Failure(InvalidHost)
      else ParsePort(address + "]", Some(after.value[1..]))
    else
      var (host, port) := Cut(s, ':');
      ParsePort(host, port)
  }

  function ParsePort(host: string, port: Option<string>): (r: Result<(string, Option<nat>), Error>)
    ensures r.Success? ==> IsHost(r.value.0) && Text.ToLowerAscii(r.value.0) == r.value.0
    ensures r.Success? ==> r.value.1.Some? ==> r.value.1.value <= 65535
  {
    if !IsHost(host) then Failure(InvalidHost)
    else
      LowerHost(host);
      if port == None || port == Some("") then Success((Text.ToLowerAscii(host), None))
      else
        match Parse.IntBetween(port.value, 0, 65535)
        case Failure(_) => Failure(InvalidPort)
        case Success(n) =>
          if port.value[0] == '-' then Failure(InvalidPort) else Success((Text.ToLowerAscii(host), Some(n)))
  }

  // Reads an absolute URL that has a host, such as "https://example.com:8443/a%20b?x=1#top".
  // Strict: text that browsers would repair (spaces, backslashes, letters like 'ñ', a '%' that is not an
  // escape) is refused.
  function ParseUrl(s: string): (r: Result<Url, Error>)
    ensures r.Success? ==> r.value.Valid()
  {
    var end := Text.SkipWhile(s, 0, IsUrlChar);
    if end < |s| then Failure(InvalidCharacter(end))
    else
      assert forall c <- s :: IsUrlChar(c);
      var (scheme, rest) := Cut(s, ':');
      if !IsScheme(scheme) || rest.None? || !Text.StartsWith(rest.value, "//") then Failure(InvalidScheme)
      else
        LowerScheme(scheme);
        assert forall c <- rest.value[2..] :: c in rest.value && c in s;
        var url :- ParseAfterScheme(Text.ToLowerAscii(scheme), rest.value[2..]);
        // A second '#' would have to be written %23.
        var hash := if url.fragment.Some? then Text.IndexOf(url.fragment.value, '#') else None;
        if hash.Some? then Failure(InvalidCharacter(|s| - |url.fragment.value| + hash.value))
        else if !url.EscapesAreGood() then Failure(InvalidEscape)
        else Success(url)
  }

  // Valid, except for what ParseUrl checks at the end.
  function ParseAfterScheme(scheme: string, s: string): (r: Result<Url, Error>)
    requires IsScheme(scheme) && Text.ToLowerAscii(scheme) == scheme && forall c <- s :: IsUrlChar(c)
    ensures r.Success? && (r.value.fragment.Some? ==> '#' !in r.value.fragment.value) && r.value.EscapesAreGood()
        ==> r.value.Valid()
    ensures r.Success? && r.value.fragment.Some? ==> |r.value.fragment.value| <= |s|
  {
    var (beforeFragment, fragment) := Cut(s, '#');
    assert forall c <- beforeFragment :: c in s;
    var (beforeQuery, query) := Cut(beforeFragment, '?');
    assert forall c <- beforeQuery :: c in beforeFragment;
    var slash := Text.SkipWhile(beforeQuery, 0, IsNotSlash);
    var authority, path := beforeQuery[..slash], beforeQuery[slash..];
    assert forall c <- authority :: c in beforeQuery && c != '/';
    assert forall c <- path :: c in beforeQuery;
    var (userInfo, host, port) :- ParseAuthority(authority);
    Success(Url(scheme, userInfo, host, port, path, query, fragment))
  }

  function ParseAuthority(s: string): (r: Result<(Option<string>, string, Option<nat>), Error>)
    ensures r.Success? && r.value.0.Some? ==> '@' !in r.value.0.value && forall c <- r.value.0.value :: c in s
    ensures r.Success? ==> IsHost(r.value.1) && Text.ToLowerAscii(r.value.1) == r.value.1
    ensures r.Success? && r.value.2.Some? ==> r.value.2.value <= 65535
  {
    var (first, second) := Cut(s, '@');
    var (userInfo, hostAndPort) := if second.Some? then (Some(first), second.value) else (None, first);
    var (host, port) :- ParseHostAndPort(hostAndPort);
    Success((userInfo, host, port))
  }

  predicate IsNotSlash(c: char) {
    c != '/'
  }

  function FormatAuthority(url: Url): string {
    (if url.userInfo.Some? then url.userInfo.value + "@" else "") + FormatHostAndPort(url.host, url.port)
  }

  function FormatHostAndPort(host: string, port: Option<nat>): string {
    host + (if port.Some? then ":" + Format.Nat(port.value) else "")
  }

  // An optional part and the character that announces it.
  function Suffix(mark: char, part: Option<string>): string {
    if part.Some? then [mark] + part.value else ""
  }

  function FormatUrl(url: Url): string {
    url.scheme + ":" + "//" + FormatAuthority(url) + url.path
    + Suffix('?', url.query) + Suffix('#', url.fragment)
  }

  // ---------------------------------------------------------------- links

  // Where `reference`, such as the href of a link or a Location header, leads from `base` (RFC 3986, section 5.2):
  //   "../b?x=1", "/b", "?x=1", "#top", "//host/b", "https://host/b"
  // As strict as ParseUrl; for links in pages of others there is Link. A URL without a host, such as "mailto:ana@example.com", is a Failure.
  function Resolve(base: Url, reference: string): (r: Result<Url, Error>)
    requires base.Valid()
    ensures r.Success? ==> r.value.Valid() && HasNoDots(r.value.path)
  {
    var (scheme, afterScheme) := Cut(reference, ':');
    if IsScheme(scheme) && afterScheme.Some? then
      var url :- ParseUrl(reference);
      Success(CleanPath(url))
    else if Text.StartsWith(reference, "//") then
      match ParseUrl(base.scheme + ":" + reference)
      // The position in `reference`, and not in what it was made into.
      case Failure(InvalidCharacter(p)) => Failure(InvalidCharacter(if p > |base.scheme| then p - |base.scheme| - 1 else 0))
      case Failure(error) => Failure(error)
      case Success(url) => Success(CleanPath(url))
    else
      var end := Text.SkipWhile(reference, 0, IsUrlChar);
      if end < |reference| then Failure(InvalidCharacter(end))
      else
        assert forall c <- reference :: IsUrlChar(c);
        var (beforeFragment, fragment) := Cut(reference, '#');
        assert forall c <- beforeFragment :: c in reference;
        var hash := if fragment.Some? then Text.IndexOf(fragment.value, '#') else None;
        if hash.Some? then Failure(InvalidCharacter(|beforeFragment| + 1 + hash.value))
        else
          var (path, query) := Cut(beforeFragment, '?');
          assert forall c <- path :: c in beforeFragment;
          var url := CleanPath(base.(
            path := if path == "" then base.path else if path[0] == '/' then path else Folder(base.path) + path,
            query := if path == "" && query.None? then base.query else query,
            fragment := fragment));
          if url.EscapesAreGood() then Success(url) else Failure(InvalidEscape)
  }

  // A path up to its last '/'.
  function Folder(path: string): (r: string)
    requires path == "" || path[0] == '/'
    ensures r != "" && r[0] == '/' && (path != "" ==> r <= path)
  {
    match Text.LastIndexOf(path, '/')
    case Some(i) => path[..i + 1]
    case None => "/"
  }

  // An escaped dot is a dot: browsers and .NET read it like that, so a check of a path has to as well.
  predicate IsDot(segment: string) { segment == "." || (|segment| == 3 && (segment == "%2e" || segment == "%2E")) }

  predicate IsTwoDots(segment: string) {
    segment == ".." || (4 <= |segment| <= 6 &&
      ((segment[0] == '.' && IsDot(segment[1..])) || (segment[|segment| - 1] == '.' && IsDot(segment[..|segment| - 1])) || (|segment| == 6 && IsDot(segment[..3]) && IsDot(segment[3..]))))
  }

  predicate IsDots(segment: string) { IsDot(segment) || IsTwoDots(segment) }

  predicate HasNoDots(path: string) { forall segment <- Text.Split(path, '/') :: !IsDots(segment) }

  function WithoutLast(s: seq<string>): (r: seq<string>)
    ensures |r| <= |s| && forall part <- r :: part in s
  {
    if s == [] then [] else s[..|s| - 1]
  }

  // The segments without "." and "..": each ".." takes the one before it away, if there is one.
  function KeptSegments(segments: seq<string>): (r: seq<string>)
    ensures |r| <= |segments|
    ensures forall segment <- r :: segment in segments && !IsDots(segment)
  {
    if segments == [] then []
    else
      var kept, last := KeptSegments(segments[..|segments| - 1]), segments[|segments| - 1];
      if IsDot(last) then kept
      else if IsTwoDots(last) then WithoutLast(kept)
      else kept + [last]
  } by method {
    var n := Size(segments);
    var a, k: uint32 := new string[n], 0;
    for i: uint32 := 0 to n
      invariant k <= i
      invariant a[..k] == KeptSegments(segments[..i])
    {
      assert segments[..i + 1][..i] == segments[..i];
      ghost var kept := a[..k];
      if IsDot(segments[i]) {
      } else if IsTwoDots(segments[i]) {
        if k > 0 { k := k - 1; assert a[..k] == kept[..|kept| - 1]; }
      } else {
        a[k] := segments[i];
        k := k + 1;
        assert a[..k] == kept + [segments[i]];
      }
    }
    assert segments[..n] == segments;
    return a[..k];
  }

  // "/a/./b/../c" is "/a/c", and nothing is above "/".
  function RemoveDots(path: string): (r: string)
    requires path == "" || path[0] == '/'
    ensures r == "" <==> path == ""
    ensures r != "" ==> r[0] == '/'
    ensures HasNoDots(r)
    ensures (forall c <- r :: c in path) && (HasGoodEscapes(path) ==> HasGoodEscapes(r))
  {
    if path == "" then ""
    else
      var segments := Text.Split(path[1..], '/');
      var kept := KeptSegments(segments) + if IsDots(segments[|segments| - 1]) then [""] else [];
      RemoveDotsIsClean(path, segments, kept);
      "/" + Text.Join(kept, "/")
  }

  function CleanPath(url: Url): (r: Url)
    requires url.path == "" || url.path[0] == '/'
    ensures HasNoDots(r.path) && r == url.(path := r.path) && (url.Valid() ==> r.Valid())
  {
    url.(path := RemoveDots(url.path))
  }

  // Where a link in a page of others leads: `href` as it is written there, with all that browsers forgive. Spaces and control characters around it,
  // and tabs and line breaks in it, do not count, '\\' is '/', and what no URL has is escaped. Only to pages of the web: any other scheme is a
  // Failure(InvalidScheme), and a host with an escape a Failure(InvalidHost). One page has one form: "/" for no path, and no port that is the usual one.
  function Link(page: Url, href: string): (r: Result<Url, Error>)
    requires page.Valid()
    ensures r.Success? ==> r.value.Valid() && IsOfWeb(r.value) && HasNoDots(r.value.path)
    ensures r.Success? ==> '%' !in r.value.host && r.value.path != "" && r.value.port != Some(UsualPort(r.value.scheme))
  {
    var url :- Resolve(page, AsReference(href));
    if !IsOfWeb(url) then Failure(InvalidScheme)
    else if Text.IndexOf(url.host, '%').Some? then Failure(InvalidHost)
    else
      assert HasNoDots("/") by { assert Text.Split("/", '/') == ["", ""]; }
      Success(url.(path := if url.path == "" then "/" else url.path, port := if url.port == Some(UsualPort(url.scheme)) then None else url.port))
  }

  predicate IsOfWeb(url: Url) { url.scheme in ["http", "https"] }

  function UsualPort(scheme: string): nat { if scheme == "https" then 443 else 80 }

  function AsReference(href: string): string {
    var start := Text.SkipWhile(href, 0, IsControlOrSpace);
    var trimmed := if start <= |href| then href[start..EndWithout(href, start, |href|)] else "";
    var line := Text.Replace(Text.Replace(Text.Replace(trimmed, "\t", ""), "\n", ""), "\r", "");
    var (beforeFragment, fragment) := Cut(line, '#');
    var (path, query) := Cut(beforeFragment, '?');
    EscapeAll(Text.Replace(path, "\\", "/")) + (if query.Some? then "?" + EscapeAll(query.value) else "")
    + (if fragment.Some? then "#" + Text.Replace(EscapeAll(fragment.value), "#", "%23") else "")
  }

  predicate IsControlOrSpace(c: char) { c <= ' ' }

  // Where s[from..end] ends without the spaces at its end.
  function {:tailrecursion} EndWithout(s: string, from: nat, end: nat): (r: nat)
    requires from <= end <= |s|
    ensures from <= r <= end
    decreases end
  {
    if end > from && IsControlOrSpace(s[end - 1]) then EndWithout(s, from, end - 1) else end
  }

  // Everything that cannot be in a URL, and each '%' that starts no escape.
  function EscapeAll(s: string): string {
    if forall i | 0 <= i < |s| :: StaysAt(s, i) then s
    else Text.Join(seq(|s|, i requires 0 <= i < |s| => if StaysAt(s, i) then [s[i]] else PercentEncode([s[i]])), "")
  }

  predicate StaysAt(s: string, i: nat)
    requires i < |s|
  {
    IsUrlChar(s[i]) && (s[i] != '%' || (i + 2 < |s| && HexValue(s[i + 1]).Some? && HexValue(s[i + 2]).Some?))
  }

  // ---------------------------------------------------------------- errors as text

  function Describe(error: Error): string {
    match error
    case InvalidEscape => "a '%' without two hexadecimal digits after it"
    case InvalidText => "escaped bytes that are not UTF-8 text"
    case InvalidCharacter(position) => "unexpected character at position " + Format.Nat(position)
    case InvalidScheme => "no scheme, such as https://, at the start"
    case InvalidHost => "the host is missing or not valid"
    case InvalidPort => "the port is not a number up to 65535"
  }

  // ---------------------------------------------------------------- lemmas

  // Lower case keeps a scheme a scheme and a host a host.
  lemma LowerScheme(s: string)
    requires IsScheme(s)
    ensures IsScheme(Text.ToLowerAscii(s)) && Text.ToLowerAscii(Text.ToLowerAscii(s)) == Text.ToLowerAscii(s)
  {
    var lower := Text.ToLowerAscii(s);
    forall i | 0 <= i < |s|
      ensures lower[i] == Text.ToLowerAsciiChar(s[i])
      ensures IsLetter(lower[i]) || Parse.IsDigit(lower[i]) || lower[i] == '+' || lower[i] == '-' || lower[i] == '.'
    {
      assert s[i] in s;
    }
  }

  lemma LowerHost(s: string)
    requires IsHost(s)
    ensures IsHost(Text.ToLowerAscii(s)) && Text.ToLowerAscii(Text.ToLowerAscii(s)) == Text.ToLowerAscii(s)
  {
    var lower := Text.ToLowerAscii(s);
    if Text.StartsWith(s, "[") {
      assert s[..1][0] == '[' && lower[0] == '[' && lower[..1] == "[";
      forall i | 1 <= i < |s| - 1
        ensures Parse.IsDigitIn(lower[i], 16) || lower[i] == ':' || lower[i] == '.'
      {
        var c := s[1..|s| - 1][i - 1];
        assert c == s[i] && c in s[1..|s| - 1];
        if lower[i] != c {
          assert 'A' <= c <= 'Z' && lower[i] as int == c as int + 32;
          assert Parse.IsDigitIn(c, 16);
          assert 'a' <= lower[i] <= 'z';
          assert Parse.DigitOf(lower[i]) == Parse.DigitOf(c);
        }
      }
    } else {
      forall i | 0 <= i < |s|
        ensures IsUrlChar(lower[i]) && lower[i] !in "/?#@:[]"
      {
        assert s[i] in s;
        if lower[i] != s[i] { assert 'a' <= lower[i] <= 'z'; }
      }
      assert !Text.StartsWith(lower, "[") by {
        if Text.StartsWith(lower, "[") { assert lower[..1][0] == '['; }
      }
    }
  }

  // PathSegments reads back what FormatPath wrote, for any segments that are not empty.
  lemma PathSegmentsFormatPath(segments: seq<string>)
    requires forall segment <- segments :: segment != ""
    ensures PathSegments(FormatPath(segments)) == Success(segments)
  {
    var parts := EncodeAll(segments);
    forall p <- parts ensures '/' !in p && p != "" {
      var i :| 0 <= i < |parts| && parts[i] == p;
      assert segments[i] in segments;
      EncodedBytesArePlain(Utf8.Encode(segments[i]));
      PercentDecodeEncode(segments[i]);
    }
    var path := FormatPath(segments);
    var all := [""] + parts;
    if |parts| == 0 {
      assert "/" == "" + ['/'] + "";
      assert path == Text.Join(["", ""], "/") by { assert ["", ""][1..] == [""]; }
      Text.SplitJoin(["", ""], '/');
      assert Text.NonEmpty(["", ""]) == [] by { assert ["", ""][1..] == [""] && [""][1..] == []; }
    } else {
      assert all[1..] == parts;
      assert path == Text.Join(all, "/");
      Text.SplitJoin(all, '/');
      NonEmptyOfNonEmpty(parts);
      assert Text.NonEmpty(all) == parts;
      DecodeEncodeAll(segments);
    }
  }

  lemma DecodeEncodeAll(parts: seq<string>)
    ensures DecodeAll(EncodeAll(parts)) == Success(parts)
  {
    if |parts| > 0 {
      PercentDecodeEncode(parts[0]);
      assert EncodeAll(parts)[1..] == EncodeAll(parts[1..]);
      DecodeEncodeAll(parts[1..]);
      assert parts == [parts[0]] + parts[1..];
    }
  }

  lemma HexValueOfHexDigit(n: nat)
    requires n < 16
    ensures HexValue(HexDigit(n)) == Some(n)
  {}

  lemma DecodeEncodeByte(b: uint8, rest: string)
    requires DecodeBytes(rest).Success?
    ensures DecodeBytes(EncodeByte(b) + rest) == Success([b] + DecodeBytes(rest).value)
  {
    var s := EncodeByte(b) + rest;
    if IsUnreserved(b) {
      assert s[1..] == rest;
      assert Utf8.EncodeChar(b as char) == [b];
    } else {
      HexValueOfHexDigit(b as nat / 16);
      HexValueOfHexDigit(b as nat % 16);
      assert s[3..] == rest;
      assert (b as nat / 16) * 16 + b as nat % 16 == b as nat;
    }
  }

  // Decoding undoes encoding, for any bytes.
  lemma DecodeEncodeBytes(bytes: seq<uint8>)
    ensures DecodeBytes(EncodeBytes(bytes)) == Success(bytes)
  {
    if |bytes| > 0 {
      DecodeEncodeBytes(bytes[1..]);
      DecodeEncodeByte(bytes[0], EncodeBytes(bytes[1..]));
      assert [bytes[0]] + bytes[1..] == bytes;
    }
  }

  // Decoding undoes encoding, for any text.
  lemma PercentDecodeEncode(s: string)
    ensures PercentDecode(PercentEncode(s)) == Success(s)
  {
    DecodeEncodeBytes(Utf8.Encode(s));
    Utf8.DecodeEncode(s);
  }

  // Encoded text has no '+', so it also survives decoding as a query component.
  lemma EncodedBytesHaveNoPlus(bytes: seq<uint8>)
    ensures '+' !in EncodeBytes(bytes)
  {
    if |bytes| > 0 {
      EncodedBytesHaveNoPlus(bytes[1..]);
    }
  }

  lemma DecodeQueryComponentOfEncode(s: string)
    ensures DecodeQueryComponent(PercentEncode(s)) == Success(s)
  {
    var encoded := PercentEncode(s);
    EncodedBytesHaveNoPlus(Utf8.Encode(s));
    assert PlusToSpace(encoded) == encoded;
    PercentDecodeEncode(s);
  }

  // ParseQuery reads back what FormatQuery wrote, for any names and values.
  lemma ParseQueryFormatQuery(parameters: seq<(string, string)>)
    ensures ParseQuery(FormatQuery(parameters)) == Success(parameters)
  {
    var parts := FormatParameters(parameters);
    forall p <- parts ensures '&' !in p && p != "" {
      var i :| 0 <= i < |parts| && parts[i] == p;
      EncodedBytesArePlain(Utf8.Encode(parameters[i].0));
      EncodedBytesArePlain(Utf8.Encode(parameters[i].1));
    }
    if |parameters| == 0 {
      assert Text.Split("", '&') == [""];
      assert Text.NonEmpty([""]) == [] by { assert [""][1..] == []; }
    } else {
      assert "&" == ['&'];
      Text.SplitJoin(parts, '&');
      NonEmptyOfNonEmpty(parts);
      DecodeFormattedParameters(parameters);
    }
  }

  lemma NonEmptyOfNonEmpty(parts: seq<string>)
    requires forall p <- parts :: p != ""
    ensures Text.NonEmpty(parts) == parts
  {
    if |parts| > 0 {
      assert parts[0] in parts && forall p <- parts[1..] :: p in parts;
      NonEmptyOfNonEmpty(parts[1..]);
      assert parts == [parts[0]] + parts[1..];
    }
  }

  lemma DecodeFormattedParameters(parameters: seq<(string, string)>)
    ensures DecodeParameters(FormatParameters(parameters)) == Success(parameters)
  {
    if |parameters| > 0 {
      var (name, value) := parameters[0];
      var text := PercentEncode(name) + "=" + PercentEncode(value);
      EncodedBytesArePlain(Utf8.Encode(name));
      Text.IndexOfUnique(text, '=', |PercentEncode(name)|) by {
        assert text[..|PercentEncode(name)|] == PercentEncode(name);
      }
      assert text[..|PercentEncode(name)|] == PercentEncode(name);
      assert text[|PercentEncode(name)| + 1..] == PercentEncode(value);
      DecodeQueryComponentOfEncode(name);
      DecodeQueryComponentOfEncode(value);
      assert DecodeParameter(text) == Success(parameters[0]);
      assert FormatParameters(parameters)[1..] == FormatParameters(parameters[1..]);
      DecodeFormattedParameters(parameters[1..]);
      assert parameters == [parameters[0]] + parameters[1..];
    }
  }

  // Encoded text has none of the characters that separate the parts of a query string.
  lemma EncodedBytesArePlain(bytes: seq<uint8>)
    ensures forall c <- "&=+/" :: c !in EncodeBytes(bytes)
    ensures '&' !in EncodeBytes(bytes) && '=' !in EncodeBytes(bytes) && '+' !in EncodeBytes(bytes) && '/' !in EncodeBytes(bytes)
  {
    if |bytes| > 0 {
      EncodedBytesArePlain(bytes[1..]);
    }
  }

  lemma CutAt(before: string, c: char, after: string)
    requires c !in before
    ensures Cut(before + [c] + after, c) == (before, Some(after))
  {
    var s := before + [c] + after;
    assert s[..|before|] == before;
    Text.IndexOfUnique(s, c, |before|);
    assert s[|before| + 1..] == after;
  }

  lemma CutNone(s: string, c: char)
    requires c !in s
    ensures Cut(s, c) == (s, None)
  {}

  lemma ParseHostAndPortFormat(host: string, port: Option<nat>)
    requires IsHost(host) && Text.ToLowerAscii(host) == host
    requires port.Some? ==> port.value <= 65535
    ensures ParseHostAndPort(FormatHostAndPort(host, port)) == Success((host, port))
  {
    var s := FormatHostAndPort(host, port);
    if port.Some? {
      var digits := Format.Nat(port.value);
      Format.ParseNat(port.value);
      Parse.IntOfNat(digits);
      assert digits[0] in digits;
      if Text.StartsWith(host, "[") {
        var address := host[..|host| - 1];
        assert host == address + "]";
        AddressHasNoBracket(host);
        assert s == address + [']'] + (":" + digits);
        CutAt(address, ']', ":" + digits);
        assert (":" + digits)[1..] == digits;
      } else {
        assert s[0] == host[0];
        assert !Text.StartsWith(s, "[") by { if Text.StartsWith(s, "[") { assert s[..1] == "["; assert host[..1] == "["; } }
        assert s == host + [':'] + digits;
        CutAt(host, ':', digits);
      }
    } else {
      assert s == host;
      if Text.StartsWith(host, "[") {
        var address := host[..|host| - 1];
        AddressHasNoBracket(host);
        assert host == address + [']'] + "";
        CutAt(address, ']', "");
      } else {
        CutNone(host, ':');
      }
    }
  }

  lemma AddressHasNoBracket(host: string)
    requires IsHost(host) && Text.StartsWith(host, "[")
    ensures ']' !in host[..|host| - 1]
  {
    var address := host[..|host| - 1];
    assert !Parse.IsDigitIn(']', 16);
    forall c <- address ensures c != ']' {
      var i :| 0 <= i < |address| && address[i] == c;
      if i > 0 { assert c == host[1..|host| - 1][i - 1]; } else { assert host[..1] == "["; }
    }
  }

  lemma ParseAuthorityFormat(url: Url)
    requires url.Valid()
    ensures ParseAuthority(FormatAuthority(url)) == Success((url.userInfo, url.host, url.port))
  {
    var authority, hostAndPort := FormatAuthority(url), FormatHostAndPort(url.host, url.port);
    AuthorityIsPlain(url);
    ParseHostAndPortFormat(url.host, url.port);
    if url.userInfo.Some? {
      assert authority == url.userInfo.value + ['@'] + hostAndPort;
      CutAt(url.userInfo.value, '@', hostAndPort);
    } else {
      assert authority == hostAndPort;
      CutNone(authority, '@');
    }
  }

  lemma CutSuffix(before: string, mark: char, part: Option<string>)
    requires mark !in before
    ensures Cut(before + Suffix(mark, part), mark) == (before, part)
  {
    match part
    case Some(text) =>
      assert before + Suffix(mark, part) == before + [mark] + text;
      CutAt(before, mark, text);
    case None =>
      assert before + Suffix(mark, part) == before;
      CutNone(before, mark);
  }

  // What is after "scheme://".
  function FormatAfterScheme(url: Url): string {
    FormatAuthority(url) + url.path + Suffix('?', url.query) + Suffix('#', url.fragment)
  }

  lemma AfterSchemeIsPlain(url: Url)
    requires url.Valid()
    ensures forall c <- FormatAfterScheme(url) :: IsUrlChar(c)
  {
    AuthorityIsPlain(url);
  }

  lemma ParseAfterSchemeFormat(url: Url)
    requires url.Valid()
    ensures forall c <- FormatAfterScheme(url) :: IsUrlChar(c)
    ensures ParseAfterScheme(url.scheme, FormatAfterScheme(url)) == Success(url)
  {
    AfterSchemeIsPlain(url);
    var authority := FormatAuthority(url);
    var beforeQuery := authority + url.path;
    var beforeFragment := beforeQuery + Suffix('?', url.query);
    AuthorityIsPlain(url);
    assert '#' !in beforeFragment && '?' !in beforeQuery && '/' !in authority;
    CutSuffix(beforeFragment, '#', url.fragment);
    CutSuffix(beforeQuery, '?', url.query);
    assert Text.At(beforeQuery, 0, authority);
    assert |url.path| > 0 ==> beforeQuery[|authority|] == url.path[0];
    Text.SkipWhileAt(beforeQuery, 0, authority, IsNotSlash);
    assert beforeQuery[..|authority|] == authority && beforeQuery[|authority|..] == url.path;
    ParseAuthorityFormat(url);
  }

  // What ParseUrl does with a text once its parts are known.
  lemma ParseUrlSteps(s: string, url: Url, rest: string)
    requires url.Valid() && forall c <- s :: IsUrlChar(c)
    requires Cut(s, ':') == (url.scheme, Some("//" + rest))
    requires forall c <- rest :: IsUrlChar(c)
    requires ParseAfterScheme(url.scheme, rest) == Success(url)
    ensures ParseUrl(s) == Success(url)
  {
    var end := Text.SkipWhile(s, 0, IsUrlChar);
    assert end == |s| by { if end < |s| { assert s[end] in s; } }
    assert ("//" + rest)[..2] == "//" && ("//" + rest)[2..] == rest;
  }

  // The text of a URL up to the rest, and that all of it is allowed.
  lemma FormatUrlParts(url: Url)
    requires url.Valid()
    ensures FormatUrl(url) == url.scheme + [':'] + ("//" + FormatAfterScheme(url))
    ensures ':' !in url.scheme && forall c <- FormatUrl(url) :: IsUrlChar(c)
  {
    AfterSchemeIsPlain(url);
    assert forall c <- url.scheme :: IsUrlChar(c) && c != ':';
    assert forall c <- "//" :: IsUrlChar(c);
  }

  // ParseUrl reads back what FormatUrl wrote.
  lemma ParseUrlFormatUrl(url: Url)
    requires url.Valid()
    ensures ParseUrl(FormatUrl(url)) == Success(url)
  {
    hide *;
    FormatUrlParts(url);
    AfterSchemeIsPlain(url);
    CutAt(url.scheme, ':', "//" + FormatAfterScheme(url));
    ParseAfterSchemeFormat(url);
    ParseUrlSteps(FormatUrl(url), url, FormatAfterScheme(url));
  }

  lemma EscapesOfTwo(a: string, b: string)
    ensures HasGoodEscapes(a + "/" + b) <==> HasGoodEscapes(a) && HasGoodEscapes(b)
  {
    var s := a + "/" + b;
    assert forall i | 0 <= i < |a| :: s[i] == a[i];
    assert forall i | 0 <= i < |b| :: s[|a| + 1 + i] == b[i];
    if HasGoodEscapes(s) {
      forall i | 0 <= i < |b| && b[i] == '%' ensures i + 2 < |b| && HexValue(b[i + 1]).Some? && HexValue(b[i + 2]).Some? {
        assert s[|a| + 1 + i] == '%';
      }
      forall i | 0 <= i < |a| && a[i] == '%' ensures i + 2 < |a| && HexValue(a[i + 1]).Some? && HexValue(a[i + 2]).Some? {
        assert s[i] == '%' && s[|a|] == '/';
      }
    }
    if HasGoodEscapes(a) && HasGoodEscapes(b) {
      forall i | 0 <= i < |s| && s[i] == '%' ensures i + 2 < |s| && HexValue(s[i + 1]).Some? && HexValue(s[i + 2]).Some? {
        if i < |a| { assert a[i] == '%'; } else { assert b[i - |a| - 1] == '%'; }
      }
    }
  }

  lemma EscapesOfJoined(parts: seq<string>)
    ensures HasGoodEscapes(Text.Join(parts, "/")) <==> forall part <- parts :: HasGoodEscapes(part)
  {
    if |parts| > 1 {
      EscapesOfJoined(parts[1..]);
      EscapesOfTwo(parts[0], Text.Join(parts[1..], "/"));
      assert parts == [parts[0]] + parts[1..];
    }
  }

  lemma JoinedCharacters(parts: seq<string>, separator: string)
    ensures forall c <- Text.Join(parts, separator) :: c in separator || exists part <- parts :: c in part
  {
    if |parts| > 1 {
      JoinedCharacters(parts[1..], separator);
    }
  }

  lemma RemoveDotsIsClean(path: string, segments: seq<string>, kept: seq<string>)
    requires path != "" && path[0] == '/' && segments == Text.Split(path[1..], '/')
    requires forall segment <- kept :: !IsDots(segment) && (segment in segments || segment == "")
    ensures HasNoDots("/" + Text.Join(kept, "/"))
    ensures forall c <- "/" + Text.Join(kept, "/") :: c in path
    ensures HasGoodEscapes(path) ==> HasGoodEscapes("/" + Text.Join(kept, "/"))
  {
    var rest := Text.Join(kept, "/");
    EscapesOfJoined(segments);
    EscapesOfJoined(kept);
    Text.JoinSplit(path[1..], '/');
    assert path == "" + "/" + path[1..] && "/" + rest == "" + "/" + rest;
    EscapesOfTwo("", path[1..]);
    EscapesOfTwo("", rest);
    Text.PartsHaveNoSeparator(path[1..], Text.IsChar('/'));
    assert "/" + rest == "" + ['/'] + rest;
    Text.SplitAtFirstSeparator("", '/', rest, Text.IsChar('/'));
    if kept == [] { assert Text.Split(rest, '/') == [""]; } else { Text.SplitJoin(kept, '/'); }
    JoinedCharacters(kept, "/");
    forall c <- "/" + rest ensures c in path {
      if c != '/' {
        var segment :| segment in kept && c in segment;
        SplitCharacters(path[1..], '/', segment);
        assert c in path[1..];
      }
    }
  }

  lemma SplitCharacters(s: string, separator: char, part: string)
    requires part in Text.Split(s, separator)
    ensures forall c <- part :: c in s
  {
    if s != "" && part !in Text.Split(s[1..], separator) {
      var rest := Text.Split(s[1..], separator);
      assert rest[0] in rest;
      SplitCharacters(s[1..], separator, rest[0]);
    } else if s != "" {
      SplitCharacters(s[1..], separator, part);
    }
  }

  // A path without "." and ".." stays as it is.
  lemma RemoveDotsOfClean(path: string)
    requires (path == "" || path[0] == '/') && HasNoDots(path)
    ensures RemoveDots(path) == path
  {
    if path != "" {
      var segments := Text.Split(path[1..], '/');
      assert path == "" + ['/'] + path[1..];
      Text.SplitAtFirstSeparator("", '/', path[1..], Text.IsChar('/'));
      assert forall segment <- segments :: segment in Text.Split(path, '/');
      KeptSegmentsOfClean(segments);
      Text.JoinSplit(path[1..], '/');
      assert segments[|segments| - 1] in segments && segments + [] == segments;
    }
  }

  lemma KeptSegmentsOfClean(segments: seq<string>)
    requires forall segment <- segments :: !IsDots(segment)
    ensures KeptSegments(segments) == segments
  {
    if segments != [] {
      var before, last := segments[..|segments| - 1], segments[|segments| - 1];
      KeptSegmentsOfClean(before);
      assert last in segments && segments == before + [last];
    }
  }

  // A whole URL leads to itself, from everywhere.
  lemma ResolveFormatUrl(base: Url, url: Url)
    requires base.Valid() && url.Valid() && HasNoDots(url.path)
    ensures Resolve(base, FormatUrl(url)) == Success(url)
  {
    FormatUrlParts(url);
    CutAt(url.scheme, ':', "//" + FormatAfterScheme(url));
    ParseUrlFormatUrl(url);
    RemoveDotsOfClean(url.path);
  }

  lemma AuthorityIsPlain(url: Url)
    requires url.Valid()
    ensures AllowedWithout(FormatAuthority(url), "/?#")
    ensures '@' !in FormatHostAndPort(url.host, url.port)
  {
    if Text.StartsWith(url.host, "[") {
      var inner := url.host[1..|url.host| - 1];
      assert url.host == "[" + inner + "]";
      forall c <- inner ensures IsUrlChar(c) && c !in "/?#@" {
        assert Parse.IsDigitIn(c, 16) || c == ':' || c == '.';
        assert c in url.host[1..|url.host| - 1];
      }
    }
    var tail := if url.port.Some? then ":" + Format.Nat(url.port.value) else "";
    assert forall c <- tail :: c == ':' || Parse.IsDigit(c);
    assert forall c <- url.host :: IsUrlChar(c) && c !in "/?#@";
    var hostAndPort := FormatHostAndPort(url.host, url.port);
    assert hostAndPort == url.host + tail;
    assert forall c <- hostAndPort :: IsUrlChar(c) && c !in "/?#@";
  }
}
