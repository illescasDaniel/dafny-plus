// Plus.Hex: bytes to hexadecimal text and back. Pure and verified.
module Plus.Hex {
  import opened Std.Wrappers
  import opened Std.BoundedInts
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
    seq(2 * |bytes|, i requires 0 <= i < 2 * |bytes| =>
      if i % 2 == 0 then HighDigit(bytes[i / 2]) else LowDigit(bytes[i / 2]))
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
