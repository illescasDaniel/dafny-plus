module PlusCoreTests.ParseTests {
  import Plus.Parse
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
}
