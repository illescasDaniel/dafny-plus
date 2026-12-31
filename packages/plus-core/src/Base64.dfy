// Plus.Base64: bytes as text with 64 characters, and back: the usual form with + / =, and the one for addresses, tokens and file names. Pure and verified.
module Plus.Base64 {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format

  datatype Error =
    | InvalidCharacter(position: nat)
    // Some of the end is missing, or there are too many or too few `=`.
    | WrongLength
    // The last character says more than there are bytes for: something else made this text, or changed it.
    | WrongEnd

  function Describe(error: Error): string {
    match error
    case InvalidCharacter(position) => "not a character of base64 at position " + Format.Nat(position)
    case WrongLength => "base64 of a length that no bytes have"
    case WrongEnd => "base64 that does not end as it should"
  }

  // With + and /, and = at the end until the length can be divided by 4: "aGk=".
  function OfBytes(bytes: seq<uint8>): (r: string)
    ensures |r| == (|bytes| + 2) / 3 * 4
  { Digits(bytes, false) + Padding(|bytes|) }

  // With - and _ instead, and nothing at the end: for addresses, names of files and tokens.
  function ForUrl(bytes: seq<uint8>): (r: string)
    ensures |r| == DigitsFor(|bytes|)
  { Digits(bytes, true) }

  // What OfBytes writes, and nothing else: no spaces, no lines, and the = have to be there.
  function ToBytes(text: string): (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> OfBytes(r.value) == text
  {
    if |text| % 4 != 0 then Failure(WrongLength)
    else
      hide *;
      var bytes :- Read(text[..|text| - EqualSigns(text)], false);
      WithPadding(text, bytes, EqualSigns(text));
      Success(bytes)
  }

  // How many of the last two characters are `=`.
  function EqualSigns(text: string): (r: nat)
    ensures r <= 2 && r <= |text|
    ensures forall i | |text| - r <= i < |text| :: text[i] == '='
  { if |text| < 2 || text[|text| - 1] != '=' then 0 else if text[|text| - 2] != '=' then 1 else 2 }

  // What ForUrl writes, and nothing else.
  function FromUrl(text: string): (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> ForUrl(r.value) == text
  { Read(text, true) }

  // ToBytes reads back what OfBytes wrote, and FromUrl what ForUrl wrote.
  lemma ReadWrite(bytes: seq<uint8>)
    ensures ToBytes(OfBytes(bytes)) == Success(bytes)
    ensures FromUrl(ForUrl(bytes)) == Success(bytes)
  {
    hide SextetAt, At;
    ReadDigits(bytes, true);
    ReadDigits(bytes, false);
    var text, digits := OfBytes(bytes), Digits(bytes, false);
    if |bytes| > 0 {
      assert digits[|digits| - 1] == CharOf(SextetAt(bytes, |digits| - 1), false);
      NoEqualSign(SextetAt(bytes, |digits| - 1), false);
    }
    assert text[..|digits|] == digits;
  }

  predicate IsForUrl(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' || c == '_' }

  // So nothing in it means something in an address, a cookie, a name of a file, or a text that is cut at another character.
  lemma ForUrlIsPlain(bytes: seq<uint8>)
    ensures forall c <- ForUrl(bytes) :: IsForUrl(c)
  {
    forall k | 0 <= k < DigitsFor(|bytes|) ensures IsForUrl(ForUrl(bytes)[k]) { PlainChar(SextetAt(bytes, k)); }
  }

  lemma PlainChar(n: Sextet)
    ensures IsForUrl(CharOf(n, true))
  { reveal CharOf; }

  predicate IsForText(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "+/=" }

  // The same for OfBytes: letters, digits, + / and =.
  lemma OfBytesIsPlain(bytes: seq<uint8>)
    ensures forall c <- OfBytes(bytes) :: IsForText(c)
  {
    forall k | 0 <= k < DigitsFor(|bytes|) ensures var c := Digits(bytes, false)[k]; IsForText(c) { reveal CharOf; }
  }

  // ---------------------------------------------------------------- how

  function DigitsFor(bytes: nat): nat { (4 * bytes + 2) / 3 }

  function Padding(bytes: nat): (r: string)
    ensures |r| == (bytes + 2) / 3 * 4 - DigitsFor(bytes)
  { match bytes % 3 case 0 => "" case 1 => "==" case _ => "=" }

  lemma WithPadding(text: string, bytes: seq<uint8>, padding: nat)
    requires |text| % 4 == 0 && padding <= 2 && padding <= |text| && Digits(bytes, false) == text[..|text| - padding]
    requires forall i | |text| - padding <= i < |text| :: text[i] == '='
    ensures OfBytes(bytes) == text
  {
    hide SextetAt, At;
    PaddingIsRight(|text|, |bytes|, padding);
    var written := Digits(bytes, false) + Padding(|bytes|);
    assert |written| == |text|;
    assert written == text;
  }

  lemma PaddingIsRight(length: nat, bytes: nat, padding: nat)
    requires length % 4 == 0 && padding <= 2 && padding <= length && DigitsFor(bytes) == length - padding
    ensures |Padding(bytes)| == padding
  {}

  type Sextet = n: uint8 | n < 64

  function At(bytes: seq<uint8>, i: nat): uint8 { if i < |bytes| then bytes[i] else 0 }

  // The four values of three bytes.
  opaque function First(a: uint8): Sextet { a / 4 }
  opaque function Second(a: uint8, b: uint8): Sextet { a % 4 * 16 + b / 16 }
  opaque function Third(b: uint8, c: uint8): Sextet { b % 16 * 4 + c / 64 }
  opaque function Fourth(c: uint8): Sextet { c % 64 }

  function SextetAt(bytes: seq<uint8>, k: nat): Sextet {
    var i := k / 4 * 3;
    match k % 4
    case 0 => First(At(bytes, i))
    case 1 => Second(At(bytes, i), At(bytes, i + 1))
    case 2 => Third(At(bytes, i + 1), At(bytes, i + 2))
    case _ => Fourth(At(bytes, i + 2))
  }

  opaque function CharOf(n: Sextet, forUrl: bool): char {
    if n < 26 then (n + 65) as char
    else if n < 52 then (n + 71) as char
    else if n < 62 then (n - 4) as char
    else if n == 62 then (if forUrl then '-' else '+')
    else if forUrl then '_' else '/'
  }

  const NoDigit: uint8 := 64

  opaque function ValueOf(c: char, forUrl: bool): (r: uint8)
    ensures r <= 64
    ensures r < 64 ==> CharOf(r, forUrl) == c
  {
    reveal CharOf;
    if 'a' <= c <= 'z' then c as uint8 - 71
    else if 'A' <= c <= 'Z' then c as uint8 - 65
    else if '0' <= c <= '9' then c as uint8 + 4
    else if c == (if forUrl then '-' else '+') then 62
    else if c == (if forUrl then '_' else '/') then 63
    else NoDigit
  }

  lemma ValueOfChar(n: Sextet, forUrl: bool)
    ensures ValueOf(CharOf(n, forUrl), forUrl) == n
  { reveal CharOf, ValueOf; }

  lemma NoEqualSign(n: Sextet, forUrl: bool)
    ensures CharOf(n, forUrl) != '='
  { reveal CharOf; }

  opaque function Digits(bytes: seq<uint8>, forUrl: bool): (r: string)
    ensures |r| == DigitsFor(|bytes|)
    ensures forall k {:trigger r[k]} | 0 <= k < |r| :: r[k] == CharOf(SextetAt(bytes, k), forUrl)
  {
    seq(DigitsFor(|bytes|), k requires 0 <= k < DigitsFor(|bytes|) => CharOf(SextetAt(bytes, k), forUrl))
  } by method {
    hide SextetAt, At;
    var n := Size(bytes);
    var all := new Buffer<char>();
    var i: uint32 := 0;
    while n - i >= 3
      invariant i <= n && i % 3 == 0
      invariant all.Valid() && fresh(all.Own()) && |all.all| == i as nat / 3 * 4
      invariant forall k | 0 <= k < |all.all| :: all.all[k] == CharOf(SextetAt(bytes, k), forUrl)
    {
      reveal At;
      var a, b, c := bytes[i], bytes[i + 1], bytes[i + 2];
      FourMore(bytes, i as nat, a, b, c);
      all.Put(CharOf(First(a), forUrl));
      all.Put(CharOf(Second(a, b), forUrl));
      all.Put(CharOf(Third(b, c), forUrl));
      all.Put(CharOf(Fourth(c), forUrl));
      i := i + 3;
    }
    if n - i >= 1 {
      var a, b := bytes[i], if n - i == 2 then bytes[i + 1] else 0;
      reveal At;
      FourMore(bytes, i as nat, a, b, 0);
      all.Put(CharOf(First(a), forUrl));
      all.Put(CharOf(Second(a, b), forUrl));
      if n - i == 2 { all.Put(CharOf(Third(b, 0), forUrl)); }
    }
    r := all.Contents();
  }

  lemma FourMore(bytes: seq<uint8>, i: nat, a: uint8, b: uint8, c: uint8)
    requires i % 3 == 0 && a == At(bytes, i) && b == At(bytes, i + 1) && c == At(bytes, i + 2)
    ensures var k := i / 3 * 4;
            && SextetAt(bytes, k) == First(a) && SextetAt(bytes, k + 1) == Second(a, b)
            && SextetAt(bytes, k + 2) == Third(b, c) && SextetAt(bytes, k + 3) == Fourth(c)
  {
    var k := i / 3 * 4;
    assert k / 4 * 3 == i && (k + 1) / 4 == (k + 2) / 4 == (k + 3) / 4 == k / 4;
  }

  // The three bytes of four values.
  opaque function Byte1(a: Sextet, b: Sextet): uint8 { a * 4 + b / 16 }
  opaque function Byte2(b: Sextet, c: Sextet): uint8 { b % 16 * 16 + c / 4 }
  opaque function Byte3(c: Sextet, d: Sextet): uint8 { c % 4 * 64 + d }

  function ByteAt(text: string, forUrl: bool, j: nat): uint8
    requires AreDigits(text, forUrl)
  {
    var i := j / 3 * 4;
    match j % 3
    case 0 => Byte1(Value(text, forUrl, i), Value(text, forUrl, i + 1))
    case 1 => Byte2(Value(text, forUrl, i + 1), Value(text, forUrl, i + 2))
    case _ => Byte3(Value(text, forUrl, i + 2), Value(text, forUrl, i + 3))
  }

  predicate AreDigits(text: string, forUrl: bool) { forall i | 0 <= i < |text| :: ValueOf(text[i], forUrl) < 64 }

  function Value(text: string, forUrl: bool, i: nat): Sextet
    requires AreDigits(text, forUrl)
  { if i < |text| then ValueOf(text[i], forUrl) else 0 }

  // Whether the bits that belong to no byte are zero.
  predicate EndsRight(text: string, forUrl: bool)
    requires AreDigits(text, forUrl)
  {
    match |text| % 4
    case 2 => Value(text, forUrl, |text| - 1) % 16 == 0
    case 3 => Value(text, forUrl, |text| - 1) % 4 == 0
    case _ => true
  }

  function FirstOther(text: string, forUrl: bool, i: nat): (r: nat)
    requires i <= |text|
    ensures i <= r <= |text|
    ensures forall k | i <= k < r :: ValueOf(text[k], forUrl) < 64
    ensures r < |text| ==> ValueOf(text[r], forUrl) == 64
    decreases |text| - i
  {
    if i == |text| || ValueOf(text[i], forUrl) == 64 then i else FirstOther(text, forUrl, i + 1)
  } by method {
    var n := Size(text);
    var k := i as uint32;
    while k < n && ValueOf(text[k], forUrl) != NoDigit
      invariant i <= k as nat <= |text|
      invariant FirstOther(text, forUrl, i) == FirstOther(text, forUrl, k as nat)
      decreases n - k
    { k := k + 1; }
    return k as nat;
  }

  function Read(text: string, forUrl: bool): (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> Digits(r.value, forUrl) == text
  {
    var other := FirstOther(text, forUrl, 0);
    if other < |text| then Failure(InvalidCharacter(other))
    else if |text| % 4 == 1 then Failure(WrongLength)
    else if !EndsRight(text, forUrl) then Failure(WrongEnd)
    else
      WriteRead(text, forUrl);
      Success(Bytes(text, forUrl))
  }

  opaque function Bytes(text: string, forUrl: bool): (r: seq<uint8>)
    requires AreDigits(text, forUrl)
    ensures |r| == |text| * 3 / 4
    ensures forall j {:trigger r[j]} | 0 <= j < |r| :: r[j] == ByteAt(text, forUrl, j)
  {
    seq(|text| * 3 / 4, j requires 0 <= j < |text| * 3 / 4 => ByteAt(text, forUrl, j))
  } by method {
    var n := Size(text);
    var all := new Buffer<uint8>();
    var i: uint32 := 0;
    while n - i >= 4
      invariant i <= n && i % 4 == 0
      invariant all.Valid() && fresh(all.Own()) && |all.all| == i as nat / 4 * 3
      invariant forall k | 0 <= k < |all.all| :: all.all[k] == ByteAt(text, forUrl, k)
    {
      var a, b, c, d := ValueOf(text[i], forUrl), ValueOf(text[i + 1], forUrl), ValueOf(text[i + 2], forUrl), ValueOf(text[i + 3], forUrl);
      ghost var j := i as nat / 4 * 3;
      assert j / 3 * 4 == i as nat && (j + 1) / 3 == (j + 2) / 3 == j / 3;
      all.Put(Byte1(a, b));
      all.Put(Byte2(b, c));
      all.Put(Byte3(c, d));
      i := i + 4;
    }
    if n - i >= 2 {
      var a, b := ValueOf(text[i], forUrl), ValueOf(text[i + 1], forUrl);
      ghost var j := i as nat / 4 * 3;
      assert j / 3 * 4 == i as nat && (j + 1) / 3 == j / 3;
      all.Put(Byte1(a, b));
      if n - i == 3 { all.Put(Byte2(b, ValueOf(text[i + 2], forUrl))); }
    }
    r := all.Contents();
  }

  lemma ThereAndBack(a: uint8, b: uint8, c: uint8)
    ensures Byte1(First(a), Second(a, b)) == a
    ensures Byte2(Second(a, b), Third(b, c)) == b
    ensures Byte3(Third(b, c), Fourth(c)) == c
  { reveal First, Second, Third, Fourth, Byte1, Byte2, Byte3; }

  lemma BackAndThere(a: Sextet, b: Sextet, c: Sextet, d: Sextet)
    ensures First(Byte1(a, b)) == a
    ensures Second(Byte1(a, b), Byte2(b, c)) == b
    ensures Third(Byte2(b, c), Byte3(c, d)) == c
    ensures Fourth(Byte3(c, d)) == d
  { reveal First, Second, Third, Fourth, Byte1, Byte2, Byte3; }

  // What a last character with no bits left over says of the bytes that are not there.
  lemma NothingLeft(a: Sextet, b: Sextet, c: Sextet)
    ensures b % 16 == 0 ==> Second(Byte1(a, b), 0) == b
    ensures c % 4 == 0 ==> Third(Byte2(b, c), 0) == c
  { reveal Second, Third, Byte1, Byte2; }

  lemma ReadDigits(bytes: seq<uint8>, forUrl: bool)
    ensures Read(Digits(bytes, forUrl), forUrl) == Success(bytes)
  {
    var text := Digits(bytes, forUrl);
    forall k | 0 <= k < |text| ensures ValueOf(text[k], forUrl) == SextetAt(bytes, k) { ValueOfChar(SextetAt(bytes, k), forUrl); }
    assert AreDigits(text, forUrl);
    LastIsRight(bytes, forUrl);
    var r := Bytes(text, forUrl);
    assert |r| == |bytes|;
    forall j | 0 <= j < |bytes| ensures r[j] == bytes[j] { SameByte(bytes, forUrl, j); }
    assert r == bytes;
  }

  lemma LastIsRight(bytes: seq<uint8>, forUrl: bool)
    requires AreDigits(Digits(bytes, forUrl), forUrl)
    ensures EndsRight(Digits(bytes, forUrl), forUrl) && |Digits(bytes, forUrl)| % 4 != 1
  {
    var k := |Digits(bytes, forUrl)| - 1;
    if k >= 0 {
      ValueOfChar(SextetAt(bytes, k), forUrl);
      reveal Second, Third;
    }
  }

  lemma SameByte(bytes: seq<uint8>, forUrl: bool, j: nat)
    requires AreDigits(Digits(bytes, forUrl), forUrl) && j < |bytes|
    ensures ByteAt(Digits(bytes, forUrl), forUrl, j) == bytes[j]
  {
    var text := Digits(bytes, forUrl);
    var g := j / 3;
    ThereAndBack(At(bytes, 3 * g), At(bytes, 3 * g + 1), At(bytes, 3 * g + 2));
    var i := 4 * g;
    assert i / 4 == (i + 1) / 4 == (i + 2) / 4 == (i + 3) / 4 == g;
    assert j == 3 * g + j % 3;
    forall k | 0 <= k < |text| ensures ValueOf(text[k], forUrl) == SextetAt(bytes, k) { ValueOfChar(SextetAt(bytes, k), forUrl); }
  }

  lemma WriteRead(text: string, forUrl: bool)
    requires AreDigits(text, forUrl) && |text| % 4 != 1 && EndsRight(text, forUrl)
    ensures Digits(Bytes(text, forUrl), forUrl) == text
  {
    var bytes := Bytes(text, forUrl);
    var r := Digits(bytes, forUrl);
    assert |r| == |text|;
    forall k | 0 <= k < |text| ensures r[k] == text[k] { SameSextet(text, forUrl, k); }
    assert r == text;
  }

  lemma SameSextet(text: string, forUrl: bool, k: nat)
    requires AreDigits(text, forUrl) && |text| % 4 != 1 && EndsRight(text, forUrl)
    requires k < |text|
    ensures SextetAt(Bytes(text, forUrl), k) == ValueOf(text[k], forUrl)
  {
    var bytes := Bytes(text, forUrl);
    var g := k / 4;
    var i := 4 * g;
    var a, b, c, d := Value(text, forUrl, i), Value(text, forUrl, i + 1), Value(text, forUrl, i + 2), Value(text, forUrl, i + 3);
    BackAndThere(a, b, c, d);
    var j := 3 * g;
    assert (j + 1) / 3 == (j + 2) / 3 == g && j / 3 == g;
    assert At(bytes, j) == Byte1(a, b);
    if i + 3 < |text| {
      assert At(bytes, j + 1) == Byte2(b, c) && At(bytes, j + 2) == Byte3(c, d);
    } else if i + 2 < |text| {
      NothingLeft(a, b, c);
      assert |bytes| == j + 2;
      assert At(bytes, j + 1) == Byte2(b, c) && At(bytes, j + 2) == 0;
    } else {
      NothingLeft(a, b, c);
      assert |bytes| == j + 1;
      assert At(bytes, j + 1) == 0;
    }
    assert k == 4 * g + k % 4;
  }
}
