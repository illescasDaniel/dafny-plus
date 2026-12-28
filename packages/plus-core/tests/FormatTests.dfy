module PlusCoreTests.FormatTests {
  import Plus.Format
  import Plus.Json
  import Plus.Parse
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

  // Small numbers are written with machine integers and the others with long ones: around where that changes, and where machine
  // integers end.
  method {:test} NumbersOfEverySize() {
    var known := [
      ("9", 9), ("10", 10), ("99", 99), ("2147483647", 0x7FFF_FFFF), ("2147483648", 0x8000_0000), ("4294967295", 0xFFFF_FFFF),
      ("4294967296", 0x1_0000_0000), ("4611686018427387903", 0x3FFF_FFFF_FFFF_FFFF), ("4611686018427387904", 0x4000_0000_0000_0000),
      ("9223372036854775807", 0x7FFF_FFFF_FFFF_FFFF), ("9223372036854775808", 0x8000_0000_0000_0000),
      ("18446744073709551615", 0xFFFF_FFFF_FFFF_FFFF), ("18446744073709551616", 0x1_0000_0000_0000_0000),
      ("10000000000000000000000000000000", 10_000_000_000_000_000 * 1_000_000_000_000_000)];
    for i := 0 to |known| {
      var (text, n) := known[i];
      expect Format.Nat(n) == text, text;
      expect Format.Int(-n) == "-" + text, text;
      expect Parse.Nat(text) == Success(n), text;
      expect Parse.Int("-" + text) == Success(-n), text;
      expect Parse.NatIn(Format.NatIn(n, 16), 16) == Success(n) && Parse.NatIn(Format.NatIn(n, 2), 2) == Success(n), text;
      expect Parse.Nat("000" + text) == Success(n) && Format.Fixed(n, |text| + 3) == "000" + text, text;
      expect Json.Parse(text + "." + text + "e-5") == Success(Json.Number(n * Parse.Power(10, |text|) + n, -5 - |text|)), text;
      expect Json.Write(Json.OfInt(-n)) == "-" + text, text;
    }
  }
}
