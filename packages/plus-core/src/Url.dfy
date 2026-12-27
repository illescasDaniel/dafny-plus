// Plus.Url: whole URLs, percent-encoding, query strings and path segments (RFC 3986).
// Pure and verified.
module Plus.Url {
  import opened Std.Wrappers
  import opened Std.BoundedInts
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

  function EncodeBytes(bytes: seq<uint8>): string {
    if |bytes| == 0 then "" else EncodeByte(bytes[0]) + EncodeBytes(bytes[1..])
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
  }

  // Escapes everything except unreserved characters: PercentEncode("a b/ñ") == "a%20b%2F%C3%B1".
  function PercentEncode(s: string): string {
    EncodeBytes(Utf8.Encode(s))
  }

  // PercentDecode("a%20b") == Success("a b").
  function PercentDecode(s: string): Result<string, Error> {
    var bytes :- DecodeBytes(s);
    match Utf8.Decode(bytes)
    case Success(text) => Success(text)
    case Failure(_) => Failure(InvalidText)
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
  }

  // The decoded, non-empty segments of a path: PathSegments("/users//a%20b/") == Success(["users", "a b"]).
  // A segment may contain '/' after decoding ("a%2Fb").
  function PathSegments(path: string): Result<seq<string>, Error> {
    DecodeAll(Text.NonEmpty(Text.Split(path, '/')))
  }

  // ---------------------------------------------------------------- query strings

  // In a query string '+' stands for a space.
  function PlusToSpace(s: string): (r: string)
    ensures |r| == |s|
  {
    seq(|s|, i requires 0 <= i < |s| => if s[i] == '+' then ' ' else s[i])
  }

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
      && (fragment.Some? ==> AllowedWithout(fragment.value, ""))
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
    ensures r.Success? ==> r.value.1.Some? ==> r.value.1.value <= 65535
  {
    var (host, port) :=
      if Text.StartsWith(s, "[") then
        var (address, after) := Cut(s, ']');
        if after == None || after == Some("") then (s, None)
        else (address + "]", if after.value[0] == ':' then Some(after.value[1..]) else Some(after.value))
      else Cut(s, ':');
    if !IsHost(host) then Failure(InvalidHost)
    else if port == None || port == Some("") then Success((Text.ToLowerAscii(host), None))
    else
      match Parse.IntBetween(port.value, 0, 65535)
      case Failure(_) => Failure(InvalidPort)
      case Success(n) => if port.value[0] == '-' then Failure(InvalidPort) else Success((Text.ToLowerAscii(host), Some(n)))
  }

  // Reads an absolute URL that has a host, such as "https://example.com:8443/a%20b?x=1#top".
  // Strict: text that browsers would repair (spaces, backslashes, letters like 'ñ') is refused.
  function ParseUrl(s: string): Result<Url, Error> {
    var end := Text.SkipWhile(s, 0, IsUrlChar);
    if end < |s| then Failure(InvalidCharacter(end))
    else
      var (scheme, rest) := Cut(s, ':');
      if !IsScheme(scheme) || rest.None? || !Text.StartsWith(rest.value, "//") then Failure(InvalidScheme)
      else ParseAfterScheme(Text.ToLowerAscii(scheme), rest.value[2..])
  }

  function ParseAfterScheme(scheme: string, s: string): Result<Url, Error> {
    var (beforeFragment, fragment) := Cut(s, '#');
    var (beforeQuery, query) := Cut(beforeFragment, '?');
    var slash := Text.SkipWhile(beforeQuery, 0, IsNotSlash);
    var (userInfo, host, port) :- ParseAuthority(beforeQuery[..slash]);
    Success(Url(scheme, userInfo, host, port, beforeQuery[slash..], query, fragment))
  }

  function ParseAuthority(s: string): Result<(Option<string>, string, Option<nat>), Error> {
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

  // ---------------------------------------------------------------- lemmas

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
    ensures '&' !in EncodeBytes(bytes) && '=' !in EncodeBytes(bytes) && '+' !in EncodeBytes(bytes)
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

  lemma ParseAfterSchemeFormat(url: Url)
    requires url.Valid()
    ensures ParseAfterScheme(url.scheme, FormatAuthority(url) + url.path + Suffix('?', url.query) + Suffix('#', url.fragment))
         == Success(url)
  {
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

  // ParseUrl reads back what FormatUrl wrote.
  lemma ParseUrlFormatUrl(url: Url)
    requires url.Valid()
    ensures ParseUrl(FormatUrl(url)) == Success(url)
  {
    var s := FormatUrl(url);
    var rest := FormatAuthority(url) + url.path + Suffix('?', url.query) + Suffix('#', url.fragment);
    assert s == url.scheme + [':'] + ("//" + rest);
    AuthorityIsPlain(url);
    assert forall c <- url.scheme :: IsUrlChar(c) && c != ':';
    assert forall c <- rest :: IsUrlChar(c);
    assert forall c <- s :: IsUrlChar(c);
    var end := Text.SkipWhile(s, 0, IsUrlChar);
    assert end == |s| by { if end < |s| { assert s[end] in s; } }
    CutAt(url.scheme, ':', "//" + rest);
    assert ("//" + rest)[..2] == "//" && ("//" + rest)[2..] == rest;
    ParseAfterSchemeFormat(url);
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
