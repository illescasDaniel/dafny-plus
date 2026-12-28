// Plus.Format: numbers to text, and simple templates. Pure and verified.
// Plus.Parse reads back what the number functions write (lemmas ParseNat, ParseInt).
module Plus.Format {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Parse
  import Text
  import Std.Arithmetic.DivMod
  import Std.Arithmetic.Mul

  datatype Error =
    // The template mentions a name that has no value.
    | UnknownName(name: string)
    // A '{' or '}' at `position` without its counterpart. Write "{{" and "}}" for the characters themselves.
    | UnmatchedBrace(position: nat)

  // ---------------------------------------------------------------- numbers

  // The digit with this value: 0 to 9, then a to z.
  function DigitChar(value: nat): (c: char)
    requires value < 36
    ensures Parse.DigitOf(c) == Some(value)
    ensures c == '0' <==> value == 0
  {
    if value < 10 then ('0' as int + value) as char else ('a' as int + value - 10) as char
  }

  // The same for the machine integers in the loops below, where it is much faster.
  function Digit(value: uint64): (c: char)
    requires value < 36
    ensures c == DigitChar(value as nat)
  {
    if value < 10 then '0' + value as char else 'W' + value as char   // 'W' is 10 before 'a'
  }

  // Is this number a machine integer, with some room to spare? Two factors, because .NET would read a longer literal from its text, every time.
  predicate IsSmall(n: nat) {
    n <= 0x7FFF_FFFF * 0x7FFF_FFFF
  }

  // The last `width` digits of `n`, with leading zeros: Fixed(7, 3) == "007", Fixed(1234, 2) == "34".
  function FixedIn(n: nat, width: nat, radix: Parse.Radix): (r: string)
    ensures |r| == width
    ensures forall c <- r :: Parse.IsDigitIn(c, radix)
    decreases width
  {
    if width == 0 then ""
    else
      QuotientBounds(n, radix);
      FixedIn(n / radix, width - 1, radix) + [DigitChar(n % radix)]
  } by method {
    // Large widths are cut in halves, like Parse.ValueIn and for the same reason.
    if width > 64 {
      var low := width / 2;
      FixedInHalves(n, width - low, low, radix);
      var p := Parse.Power(radix, low);
      QuotientBounds(n, p);
      return FixedIn(n / p, width - low, radix) + FixedIn(n % p, low, radix);
    }
    var a := new char[width];
    ghost var done: string := "";
    if IsSmall(n) {
      var i, rest, r := width as uint32, n as uint64, radix as uint64;
      while i > 0
        invariant i as int <= width && |done| == width - i as int
        invariant forall k | i as int <= k < width :: a[k] == done[k - i as int]
        invariant FixedIn(n, width, radix) == FixedIn(rest as nat, i as nat, radix) + done
      {
        QuotientBounds(rest as nat, radix);
        ghost var digit := DigitChar(rest as nat % radix);
        assert FixedIn(rest as nat, i as nat, radix) + done
            == FixedIn(rest as nat / radix, i as nat - 1, radix) + ([digit] + done);
        i := i - 1;
        a[i] := Digit(rest % r);
        rest := rest / r;
        done := [digit] + done;
      }
      assert a[..] == done;
      return a[..];
    }
    var i: nat, rest: nat := width, n;
    while i > 0
      invariant 0 <= i <= width && |done| == width - i
      invariant forall k | i <= k < width :: a[k] == done[k - i]
      invariant FixedIn(n, width, radix) == FixedIn(rest, i, radix) + done
    {
      QuotientBounds(rest, radix);
      ghost var digit := DigitChar(rest % radix);
      assert FixedIn(rest, i, radix) + done == FixedIn(rest / radix, i - 1, radix) + ([digit] + done);
      i := i - 1;
      a[i] := DigitChar(rest % radix);
      rest := rest / radix;
      done := [digit] + done;
    }
    assert a[..] == done;
    return a[..];
  }

  function Fixed(n: nat, width: nat): (r: string)
    ensures |r| == width
  {
    FixedIn(n, width, 10)
  }

  // A natural number, without leading zeros: NatIn(255, 16) == "ff".
  function NatIn(n: nat, radix: Parse.Radix): (r: string)
    ensures |r| >= 1
    ensures forall c <- r :: Parse.IsDigitIn(c, radix)
    ensures n > 0 ==> r[0] != '0'
    ensures n == 0 ==> r == "0"
    decreases n
  {
    if n < radix then [DigitChar(n)]
    else
      QuotientBounds(n, radix);
      NatIn(n / radix, radix) + [DigitChar(n % radix)]
  } by method {
    if n < radix { return [DigitChar(n)]; }   // also the only case with a leading zero
    if IsSmall(n) {
      var out := new Buffer<char>();
      PutSmall(out, n as uint64, radix as uint64);
      r := out.Contents();
      return;
    }
    // Enough digits for sure, then without the zeros in front.
    var width := WidthFor(n, radix);
    var padded := FixedIn(n, width, radix);
    FixedInOfNatIn(n, width, radix);
    ZerosEnd(width - |NatIn(n, radix)|, NatIn(n, radix));
    var zeros := Text.SkipWhile(padded, 0, Text.IsChar('0'));
    return padded[zeros..];
  }

  // Writes NatIn(n, radix).
  method PutSmall(out: Buffer<char>, n: uint64, radix: uint64)
    requires out.Valid() && 2 <= radix <= 36
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + NatIn(n as nat, radix as nat)
    decreases n
  {
    if n >= radix {
      QuotientBounds(n as nat, radix as nat);
      PutSmall(out, n / radix, radix);
    }
    out.Put(Digit(n % radix));
  }

  // Writes Int(n).
  method PutInt(out: Buffer<char>, n: int)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Int(n)
  {
    var size := n;
    if n < 0 {
      out.Put('-');
      size := -n;
    }
    if IsSmall(size) { PutSmall(out, size as uint64, 10); } else { out.PutAll(Nat(size)); }
  }

  // Some number of digits that is enough for `n`.
  method WidthFor(n: nat, radix: Parse.Radix) returns (width: nat)
    ensures n < Parse.Power(radix, width)
  {
    var p := Parse.Power(radix, 32);
    width := 32;
    PowerGrows(radix, 32);
    while p <= n
      invariant p == Parse.Power(radix, width) && p > 1
      decreases n - p
    {
      Parse.PowerAdd(radix, width, width);
      SquareGrows(p);
      width, p := width * 2, p * p;
    }
  }

  lemma SquareGrows(p: nat)
    requires p > 1
    ensures p * p > p
  {}

  // In decimal.
  function Nat(n: nat): (r: string)
    ensures |r| >= 1
    ensures forall c <- r :: Parse.IsDigit(c)
  {
    var r := NatIn(n, 10);
    assert forall c <- r :: Parse.IsDigitIn(c, 10) && Parse.IsDigit(c);
    r
  }

  function IntIn(n: int, radix: Parse.Radix): string {
    if n < 0 then "-" + NatIn(-n, radix) else NatIn(n, radix)
  }

  // In decimal, with a '-' when negative.
  function Int(n: int): string {
    IntIn(n, 10)
  }

  // `n` divided by ten `places` times, exactly: Decimal(1234, 2) == "12.34", Decimal(-5, 2) == "-0.05".
  // For amounts kept as a whole number of cents, milliseconds to seconds, and the like.
  function Decimal(n: int, places: nat): string
    decreases if n < 0 then 1 else 0
  {
    if n < 0 then "-" + Decimal(-n, places)
    else if places == 0 then Nat(n)
    else
      var p := Parse.Power(10, places);
      QuotientBounds(n, p);
      Nat(n / p) + "." + Fixed(n % p, places)
  }

  // ---------------------------------------------------------------- templates

  // Replaces every {name} by its value; "{{" and "}}" stand for single braces:
  //   Template("{who}: {{ok}}", map["who" := "ana"]) == Success("ana: {ok}")
  function Template(template: string, values: map<string, string>): Result<string, Error> {
    TemplateFrom(template, values, 0, "")
  }

  predicate IsPlain(c: char) {
    c != '{' && c != '}'
  }

  // `done` is the output for template[..i].
  function {:tailrecursion} TemplateFrom(template: string, values: map<string, string>, i: nat, done: string)
    : Result<string, Error>
    requires i <= |template|
    decreases |template| - i
  {
    var brace := Text.SkipWhile(template, i, IsPlain);
    var before := done + template[i..brace];
    if brace == |template| then Success(before)
    else if brace + 1 < |template| && template[brace + 1] == template[brace] then
      TemplateFrom(template, values, brace + 2, before + [template[brace]])
    else if template[brace] == '}' then Failure(UnmatchedBrace(brace))
    else
      var end := Text.SkipWhile(template, brace + 1, IsPlain);
      if end == |template| || template[end] == '{' then Failure(UnmatchedBrace(brace))
      else
        var name := template[brace + 1..end];
        if name !in values then Failure(UnknownName(name))
        else TemplateFrom(template, values, end + 1, before + values[name])
  }

  function Describe(error: Error): string {
    match error
    case UnknownName(name) => "the template has a name without a value: " + name
    case UnmatchedBrace(position) => "a brace without its counterpart at position " + Nat(position)
  }

  // ---------------------------------------------------------------- lemmas

  lemma QuotientBounds(n: nat, d: nat)
    requires d > 0
    ensures n / d >= 0 && 0 <= n % d < d && n == d * (n / d) + n % d
    ensures d >= 2 && n > 0 ==> n / d < n
    ensures n >= d ==> n / d > 0
    ensures n < d ==> n / d == 0 && n % d == n
  {
    DivMod.LemmaFundamentalDivMod(n, d);
    DivMod.LemmaDivPosIsPos(n, d);
    if d >= 2 && n > 0 { DivMod.LemmaDivDecreases(n, d); }
    if n >= d { DivMod.LemmaDivNonZero(n, d); }
    if n < d { DivMod.LemmaBasicDiv(d); }
  }

  lemma PowerGrows(base: nat, exponent: nat)
    requires base >= 2 && exponent > 0
    ensures Parse.Power(base, exponent) >= 2
  {
    if exponent > 1 {
      PowerGrows(base, exponent - 1);
      assert base * Parse.Power(base, exponent - 1) >= 2 * Parse.Power(base, exponent - 1);
    }
  }

  // Skipping zeros in front of a text that starts with something else.
  lemma ZerosEnd(count: nat, rest: string)
    requires |rest| > 0 && rest[0] != '0'
    ensures Text.SkipWhile(Text.Repeat('0', count) + rest, 0, Text.IsChar('0')) == count
    ensures (Text.Repeat('0', count) + rest)[count..] == rest
  {
    var zeros := Text.Repeat('0', count);
    assert (zeros + rest)[0..count] == zeros;
    assert (zeros + rest)[count] == rest[0];
    Text.SkipWhileAt(zeros + rest, 0, zeros, Text.IsChar('0'));
  }

  // Cutting a number at a power of the radix cuts its digits.
  lemma {:isolate_assertions} FixedInHalves(n: nat, high: nat, low: nat, radix: Parse.Radix)
    ensures Parse.Power(radix, low) > 0
    ensures n / Parse.Power(radix, low) >= 0
    ensures FixedIn(n, high + low, radix)
         == FixedIn(n / Parse.Power(radix, low), high, radix) + FixedIn(n % Parse.Power(radix, low), low, radix)
    decreases low
  {
    var p := Parse.Power(radix, low);
    QuotientBounds(n, p);
    if low == 0 {
      assert p == 1 && n / p == n;
    } else {
      var q := Parse.Power(radix, low - 1);
      assert p == radix * q;
      QuotientBounds(n, radix);
      var m := n / radix;
      FixedInHalves(m, high, low - 1, radix);
      DivideTwice(n, radix, q);
      assert m / q == n / p && (n % p) / radix == m % q && (n % p) % radix == n % radix;
      calc {
        FixedIn(n, high + low, radix);
        FixedIn(m, high + (low - 1), radix) + [DigitChar(n % radix)];
        (FixedIn(m / q, high, radix) + FixedIn(m % q, low - 1, radix)) + [DigitChar(n % radix)];
        FixedIn(n / p, high, radix) + (FixedIn(m % q, low - 1, radix) + [DigitChar(n % radix)]);
        FixedIn(n / p, high, radix) + FixedIn(n % p, low, radix);
      }
    }
  }

  lemma DivideTwice(n: nat, a: nat, b: nat)
    requires a > 0 && b > 0
    ensures a * b > 0
    ensures (n / a) / b == n / (a * b)
    ensures (n % (a * b)) / a == (n / a) % b
    ensures (n % (a * b)) % a == n % a
  {
    DivMod.LemmaDivDenominator(n, a, b);
    DivMod.LemmaModBreakdown(n, a, b);
    var low := n % (a * b);
    Mul.LemmaMulIsCommutative(a, (n / a) % b);
    DivMod.LemmaFundamentalDivModConverse(low, a, (n / a) % b, n % a);
  }

  // With enough width, FixedIn is NatIn after zeros.
  lemma FixedInOfNatIn(n: nat, width: nat, radix: Parse.Radix)
    requires width > 0 && n < Parse.Power(radix, width)
    ensures |NatIn(n, radix)| <= width
    ensures FixedIn(n, width, radix) == Text.Repeat('0', width - |NatIn(n, radix)|) + NatIn(n, radix)
    decreases width
  {
    QuotientBounds(n, radix);
    if n < radix {
      FixedInOfZero(width - 1, radix);
    } else {
      assert n / radix < Parse.Power(radix, width - 1) by {
        var q := Parse.Power(radix, width - 1);
        assert n < radix * q;
        if n / radix >= q { Mul.LemmaMulInequality(q, n / radix, radix); }
      }
      assert width > 1;
      FixedInOfNatIn(n / radix, width - 1, radix);
    }
  }

  lemma FixedInOfZero(width: nat, radix: Parse.Radix)
    ensures FixedIn(0, width, radix) == Text.Repeat('0', width)
  {
    if width > 0 {
      FixedInOfZero(width - 1, radix);
      assert 0 / radix == 0 && 0 % radix == 0;
    }
  }

  // Parse reads back what Format wrote.
  lemma ParseNatIn(n: nat, radix: Parse.Radix)
    ensures Parse.NatIn(NatIn(n, radix), radix) == Success(n)
  {
    QuotientBounds(n, radix);
    if n < radix {
      Parse.NatInOfDigit(DigitChar(n), radix);
    } else {
      ParseNatIn(n / radix, radix);
      Parse.NatInAppendDigit(NatIn(n / radix, radix), DigitChar(n % radix), radix);
      assert (n / radix) * radix + n % radix == n;
    }
  }

  lemma ParseIntIn(n: int, radix: Parse.Radix)
    ensures Parse.IntIn(IntIn(n, radix), radix) == Success(n)
  {
    var size := if n < 0 then -n else n;
    ParseNatIn(size, radix);
    Parse.IntInOfNat(NatIn(size, radix), radix);
  }

  lemma ParseNat(n: nat)
    ensures Parse.Nat(Nat(n)) == Success(n)
  {
    ParseNatIn(n, 10);
  }

  lemma ParseInt(n: int)
    ensures Parse.Int(Int(n)) == Success(n)
  {
    ParseIntIn(n, 10);
  }

  // Parse.Decimal reads back what Decimal wrote.
  lemma ParseDecimal(n: int, places: nat)
    ensures Parse.Decimal(Decimal(n, places), places) == Success(n)
  {
    if n < 0 {
      ParseDecimalSize("-", -n, places);
    } else {
      ParseDecimalSize("", n, places);
      assert "" + Decimal(n, places) == Decimal(n, places);
      DecimalStart(n, places);
    }
  }

  lemma DecimalStart(n: nat, places: nat)
    ensures |Decimal(n, places)| > 0 && Parse.IsDigit(Decimal(n, places)[0])
  {
    var p := Parse.Power(10, places);
    QuotientBounds(n, p);
    assert Nat(n)[0] in Nat(n) && Nat(n / p)[0] in Nat(n / p);
  }

  lemma ParseDecimalSize(sign: string, n: nat, places: nat)
    ensures Parse.DecimalSize(sign + Decimal(n, places), |sign|, places) == Success(n)
  {
    if places == 0 {
      var s, whole := sign + Nat(n), Nat(n);
      ParseNat(n);
      assert forall c <- whole :: Parse.DigitsOf(10)(c);
      assert s[|sign|..] == whole;
      Text.SkipWhileAt(s, |sign|, whole, Parse.DigitsOf(10));
      assert whole + "" + Text.Repeat('0', 0) == whole;
    } else {
      var p := Parse.Power(10, places);
      QuotientBounds(n, p);
      ParseParts(sign, Nat(n / p), Fixed(n % p, places));
      ValueOfDecimal(n, places);
      assert sign + Decimal(n, places) == sign + Nat(n / p) + "." + Fixed(n % p, places);
    }
  }

  lemma ParseParts(sign: string, whole: string, fraction: string)
    requires |whole| > 0 && |fraction| > 0
    requires forall c <- whole :: Parse.IsDigitIn(c, 10)
    requires forall c <- fraction :: Parse.IsDigitIn(c, 10)
    ensures forall c <- whole + fraction :: Parse.IsDigitIn(c, 10)
    ensures Parse.DecimalSize(sign + whole + "." + fraction, |sign|, |fraction|)
         == Success(Parse.ValueIn(whole + fraction, 10))
  {
    var s, point := sign + whole + "." + fraction, |sign| + |whole|;
    assert forall c <- whole :: Parse.DigitsOf(10)(c);
    assert forall c <- fraction :: Parse.DigitsOf(10)(c);
    assert s[|sign|..point] == whole && s[point] == '.' && s[point + 1..] == fraction;
    Text.SkipWhileAt(s, |sign|, whole, Parse.DigitsOf(10));
    Text.SkipWhileAt(s, point + 1, fraction, Parse.DigitsOf(10));
    assert whole + fraction + Text.Repeat('0', 0) == whole + fraction;
  }

  lemma ValueOfDecimal(n: nat, places: nat)
    ensures Parse.Power(10, places) > 0 && n / Parse.Power(10, places) >= 0
    ensures forall c <- Nat(n / Parse.Power(10, places)) + Fixed(n % Parse.Power(10, places), places) :: Parse.IsDigitIn(c, 10)
    ensures Parse.ValueIn(Nat(n / Parse.Power(10, places)) + Fixed(n % Parse.Power(10, places), places), 10) == n
  {
    var p := Parse.Power(10, places);
    QuotientBounds(n, p);
    ParseNat(n / p);
    ValueOfFixedIn(n % p, places, 10);
    Parse.ValueOfConcat(Nat(n / p), Fixed(n % p, places), 10);
    assert n / p * p + n % p == n;
  }

  // The digits of FixedIn are the number, when it fits.
  lemma ValueOfFixedIn(n: nat, width: nat, radix: Parse.Radix)
    requires n < Parse.Power(radix, width)
    ensures Parse.ValueIn(FixedIn(n, width, radix), radix) == n
  {
    if width > 0 {
      FixedInOfNatIn(n, width, radix);
      Parse.ValueOfZeros(width - |NatIn(n, radix)|, NatIn(n, radix), radix);
      ParseNatIn(n, radix);
    }
  }

  // A template without braces is its own output.
  lemma TemplateWithoutBraces(template: string, values: map<string, string>)
    requires '{' !in template && '}' !in template
    ensures Template(template, values) == Success(template)
  {
    assert forall c <- template :: IsPlain(c);
    assert Text.At(template, 0, template);
    Text.SkipWhileAt(template, 0, template, IsPlain);
    assert "" + template[0..] == template;
  }
}
