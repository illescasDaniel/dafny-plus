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
  } by method {
    if radix == 10 { return IsDigit(c); }
    return SmallDigit(c) < radix as uint32;
  }

  // The value of a digit or letter in a machine integer; 36 for other characters.
  function SmallDigit(c: char): (n: uint32)
    ensures n as nat == match DigitOf(c) case Some(value) => value case None => 36
  {
    if IsDigit(c) then c as uint32 - '0' as uint32
    else if 'a' <= c <= 'z' then c as uint32 - 'a' as uint32 + 10
    else if 'A' <= c <= 'Z' then c as uint32 - 'A' as uint32 + 10
    else 36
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
    // A machine integer for as long as another digit fits in it, and that is all for most numbers.
    var size, i: uint32, small: uint64, r := |digits| as uint32, 0, 0, radix as uint64;
    while i < size && small <= 0x0700_0000_0000_0000
      invariant i <= size && small as nat == ValueIn(digits[..i], radix)
    {
      ValueStep(digits, i as nat, radix);
      assert small as nat * radix <= 0x0700_0000_0000_0000 * 36 by {
        Mul.LemmaMulUpperBound(small as nat, 0x0700_0000_0000_0000, radix, 36);
      }
      small := small * r + SmallDigit(digits[i]) as uint64;
      i := i + 1;
    }
    var n := small as nat;
    while i < size
      invariant i <= size && n == ValueIn(digits[..i], radix)
    {
      ValueStep(digits, i as nat, radix);
      n := n * radix + SmallDigit(digits[i]) as nat;
      i := i + 1;
    }
    assert digits[..|digits|] == digits;
    return n;
  }

  lemma ValueStep(digits: string, i: nat, radix: Radix)
    requires i < |digits| && forall c <- digits :: IsDigitIn(c, radix)
    ensures DigitOf(digits[i]).Some? && forall c <- digits[..i + 1] :: IsDigitIn(c, radix)
    ensures ValueIn(digits[..i + 1], radix) == ValueIn(digits[..i], radix) * radix + DigitOf(digits[i]).value
  {
    assert digits[..i + 1][..i] == digits[..i] && digits[i] in digits;
    assert forall c <- digits[..i + 1] :: c in digits;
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
  } by method {
    if |s| > 64 {
      // Too long for the limits? Known without computing the number, which is slow for a hostile text.
      var start := if s[0] == '-' then 1 else 0;
      var digits := s[start..];
      assert start == 0 ==> digits == s;
      var end := Text.SkipWhile(digits, 0, DigitsOf(10));
      if end == |digits| {
        assert forall c <- digits :: DigitsOf(10)(c) && IsDigitIn(c, 10);
        var zeros := Text.SkipWhile(digits, 0, Text.IsChar('0'));
        var significant := digits[zeros..];
        ValueWithoutZeros(digits, zeros);
        var width := DigitsNeeded(if low < 0 then -low else low, if high < 0 then -high else high);
        if |significant| > width {
          ValueAtLeast(significant);
          PowerMonotone(10, width, |significant| - 1);
          return Failure(OutOfRange);
        }
        var size := ValueIn(significant, 10);
        var value: int := if start == 1 then -(size as int) else size;
        return if low <= value <= high then Success(value) else Failure(OutOfRange);
      }
    }
    var n := Int(s);
    if n.Failure? { return n; }
    return if low <= n.value <= high then n else Failure(OutOfRange);
  }

  // Some number of digits that is enough for both.
  method DigitsNeeded(a: nat, b: nat) returns (width: nat)
    ensures a < Power(10, width) && b < Power(10, width)
  {
    width := 1;
    var p := 10;
    assert Power(10, 1) == 10 * Power(10, 0);
    while p <= a || p <= b
      invariant p == Power(10, width) && p > 0
      decreases a + b - p
    {
      width, p := width + 1, 10 * p;
    }
  }

  // A decimal number times ten `places` times: Decimal("12.5", 2) == Success(1250). For amounts kept as a
  // whole number of cents and the like. At most `places` digits after the point, and one at least.
  function Decimal(s: string, places: nat): (r: Result<int, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
    ensures r.Failure? ==> !r.error.OutOfRange?
  {
    if |s| > 0 && s[0] == '-' then
      match DecimalSize(s, 1, places)
      case Success(n) => Success(-(n as int))
      case Failure(error) => Failure(error)
    else
      match DecimalSize(s, 0, places)
      case Success(n) => Success(n as int)
      case Failure(error) => Failure(error)
  }

  // The number from `start` on, without a sign.
  function DecimalSize(s: string, start: nat, places: nat): (r: Result<nat, Error>)
    requires start <= |s|
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
    ensures r.Failure? ==> !r.error.OutOfRange?
  {
    var point := Text.SkipWhile(s, start, DigitsOf(10));
    if point == start then (if point == |s| then Failure(Empty) else Failure(InvalidCharacter(point)))
    else if point == |s| then
      Success(ValueOfParts(s[start..point], "", places))
    else if s[point] != '.' || places == 0 then Failure(InvalidCharacter(point))
    else
      var end := Text.SkipWhile(s, point + 1, DigitsOf(10));
      if end - (point + 1) > places then Failure(InvalidCharacter(point + 1 + places))
      else if end < |s| then Failure(InvalidCharacter(end))
      else if end == point + 1 then Failure(Empty)
      else Success(ValueOfParts(s[start..point], s[point + 1..end], places))
  }

  function ValueOfParts(whole: string, fraction: string, places: nat): nat
    requires |fraction| <= places
    requires forall i | 0 <= i < |whole| :: DigitsOf(10)(whole[i])
    requires forall i | 0 <= i < |fraction| :: DigitsOf(10)(fraction[i])
  {
    var digits := whole + fraction + Text.Repeat('0', places - |fraction|);
    assert forall i | 0 <= i < |digits| :: IsDigitIn(digits[i], 10) by {
      forall i | 0 <= i < |digits| ensures IsDigitIn(digits[i], 10) {
        if i < |whole| { assert DigitsOf(10)(whole[i]); }
        else if i < |whole| + |fraction| { assert DigitsOf(10)(fraction[i - |whole|]); }
        else { assert digits[i] == '0'; }
      }
    }
    ValueIn(digits, 10)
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

  // ---------------------------------------------------------------- errors as text

  // As Plus.Format writes it, which needs this module.
  function Digits(n: nat): string { (if n < 10 then "" else Digits(n / 10)) + ["0123456789"[n % 10]] }

  function Describe(error: Error): string {
    match error
    case Empty => "a number or value is missing"
    case InvalidCharacter(position) => "unexpected character at position " + Digits(position)
    case OutOfRange => "out of range"
  }

  // ---------------------------------------------------------------- lemmas

  // Without a zero in front, a number has at least the size that its digits say.
  lemma ValueAtLeast(digits: string)
    requires |digits| > 0 && digits[0] != '0' && forall c <- digits :: IsDigitIn(c, 10)
    ensures ValueIn(digits, 10) >= Power(10, |digits| - 1)
  {
    var init := digits[..|digits| - 1];
    assert digits[|digits| - 1] in digits && digits[0] in digits;
    if |digits| == 1 {
      assert init == "";
      assert DigitOf(digits[0]).value > 0;
    } else {
      assert init[0] == digits[0];
      ValueAtLeast(init);
      assert Power(10, |digits| - 1) == 10 * Power(10, |init| - 1);
    }
  }

  lemma PowerMonotone(base: nat, a: nat, b: nat)
    requires base > 0 && a <= b
    ensures Power(base, a) <= Power(base, b)
    decreases b
  {
    if a < b {
      PowerMonotone(base, a, b - 1);
      Mul.LemmaMulIncreases(base, Power(base, b - 1));
    }
  }

  // The zeros in front of a number can be cut off.
  lemma ValueWithoutZeros(digits: string, zeros: nat)
    requires zeros <= |digits| && forall c <- digits :: IsDigitIn(c, 10)
    requires forall k | 0 <= k < zeros :: digits[k] == '0'
    ensures forall c <- digits[zeros..] :: IsDigitIn(c, 10)
    ensures ValueIn(digits[zeros..], 10) == ValueIn(digits, 10)
  {
    assert forall c <- digits[zeros..] :: c in digits;
    assert digits == Text.Repeat('0', zeros) + digits[zeros..];
    ValueOfZeros(zeros, digits[zeros..], 10);
  }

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
