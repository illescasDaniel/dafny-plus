// Plus.Parse: text to numbers, with errors that say where parsing stopped.
// Pure and verified.
module Plus.Parse {
  import opened Std.Wrappers

  datatype Error =
    // There was nothing to parse (an empty text, or only a sign).
    | Empty
    // The character at `position` cannot be part of the value.
    | InvalidCharacter(position: nat)

  predicate IsDigit(c: char) {
    '0' <= c <= '9'
  }

  function DigitValue(c: char): (n: nat)
    requires IsDigit(c)
    ensures n < 10
  {
    c as int - '0' as int
  }

  // Position of the first character that is not a decimal digit.
  function FirstNonDigit(s: string): (r: Option<nat>)
    ensures r.Some? ==> r.value < |s| && !IsDigit(s[r.value]) && forall i | 0 <= i < r.value :: IsDigit(s[i])
    ensures r.None? ==> forall i | 0 <= i < |s| :: IsDigit(s[i])
  {
    if |s| == 0 then None
    else if !IsDigit(s[|s| - 1]) && FirstNonDigit(s[..|s| - 1]).None? then Some(|s| - 1)
    else FirstNonDigit(s[..|s| - 1])
  }

  // The number written by a text of decimal digits ("" is 0).
  function ValueOfDigits(digits: string): nat
    requires forall i | 0 <= i < |digits| :: IsDigit(digits[i])
  {
    if |digits| == 0 then 0
    else ValueOfDigits(digits[..|digits| - 1]) * 10 + DigitValue(digits[|digits| - 1])
  }

  // A natural number in decimal: one or more digits, nothing else ("007" is 7; "+7", " 7" and "" fail).
  function Nat(s: string): (r: Result<nat, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
  {
    if |s| == 0 then Failure(Empty)
    else
      match FirstNonDigit(s)
      case Some(position) => Failure(InvalidCharacter(position))
      case None => Success(ValueOfDigits(s))
  }

  // An integer in decimal: an optional '-' followed by one or more digits.
  function Int(s: string): (r: Result<int, Error>)
    ensures r.Failure? && r.error.InvalidCharacter? ==> r.error.position < |s|
  {
    if |s| > 0 && s[0] == '-' then
      match Nat(s[1..])
      case Success(n) => Success(-(n as int))
      case Failure(Empty) => Failure(Empty)
      case Failure(InvalidCharacter(position)) => Failure(InvalidCharacter(position + 1))
    else
      match Nat(s)
      case Success(n) => Success(n as int)
      case Failure(error) => Failure(error)
  }

  // "true" or "false", nothing else.
  function Bool(s: string): Result<bool, Error> {
    if s == "true" then Success(true)
    else if s == "false" then Success(false)
    else if |s| == 0 then Failure(Empty)
    else Failure(InvalidCharacter(0))
  }

  // ---------------------------------------------------------------- lemmas

  // Appending a digit multiplies by ten and adds it.
  lemma NatAppendDigit(s: string, digit: char)
    requires Nat(s).Success? && IsDigit(digit)
    ensures Nat(s + [digit]) == Success(Nat(s).value * 10 + DigitValue(digit))
  {
    var t := s + [digit];
    assert t[..|t| - 1] == s;
    assert forall i | 0 <= i < |t| :: IsDigit(t[i]);
  }

  // A single digit parses to its value.
  lemma NatOfDigit(digit: char)
    requires IsDigit(digit)
    ensures Nat([digit]) == Success(DigitValue(digit))
  {
    var s := [digit];
    assert s[..0] == "";
    assert ValueOfDigits(s[..0]) == 0;
    assert ValueOfDigits(s) == ValueOfDigits(s[..0]) * 10 + DigitValue(digit);
  }

  // Int agrees with Nat on unsigned text and negates after a minus sign.
  lemma IntOfNat(s: string)
    requires Nat(s).Success?
    ensures Int(s) == Success(Nat(s).value as int)
    ensures Int("-" + s) == Success(-(Nat(s).value as int))
  {
    assert ("-" + s)[1..] == s;
  }
}
