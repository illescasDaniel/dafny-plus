// Plus.Parse: text to numbers, with errors that say where parsing stopped.
// Pure and verified. The way back is Plus.Format, with lemmas that connect the two.
module Plus.Parse {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Text
  import Std.Arithmetic.Mul

  datatype Error =
    // There was nothing to parse (an empty text, or only a sign).
    | Empty
    // The character at `position` cannot be part of the value.
    | InvalidCharacter(position: nat)
    // A number, but outside the limits asked for.
    | OutOfRange

  // ---------------------------------------------------------------- digits

  // The base of a positional number system; the digits above 9 are the letters a to z.
  type Radix = r: nat | 2 <= r <= 36 witness 10

  predicate IsDigit(c: char) {
    '0' <= c <= '9'
  }

  function DigitValue(c: char): (n: nat)
    requires IsDigit(c)
    ensures n < 10
  {
    c as int - '0' as int
  }

  // The value of a digit or letter, of either case.
  function DigitOf(c: char): (r: Option<nat>)
    ensures r.Some? ==> r.value < 36
    ensures IsDigit(c) ==> r == Some(DigitValue(c))
  {
    if IsDigit(c) then Some(DigitValue(c))
    else if 'a' <= c <= 'z' then Some(c as int - 'a' as int + 10)
    else if 'A' <= c <= 'Z' then Some(c as int - 'A' as int + 10)
    else None
  }

  predicate IsDigitIn(c: char, radix: Radix) {
    match DigitOf(c)
    case Some(value) => value < radix
    case None => false
  }

  // The predicate "is a digit in this radix". A named function, so that every use denotes the same value.
  function DigitsOf(radix: Radix): char -> bool {
    (c: char) => IsDigitIn(c, radix)
  }

  function Power(base: nat, exponent: nat): (p: nat)
    ensures base > 0 ==> p > 0
  {
    if exponent == 0 then 1 else base * Power(base, exponent - 1)
  } by method {
    if exponent == 0 { return 1; }
    var half := Power(base, exponent / 2);
    PowerAdd(base, exponent / 2, exponent / 2);
    if exponent % 2 == 0 { return half * half; }
    return base * (half * half);
  }

  // The number written by a text of digits ("" is 0).
  function ValueIn(digits: string, radix: Radix): nat
    requires forall c <- digits :: IsDigitIn(c, radix)
  {
    if |digits| == 0 then 0
    else
      var last := digits[|digits| - 1];
      assert last in digits && IsDigitIn(last, radix);
      ValueIn(digits[..|digits| - 1], radix) * radix + DigitOf(last).value
  } by method {
    // Long texts are cut in halves: digit by digit, a number of a million digits takes minutes.
    if |digits| > 64 {
      var middle := |digits| / 2;
      assert digits == digits[..middle] + digits[middle..];
      ValueOfConcat(digits[..middle], digits[middle..], radix);
      var high := ValueIn(digits[..middle], radix);
      var low := ValueIn(digits[middle..], radix);
      return high * Power(radix, |digits| - middle) + low;
    }
    var n := 0;
    for i := 0 to |digits|
      invariant n == ValueIn(digits[..i], radix)
    {
      assert digits[..i + 1][..i] == digits[..i] && digits[i] in digits;
      n := n * radix + DigitOf(digits[i]).value;
    }
    assert digits[..|digits|] == digits;
    return n;
  }

  // ---------------------------------------------------------------- numbers

  // A natural number: one or more digits of the radix, nothing else. NatIn("ff", 16) == Success(255).
  function NatIn(s: string, radix: Radix): (r: Result<nat, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s| && !IsDigitIn(s[r.error.position], radix)
    ensures r.Failure? ==> !r.error.OutOfRange?
    ensures r.Success? <==> |s| > 0 && forall c <- s :: IsDigitIn(c, radix)
    ensures r.Success? ==> r.value == ValueIn(s, radix)
  {
    if |s| == 0 then Failure(Empty)
    else
      var end := Text.SkipWhile(s, 0, DigitsOf(radix));
      if end < |s| then
        assert s[end] in s;
        Failure(InvalidCharacter(end))
      else
        assert forall c <- s :: DigitsOf(radix)(c);
        Success(ValueIn(s, radix))
  }

  // A natural number in decimal ("007" is 7; "+7", " 7" and "" fail).
  function Nat(s: string): (r: Result<nat, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
    ensures r.Failure? ==> !r.error.OutOfRange?
  {
    NatIn(s, 10)
  }

  // An integer: an optional '-' followed by one or more digits.
  function IntIn(s: string, radix: Radix): (r: Result<int, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
    ensures r.Failure? ==> !r.error.OutOfRange?
  {
    if |s| > 0 && s[0] == '-' then
      match NatIn(s[1..], radix)
      case Success(n) => Success(-(n as int))
      case Failure(InvalidCharacter(position)) => Failure(InvalidCharacter(position + 1))
      case Failure(error) => Failure(error)
    else
      match NatIn(s, radix)
      case Success(n) => Success(n as int)
      case Failure(error) => Failure(error)
  }

  // An integer in decimal.
  function Int(s: string): (r: Result<int, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
    ensures r.Failure? ==> !r.error.OutOfRange?
  {
    IntIn(s, 10)
  }

  // An integer in decimal, from `low` to `high`, both included.
  function IntBetween(s: string, low: int, high: int): (r: Result<int, Error>)
    ensures r.Success? ==> low <= r.value <= high && Int(s) == r
  {
    var n :- Int(s);
    if low <= n <= high then Success(n) else Failure(OutOfRange)
  }

  // The bounded integers of Std.BoundedInts.
  function UInt8(s: string): Result<uint8, Error> {
    var n :- IntBetween(s, 0, UINT8_MAX as int);
    Success(n as uint8)
  }

  function UInt16(s: string): Result<uint16, Error> {
    var n :- IntBetween(s, 0, UINT16_MAX as int);
    Success(n as uint16)
  }

  function UInt32(s: string): Result<uint32, Error> {
    var n :- IntBetween(s, 0, UINT32_MAX as int);
    Success(n as uint32)
  }

  function UInt64(s: string): Result<uint64, Error> {
    var n :- IntBetween(s, 0, UINT64_MAX as int);
    Success(n as uint64)
  }

  function Int32(s: string): Result<int32, Error> {
    var n :- IntBetween(s, INT32_MIN as int, INT32_MAX as int);
    Success(n as int32)
  }

  function Int64(s: string): Result<int64, Error> {
    var n :- IntBetween(s, INT64_MIN as int, INT64_MAX as int);
    Success(n as int64)
  }

  // "true" or "false", nothing else.
  function Bool(s: string): Result<bool, Error> {
    if s == "true" then Success(true)
    else if s == "false" then Success(false)
    else if |s| == 0 then Failure(Empty)
    else Failure(InvalidCharacter(0))
  }

  // ---------------------------------------------------------------- lemmas

  lemma PowerAdd(base: nat, a: nat, b: nat)
    ensures Power(base, a + b) == Power(base, a) * Power(base, b)
  {
    if a > 0 {
      PowerAdd(base, a - 1, b);
      assert Power(base, a + b) == base * (Power(base, a - 1) * Power(base, b));
      assert base * (Power(base, a - 1) * Power(base, b)) == (base * Power(base, a - 1)) * Power(base, b);
    }
  }

  // Writing digits after others shifts the first ones.
  lemma ValueOfConcat(a: string, b: string, radix: Radix)
    requires forall c <- a + b :: IsDigitIn(c, radix)
    ensures (forall c <- a :: IsDigitIn(c, radix)) && (forall c <- b :: IsDigitIn(c, radix))
    ensures ValueIn(a + b, radix) == ValueIn(a, radix) * Power(radix, |b|) + ValueIn(b, radix)
  {
    assert forall c <- a :: c in a + b;
    assert forall c <- b :: c in a + b;
    if |b| == 0 {
      assert a + b == a;
    } else {
      assert b[|b| - 1] in b;
      var init, last := b[..|b| - 1], DigitOf(b[|b| - 1]).value;
      assert (a + b)[..|a + b| - 1] == a + init;
      assert forall c <- a + init :: c in a + b;
      ValueOfConcat(a, init, radix);
      var x, p, y := ValueIn(a, radix), Power(radix, |init|), ValueIn(init, radix);
      assert (a + b)[|a + b| - 1] == b[|b| - 1];
      ShiftAndAdd(x, p, y, radix, last);
    }
  }

  lemma ShiftAndAdd(x: nat, p: nat, y: nat, radix: nat, last: nat)
    ensures (x * p + y) * radix + last == x * (radix * p) + (y * radix + last)
  {
    Mul.LemmaMulIsDistributiveAddOtherWay(radix, x * p, y);
    Mul.LemmaMulIsAssociative(x, p, radix);
    Mul.LemmaMulIsCommutative(p, radix);
  }

  // Appending a digit multiplies by the radix and adds it.
  lemma NatInAppendDigit(s: string, digit: char, radix: Radix)
    requires NatIn(s, radix).Success? && IsDigitIn(digit, radix)
    ensures NatIn(s + [digit], radix) == Success(NatIn(s, radix).value * radix + DigitOf(digit).value)
  {
    var t := s + [digit];
    assert t[..|t| - 1] == s;
    assert forall c <- t :: c in s || c == digit;
  }

  // A single digit parses to its value.
  lemma NatInOfDigit(digit: char, radix: Radix)
    requires IsDigitIn(digit, radix)
    ensures NatIn([digit], radix) == Success(DigitOf(digit).value)
  {
    var s := [digit];
    assert s[..0] == "";
    assert ValueIn(s, radix) == ValueIn(s[..0], radix) * radix + DigitOf(digit).value;
  }

  // Leading zeros do not change a number.
  lemma ValueOfZeros(count: nat, digits: string, radix: Radix)
    requires forall c <- digits :: IsDigitIn(c, radix)
    ensures forall c <- Text.Repeat('0', count) + digits :: IsDigitIn(c, radix)
    ensures ValueIn(Text.Repeat('0', count) + digits, radix) == ValueIn(digits, radix)
  {
    var zeros := Text.Repeat('0', count);
    assert forall c <- zeros + digits :: IsDigitIn(c, radix);
    ValueOfConcat(zeros, digits, radix);
    if count > 0 {
      var fewer := Text.Repeat('0', count - 1);
      assert zeros[..count - 1] == fewer;
      ValueOfZeros(count - 1, "", radix);
      assert fewer + "" == fewer;
    }
  }

  // Int agrees with Nat on unsigned text and negates after a minus sign.
  lemma IntOfNat(s: string)
    requires Nat(s).Success?
    ensures Int(s) == Success(Nat(s).value as int)
    ensures Int("-" + s) == Success(-(Nat(s).value as int))
  {
    IntInOfNat(s, 10);
  }

  lemma IntInOfNat(s: string, radix: Radix)
    requires NatIn(s, radix).Success?
    ensures IntIn(s, radix) == Success(NatIn(s, radix).value as int)
    ensures IntIn("-" + s, radix) == Success(-(NatIn(s, radix).value as int))
  {
    assert s[0] in s;
    assert ("-" + s)[1..] == s;
  }
}
