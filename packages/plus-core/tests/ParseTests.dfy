module PlusCoreTests.ParseTests {
  import Plus.Parse
  import Plus.Format
  import opened Std.Wrappers

  method {:test} Naturals() {
    expect Parse.Nat("0") == Success(0);
    expect Parse.Nat("007") == Success(7);
    expect Parse.Nat("18446744073709551616") == Success(18446744073709551616);
    expect Parse.Nat("") == Failure(Parse.Empty);
    expect Parse.Nat("12a4") == Failure(Parse.InvalidCharacter(2));
    expect Parse.Nat("-1") == Failure(Parse.InvalidCharacter(0));
    expect Parse.Nat(" 1") == Failure(Parse.InvalidCharacter(0));
  }

  method {:test} Integers() {
    expect Parse.Int("42") == Success(42);
    expect Parse.Int("-42") == Success(-42);
    expect Parse.Int("-0") == Success(0);
    expect Parse.Int("-") == Failure(Parse.Empty);
    expect Parse.Int("-4x") == Failure(Parse.InvalidCharacter(2));
    expect Parse.Int("+4") == Failure(Parse.InvalidCharacter(0));
  }

  method {:test} Booleans() {
    expect Parse.Bool("true") == Success(true);
    expect Parse.Bool("false") == Success(false);
    expect Parse.Bool("True").Failure?;
  }

  method {:test} Radixes() {
    expect Parse.NatIn("ff", 16) == Success(255);
    expect Parse.NatIn("FF", 16) == Success(255);
    expect Parse.NatIn("1010", 2) == Success(10);
    expect Parse.NatIn("zz", 36) == Success(35 * 36 + 35);
    expect Parse.NatIn("12", 2) == Failure(Parse.InvalidCharacter(1));
    expect Parse.IntIn("-80", 16) == Success(-128);
  }

  method {:test} MachineIntegers() {
    expect Parse.UInt8("255") == Success(255);
    expect Parse.UInt8("256") == Failure(Parse.OutOfRange);
    expect Parse.UInt64("18446744073709551615").Success?;
    expect Parse.UInt64("18446744073709551616") == Failure(Parse.OutOfRange);
    expect Parse.Int32("-2147483648") == Success(-2147483648);
    expect Parse.Int32("2147483648") == Failure(Parse.OutOfRange);
    expect Parse.IntBetween("7", 1, 6) == Failure(Parse.OutOfRange);
  }

  method {:test} Decimals() {
    expect Parse.Decimal("12.5", 2) == Success(1250);
    expect Parse.Decimal("-0.05", 2) == Success(-5);
    expect Parse.Decimal("7", 2) == Success(700);
    expect Parse.Decimal("7", 0) == Success(7);
    expect Parse.Decimal("1.234", 2) == Failure(Parse.InvalidCharacter(4));
    expect Parse.Decimal("1.", 2) == Failure(Parse.Empty);
    expect Parse.Decimal(".5", 2) == Failure(Parse.InvalidCharacter(0));
    expect Parse.Decimal("1.0", 0) == Failure(Parse.InvalidCharacter(1));
    expect Parse.Decimal("1.2x", 2) == Failure(Parse.InvalidCharacter(3));
    expect Parse.Decimal(Format.Decimal(-1234567, 3), 3) == Success(-1234567);
  }

  // A million digits for a small number: refused, or read, without computing with all of them.
  method {:test} LongAndOutOfRange() {
    var nines, zeros := seq(1_000_000, _ => '9'), seq(1_000_000, _ => '0');
    expect Parse.UInt64(nines) == Failure(Parse.OutOfRange);
    expect Parse.Int64("-" + nines) == Failure(Parse.OutOfRange);
    expect Parse.UInt8(zeros + "255") == Success(255);
    expect Parse.UInt8(zeros + "256") == Failure(Parse.OutOfRange);
    expect Parse.Int32("-" + zeros + "5") == Success(-5);
    expect Parse.Int32("-" + zeros) == Success(0);
    expect Parse.UInt8(nines + "x") == Failure(Parse.InvalidCharacter(1_000_000));
    expect Parse.Describe(Parse.OutOfRange) == "out of range";
  }

  // 200,000 digits: neither deep recursion nor quadratic time.
  method {:test} LongNumber() {
    var digits := seq(200_000, _ => '9');
    var n := Parse.Nat(digits);
    expect n.Success?;
    expect Format.Nat(n.value) == digits;
  }
}
