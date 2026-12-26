// Plus.Utf8: explicit conversion between text (`string`) and UTF-8 bytes (`seq<uint8>`).
// Pure and verified; does not use the bundled Std.Unicode API, whose signatures differ
// between Dafny 4.10 and 4.11.
module Plus.Utf8 {
  import opened Std.Wrappers
  import opened Std.BoundedInts

  datatype Error =
    // The bytes at `offset` do not start a well-formed UTF-8 sequence (bad lead or continuation
    // byte, truncated input, overlong form, surrogate, or beyond U+10FFFF).
    | InvalidSequence(offset: nat)

  // ---------------------------------------------------------------- encoding

  // The UTF-8 bytes of one character (1 to 4 bytes).
  function EncodeChar(c: char): (bytes: seq<uint8>)
    ensures 1 <= |bytes| <= 4
    ensures c as int < 0x80 ==> bytes == [c as int as uint8]
  {
    var n := c as int;
    if n < 0x80 then
      [n as uint8]
    else if n < 0x800 then
      [(0xC0 + n / 0x40) as uint8, (0x80 + n % 0x40) as uint8]
    else if n < 0x1_0000 then
      [(0xE0 + n / 0x1000) as uint8, (0x80 + (n / 0x40) % 0x40) as uint8, (0x80 + n % 0x40) as uint8]
    else
      [(0xF0 + n / 0x4_0000) as uint8, (0x80 + (n / 0x1000) % 0x40) as uint8,
       (0x80 + (n / 0x40) % 0x40) as uint8, (0x80 + n % 0x40) as uint8]
  }

  // The UTF-8 bytes of `s`. Total: with `--unicode-char` every `char` is a Unicode scalar value.
  function Encode(s: string): (bytes: seq<uint8>)
    ensures |s| <= |bytes| <= 4 * |s|
  {
    if |s| == 0 then [] else EncodeChar(s[0]) + Encode(s[1..])
  } by method {
    bytes := [];
    for i := 0 to |s|
      invariant Encode(s) == bytes + Encode(s[i..])
      invariant i <= |bytes| <= 4 * i
    {
      assert s[i..][1..] == s[i + 1..];
      bytes := bytes + EncodeChar(s[i]);
    }
  }

  // ---------------------------------------------------------------- decoding

  predicate IsContinuation(b: uint8) {
    0x80 <= b < 0xC0
  }

  // The character that starts at `offset`, with the number of bytes it takes; None when the bytes
  // there are not a well-formed sequence.
  function DecodeAt(bytes: seq<uint8>, offset: nat): (r: Option<(char, nat)>)
    requires offset <= |bytes|
    ensures r.Some? ==> 1 <= r.value.1 <= 4 && offset + r.value.1 <= |bytes|
  {
    var left := |bytes| - offset;
    if left == 0 then None
    else
      var b0 := bytes[offset] as int;
      if b0 < 0x80 then
        Some((b0 as char, 1))
      else if 0xC2 <= b0 < 0xE0 && left >= 2 && IsContinuation(bytes[offset + 1]) then
        Some((((b0 - 0xC0) * 0x40 + (bytes[offset + 1] as int - 0x80)) as char, 2))
      else if 0xE0 <= b0 < 0xF0 && left >= 3
              && IsContinuation(bytes[offset + 1]) && IsContinuation(bytes[offset + 2]) then
        var n := (b0 - 0xE0) * 0x1000 + (bytes[offset + 1] as int - 0x80) * 0x40
                 + (bytes[offset + 2] as int - 0x80);
        if 0x800 <= n < 0xD800 || 0xE000 <= n then Some((n as char, 3)) else None
      else if 0xF0 <= b0 < 0xF5 && left >= 4 && IsContinuation(bytes[offset + 1])
              && IsContinuation(bytes[offset + 2]) && IsContinuation(bytes[offset + 3]) then
        var n := (b0 - 0xF0) * 0x4_0000 + (bytes[offset + 1] as int - 0x80) * 0x1000
                 + (bytes[offset + 2] as int - 0x80) * 0x40 + (bytes[offset + 3] as int - 0x80);
        if 0x1_0000 <= n < 0x11_0000 then Some((n as char, 4)) else None
      else
        None
  }

  // Puts `prefix` in front of a successful result.
  function Prepend(prefix: string, r: Result<string, Error>): Result<string, Error> {
    match r
    case Success(text) => Success(prefix + text)
    case Failure(error) => Failure(error)
  }

  // Decodes `bytes[offset..]`.
  function DecodeFrom(bytes: seq<uint8>, offset: nat): Result<string, Error>
    requires offset <= |bytes|
    decreases |bytes| - offset
  {
    if offset == |bytes| then Success("")
    else
      match DecodeAt(bytes, offset)
      case None => Failure(InvalidSequence(offset))
      case Some((c, length)) => Prepend([c], DecodeFrom(bytes, offset + length))
  }

  // Strict UTF-8 decoding: fails at the first ill-formed sequence. A leading byte order mark is
  // kept as the character U+FEFF.
  function Decode(bytes: seq<uint8>): (r: Result<string, Error>)
    ensures r.Failure? ==> r.error.offset < |bytes|
  {
    DecodeFromFailureOffset(bytes, 0);
    DecodeFrom(bytes, 0)
  } by method {
    var text := "";
    var i := 0;
    PrependTwice("", "", DecodeFrom(bytes, 0));
    while i < |bytes|
      invariant 0 <= i <= |bytes|
      invariant DecodeFrom(bytes, 0) == Prepend(text, DecodeFrom(bytes, i))
    {
      var next := DecodeAt(bytes, i);
      if next.None? {
        return Failure(InvalidSequence(i));
      }
      ghost var rest := DecodeFrom(bytes, i + next.value.1);
      PrependTwice(text, [next.value.0], rest);
      text := text + [next.value.0];
      i := i + next.value.1;
    }
    assert text + "" == text;
    return Success(text);
  }

  // ---------------------------------------------------------------- lemmas

  lemma PrependTwice(a: string, b: string, r: Result<string, Error>)
    ensures Prepend(a, Prepend(b, r)) == Prepend(a + b, r)
    ensures Prepend("", r) == r
  {
    match r
    case Success(text) =>
      assert a + (b + text) == (a + b) + text;
      assert "" + text == text;
    case Failure(_) =>
  }

  lemma DecodeFromFailureOffset(bytes: seq<uint8>, offset: nat)
    requires offset <= |bytes|
    ensures DecodeFrom(bytes, offset).Failure? ==> offset <= DecodeFrom(bytes, offset).error.offset < |bytes|
    decreases |bytes| - offset
  {
    if offset < |bytes| {
      var next := DecodeAt(bytes, offset);
      if next.Some? {
        DecodeFromFailureOffset(bytes, offset + next.value.1);
      }
    }
  }

  // Decoding reads back an encoded character, whatever surrounds it.
  lemma DecodeAtEncodeChar(before: seq<uint8>, c: char, after: seq<uint8>)
    ensures DecodeAt(before + EncodeChar(c) + after, |before|) == Some((c, |EncodeChar(c)|))
  {
    var encoded := EncodeChar(c);
    var bytes := before + encoded + after;
    var o := |before|;
    assert forall k | 0 <= k < |encoded| :: bytes[o + k] == encoded[k];
    var n := c as int;
    if n < 0x80 {
    } else if n < 0x800 {
      assert (n / 0x40) * 0x40 + n % 0x40 == n;
    } else if n < 0x1_0000 {
      assert (n / 0x1000) * 0x1000 + ((n / 0x40) % 0x40) * 0x40 + n % 0x40 == n;
    } else {
      assert (n / 0x4_0000) * 0x4_0000 + ((n / 0x1000) % 0x40) * 0x1000 + ((n / 0x40) % 0x40) * 0x40 + n % 0x40 == n;
    }
  }

  lemma DecodeFromEncode(before: seq<uint8>, s: string)
    ensures DecodeFrom(before + Encode(s), |before|) == Success(s)
    decreases |s|
  {
    if |s| > 0 {
      var first := EncodeChar(s[0]);
      var rest := Encode(s[1..]);
      var bytes := before + Encode(s);
      assert bytes == before + first + rest;
      DecodeAtEncodeChar(before, s[0], rest);
      DecodeFromEncode(before + first, s[1..]);
      assert [s[0]] + s[1..] == s;
    } else {
      assert before + Encode(s) == before;
    }
  }

  // Encoding then decoding gives back the text.
  lemma DecodeEncode(s: string)
    ensures Decode(Encode(s)) == Success(s)
  {
    DecodeFromEncode([], s);
    assert [] + Encode(s) == Encode(s);
  }

  // ASCII text encodes to one byte per character, with the same value.
  lemma EncodeAscii(s: string)
    requires forall c <- s :: c as int < 0x80
    ensures |Encode(s)| == |s|
    ensures forall i | 0 <= i < |s| :: Encode(s)[i] as int == s[i] as int
  {
    if |s| > 0 {
      assert s[0] in s && forall c <- s[1..] :: c in s;
      EncodeAscii(s[1..]);
    }
  }
}
