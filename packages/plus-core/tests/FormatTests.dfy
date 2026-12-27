module PlusCoreTests.FormatTests {
  import Plus.Format
  import Plus.Text
  import opened Std.Wrappers

  method {:test} Numbers() {
    expect Format.Nat(0) == "0";
    expect Format.Nat(1234567) == "1234567";
    expect Format.Int(-42) == "-42";
    expect Format.NatIn(255, 16) == "ff";
    expect Format.IntIn(-5, 2) == "-101";
    expect Format.Fixed(7, 3) == "007";
    expect Format.Fixed(1234, 3) == "234";
  }

  method {:test} Decimals() {
    expect Format.Decimal(1250, 2) == "12.50";
    expect Format.Decimal(-5, 2) == "-0.05";
    expect Format.Decimal(7, 0) == "7";
  }

  method {:test} Templates() {
    var values := map["name" := "Ana", "n" := "3"];
    expect Format.Template("Hi {name}, {n} new {{mails}}", values) == Success("Hi Ana, 3 new {mails}");
    expect Format.Template("", values) == Success("");
    expect Format.Template("{who}", values) == Failure(Format.UnknownName("who"));
    expect Format.Template("a {name", values) == Failure(Format.UnmatchedBrace(2));
    expect Format.Template("a } b", values) == Failure(Format.UnmatchedBrace(2));
  }

  method {:test} Padding() {
    expect Text.PadStart("7", 3) == "  7";
    expect Text.PadStart("7", 3, '0') == "007";
    expect Text.PadEnd("ab", 4, '.') == "ab..";
    expect Text.PadEnd("abcd", 2) == "abcd";
  }
}
