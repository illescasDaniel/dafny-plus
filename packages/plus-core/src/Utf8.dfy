// Plus.Utf8: explicit conversion between text (`string`) and UTF-8 bytes (`seq<uint8>`).
// Pure and verified; does not use the bundled Std.Unicode API, whose signatures differ
// between Dafny 4.10 and 4.11.
module Plus.Utf8 {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers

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
    var n := Size(s);
    var a := new uint8[n];
    var i: uint32 := 0;
    while i < n && s[i] < '\U{80}'   // ASCII: a byte for each character
      invariant i <= n
      invariant Encode(s) == a[..i] + Encode(s[i..])
    {
      ghost var before := a[..i];
      EncodeFirst(s, i as nat);
      a[i] := s[i] as uint8;
      i := i + 1;
      assert a[..i] == before + EncodeChar(s[i - 1]);
    }
    if i == n { return a[..]; }
    var out := new Buffer<uint8>();
    out.PutAll(a[..i]);
    while i < n
      invariant i <= n && out.Valid() && fresh(out.Own())
      invariant Encode(s) == out.all + Encode(s[i..])
    {
      EncodeFirst(s, i as nat);
      PutChar(out, s[i]);
      i := i + 1;
    }
    bytes := out.Contents();
  }

  lemma EncodeFirst(s: string, i: nat)
    requires i < |s|
    ensures Encode(s[i..]) == EncodeChar(s[i]) + Encode(s[i + 1..])
  {
    assert s[i..][1..] == s[i + 1..];
  }

  // Writes EncodeChar(c).
  method PutChar(out: Buffer<uint8>, c: char)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + EncodeChar(c)
  {
    var n := c as uint32;
    if n < 0x80 {
      out.Put(n as uint8);
    } else if n < 0x800 {
      out.Put((0xC0 + n / 0x40) as uint8);
      out.Put((0x80 + n % 0x40) as uint8);
    } else if n < 0x1_0000 {
      out.Put((0xE0 + n / 0x1000) as uint8);
      out.Put((0x80 + (n / 0x40) % 0x40) as uint8);
      out.Put((0x80 + n % 0x40) as uint8);
    } else {
      out.Put((0xF0 + n / 0x4_0000) as uint8);
      out.Put((0x80 + (n / 0x1000) % 0x40) as uint8);
      out.Put((0x80 + (n / 0x40) % 0x40) as uint8);
      out.Put((0x80 + n % 0x40) as uint8);
    }
  }

  // How many bytes `s` takes, without making them.
  function Length(s: string): nat {
    |Encode(s)|
  } by method {
    var size := Size(s);
    var n: uint64 := 0;
    for i: uint32 := 0 to size
      invariant n as nat <= 4 * i as nat && |Encode(s)| == n as nat + |Encode(s[i..])|
    {
      EncodeFirst(s, i as nat);
      var c := s[i];
      n := n + if c < '\U{80}' then 1 else if c < '\U{800}' then 2 else if c < '\U{10000}' then 3 else 4;
    }
    return n as nat;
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
    var n := Size(bytes);
    var a := new char[n];
    var k: uint32, i: uint32 := 0, 0;
    assert a[..0] == "";
    PrependTwice("", "", DecodeFrom(bytes, 0));
    while i < n
      invariant k <= i <= n
      invariant DecodeFrom(bytes, 0) == Prepend(a[..k], DecodeFrom(bytes, i as nat))
    {
      ghost var done := a[..k];
      var c, length := bytes[i] as char, 1;   // for ASCII, the common case
      if c >= '\U{80}' {
        c, length := DecodeLong(bytes, i, n);
        if length == 0 { return Failure(InvalidSequence(i as nat)); }
      }
      PrependTwice(done, [c], DecodeFrom(bytes, i as nat + length as nat));
      a[k] := c;
      assert a[..k + 1] == done + [c];
      k, i := k + 1, i + length;
    }
    assert a[..k] + "" == a[..k];
    return Success(a[..k]);
  }

  // What takes the place of bytes that are no UTF-8.
  const Replacement: char := '\U{FFFD}'

  // For text that has to be read whatever is in it: U+FFFD for every byte that is not part of a character.
  function DecodeAllFrom(bytes: seq<uint8>, offset: nat): string
    requires offset <= |bytes|
    decreases |bytes| - offset
  {
    if offset == |bytes| then ""
    else
      match DecodeAt(bytes, offset)
      case None => [Replacement] + DecodeAllFrom(bytes, offset + 1)
      case Some((c, length)) => [c] + DecodeAllFrom(bytes, offset + length)
  }

  function DecodeAll(bytes: seq<uint8>): string {
    DecodeAllFrom(bytes, 0)
  } by method {
    var n := Size(bytes);
    var a := new char[n];
    var k: uint32, i: uint32 := 0, 0;
    assert a[..0] == "";
    while i < n
      invariant k <= i <= n
      invariant DecodeAllFrom(bytes, 0) == a[..k] + DecodeAllFrom(bytes, i as nat)
    {
      ghost var done := a[..k];
      var c, length := bytes[i] as char, 1;
      if c >= '\U{80}' {
        c, length := DecodeLong(bytes, i, n);
        if length == 0 { c, length := Replacement, 1; }
      }
      a[k] := c;
      assert a[..k + 1] == done + [c];
      assert done + ([c] + DecodeAllFrom(bytes, i as nat + length as nat)) == (done + [c]) + DecodeAllFrom(bytes, i as nat + length as nat);
      k, i := k + 1, i + length;
    }
    assert a[..k] + "" == a[..k];
    return a[..k];
  }

  // What Decode can read, DecodeAll reads in the same way.
  lemma DecodeAllOfText(bytes: seq<uint8>, offset: nat := 0)
    requires offset <= |bytes| && DecodeFrom(bytes, offset).Success?
    ensures DecodeAllFrom(bytes, offset) == DecodeFrom(bytes, offset).value
    decreases |bytes| - offset
  {
    if offset < |bytes| { DecodeAllOfText(bytes, offset + DecodeAt(bytes, offset).value.1); }
  }

  // DecodeAt in machine integers, for a character of more than one byte. No such character: length 0.
  method DecodeLong(bytes: seq<uint8>, i: uint32, n: uint32) returns (c: char, length: uint32)
    requires i < n && n as nat == |bytes| <= Most && bytes[i] >= 0x80
    ensures length == 0 ==> DecodeAt(bytes, i as nat).None?
    ensures length > 0 ==> DecodeAt(bytes, i as nat) == Some((c, length as nat))
  {
    var left, b0 := n - i, bytes[i] as uint32;
    if left < 2 || !IsContinuation(bytes[i + 1]) { return '?', 0; }
    var b1 := bytes[i + 1] as uint32 - 0x80;
    if 0xC2 <= b0 < 0xE0 { return ((b0 - 0xC0) * 0x40 + b1) as char, 2; }
    if b0 < 0xE0 || left < 3 || !IsContinuation(bytes[i + 2]) { return '?', 0; }
    var b2 := bytes[i + 2] as uint32 - 0x80;
    if b0 < 0xF0 {
      var u := (b0 - 0xE0) * 0x1000 + b1 * 0x40 + b2;
      if 0x800 <= u < 0xD800 || 0xE000 <= u { return u as char, 3; }
      return '?', 0;
    }
    if b0 >= 0xF5 || left < 4 || !IsContinuation(bytes[i + 3]) { return '?', 0; }
    var u := (b0 - 0xF0) * 0x4_0000 + b1 * 0x1000 + b2 * 0x40 + (bytes[i + 3] as uint32 - 0x80);
    if 0x1_0000 <= u < 0x11_0000 { return u as char, 4; }
    return '?', 0;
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

  // One step of DecodeFrom, given what DecodeAt returns.
  lemma DecodeFromStep(bytes: seq<uint8>, offset: nat, c: char, length: nat)
    requires offset < |bytes|
    requires DecodeAt(bytes, offset) == Some((c, length))
    ensures offset + length <= |bytes|
    ensures DecodeFrom(bytes, offset) == Prepend([c], DecodeFrom(bytes, offset + length))
  {}

  lemma DecodeFromEncode(before: seq<uint8>, s: string)
    ensures DecodeFrom(before + Encode(s), |before|) == Success(s)
    decreases |s|
  {
    hide *;
    if |s| == 0 {
      reveal Encode, DecodeFrom;
      assert before + Encode(s) == before;
    } else {
      var first := EncodeChar(s[0]);
      var rest := Encode(s[1..]);
      var bytes := before + first + rest;
      var beforeRest := before + first;
      assert before + Encode(s) == bytes by { reveal Encode; }
      assert DecodeAt(bytes, |before|) == Some((s[0], |first|)) by {
        DecodeAtEncodeChar(before, s[0], rest);
      }
      assert DecodeFrom(bytes, |beforeRest|) == Success(s[1..]) by {
        DecodeFromEncode(beforeRest, s[1..]);
      }
      DecodeFromStep(bytes, |before|, s[0], |first|);
      reveal Prepend;
      assert [s[0]] + s[1..] == s;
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
