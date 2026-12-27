// Plus.Url: percent-encoding, query strings and path segments (RFC 3986).
// Pure and verified. Parsing of whole URLs (scheme, host, port) is not here yet.
module Plus.Url {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Text
  import Utf8

  datatype Error =
    // A '%' that is not followed by two hexadecimal digits.
    | InvalidEscape
    // The decoded bytes are not UTF-8 text.
    | InvalidText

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
}
