// Plus.Hex: bytes to hexadecimal text and back. Pure and verified.
module Plus.Hex {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Parse
  import Text

  datatype Error =
    // A byte takes two digits.
    | OddLength
    | InvalidCharacter(position: nat)

  function Describe(error: Error): string {
    match error
    case OddLength => "an odd number of hexadecimal digits"
    case InvalidCharacter(position) => "not a hexadecimal digit at position " + Format.Nat(position)
  }

  // Two lower-case digits per byte: OfBytes([0, 255]) == "00ff".
  opaque function OfBytes(bytes: seq<uint8>): (r: string)
    ensures |r| == 2 * |bytes|
    ensures forall i {:trigger bytes[i]} | 0 <= i < |bytes| :: r[2 * i] == HighDigit(bytes[i]) && r[2 * i + 1] == LowDigit(bytes[i])
  {
    seq(2 * |bytes|, i requires 0 <= i < 2 * |bytes| => DigitAt(bytes, i))
  } by method {
    var n := Size(bytes);
    var digits := new Buffer<char>();
    for i: uint32 := 0 to n
      invariant digits.Valid() && fresh(digits.Own()) && |digits.all| == 2 * i as nat
      invariant forall k | 0 <= k < 2 * i as nat :: digits.all[k] == DigitAt(bytes, k)
    {
      var b := bytes[i];
      DigitsOfByte(b);
      assert DigitAt(bytes, 2 * i as nat) == HighDigit(b) && DigitAt(bytes, 2 * i as nat + 1) == LowDigit(b);
      digits.Put(SmallDigit(b / 16));
      digits.Put(SmallDigit(b % 16));
    }
    r := digits.Contents();
  }

  function DigitAt(bytes: seq<uint8>, i: nat): char
    requires i < 2 * |bytes|
  {
    if i % 2 == 0 then HighDigit(bytes[i / 2]) else LowDigit(bytes[i / 2])
  }

  // The digit of a machine integer.
  function SmallDigit(n: uint8): char
    requires n < 16
  {
    if n < 10 then (n + 48) as char else (n + 87) as char
  }

  lemma DigitsOfByte(b: uint8)
    ensures HighDigit(b) == SmallDigit(b / 16) && LowDigit(b) == SmallDigit(b % 16)
  {
    reveal HighDigit, LowDigit;
  }

  opaque function HighDigit(b: uint8): char {
    Format.DigitChar(b as nat / 16)
  }

  opaque function LowDigit(b: uint8): char {
    Format.DigitChar(b as nat % 16)
  }

  // The byte written by two digits.
  opaque function ByteOf(high: char, low: char): uint8
    requires Parse.IsDigitIn(high, 16) && Parse.IsDigitIn(low, 16)
  {
    (Parse.DigitOf(high).value * 16 + Parse.DigitOf(low).value) as uint8
  }

  // Digits of either case.
  function ToBytes(s: string): (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> 2 * |r.value| == |s|
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
  {
    var end := Text.SkipWhile(s, 0, Parse.DigitsOf(16));
    if end < |s| then Failure(InvalidCharacter(end))
    else if |s| % 2 == 1 then Failure(OddLength)
    else
      assert forall i | 0 <= i < |s| :: Parse.DigitsOf(16)(s[i]) && Parse.IsDigitIn(s[i], 16);
      Success(BytesOfDigits(s))
  }

  // A byte for every two digits.
  opaque function BytesOfDigits(s: string): (bytes: seq<uint8>)
    requires |s| % 2 == 0 && forall i | 0 <= i < |s| :: Parse.IsDigitIn(s[i], 16)
    ensures |bytes| == |s| / 2
    ensures forall i {:trigger bytes[i]} | 0 <= i < |bytes| :: bytes[i] == ByteOf(s[2 * i], s[2 * i + 1])
  {
    seq(|s| / 2, i requires 0 <= i < |s| / 2 => ByteOf(s[2 * i], s[2 * i + 1]))
  } by method {
    var n := Size(s);
    var all := new Buffer<uint8>();
    var i: uint32 := 0;
    while i < n
      invariant i <= n && i % 2 == 0
      invariant all.Valid() && fresh(all.Own()) && |all.all| == i as nat / 2
      invariant forall k {:trigger all.all[k]} | 0 <= k < i as nat / 2 :: all.all[k] == ByteOf(s[2 * k], s[2 * k + 1])
    {
      ByteOfSmall(s[i], s[i + 1]);
      all.Put(SmallValue(s[i]) * 16 + SmallValue(s[i + 1]));
      i := i + 2;
    }
    bytes := all.Contents();
  }

  // The value of a digit as a machine integer.
  function SmallValue(c: char): (n: uint8)
    requires Parse.IsDigitIn(c, 16)
    ensures n < 16 && Parse.DigitOf(c) == Some(n as nat)
  {
    if c <= '9' then c as uint8 - 48 else if c <= 'F' then c as uint8 - 55 else c as uint8 - 87
  }

  lemma ByteOfSmall(high: char, low: char)
    requires Parse.IsDigitIn(high, 16) && Parse.IsDigitIn(low, 16)
    ensures ByteOf(high, low) == SmallValue(high) * 16 + SmallValue(low)
  {
    reveal ByteOf;
  }

  lemma ByteOfDigits(b: uint8)
    ensures Parse.IsDigitIn(HighDigit(b), 16) && Parse.IsDigitIn(LowDigit(b), 16)
    ensures ByteOf(HighDigit(b), LowDigit(b)) == b
  {
    reveal HighDigit, LowDigit, ByteOf;
    var n := b as nat;
    assert Parse.DigitOf(HighDigit(b)) == Some(n / 16) && Parse.DigitOf(LowDigit(b)) == Some(n % 16);
    assert n / 16 * 16 + n % 16 == n;
  }

  lemma OfBytesIsDigits(bytes: seq<uint8>, k: nat)
    requires k < 2 * |bytes|
    ensures Parse.IsDigitIn(OfBytes(bytes)[k], 16)
  {
    var i := k / 2;
    ByteOfDigits(bytes[i]);
    assert k == 2 * i || k == 2 * i + 1;
  }

  lemma BytesOfDigitsOfBytes(bytes: seq<uint8>)
    requires forall i | 0 <= i < |OfBytes(bytes)| :: Parse.IsDigitIn(OfBytes(bytes)[i], 16)
    ensures BytesOfDigits(OfBytes(bytes)) == bytes
  {
    var s := OfBytes(bytes);
    var r := BytesOfDigits(s);
    forall i | 0 <= i < |bytes|
      ensures r[i] == bytes[i]
    {
      ByteOfDigits(bytes[i]);
    }
  }

  // ToBytes reads back what OfBytes wrote.
  lemma ToBytesOfBytes(bytes: seq<uint8>)
    ensures ToBytes(OfBytes(bytes)) == Success(bytes)
  {
    var s := OfBytes(bytes);
    forall k | 0 <= k < |s| ensures Parse.IsDigitIn(s[k], 16) {
      OfBytesIsDigits(bytes, k);
    }
    BytesOfDigitsOfBytes(bytes);
  }
}
