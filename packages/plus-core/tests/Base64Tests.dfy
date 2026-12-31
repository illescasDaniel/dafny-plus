module PlusBase64Tests {
  import Plus.Base64
  import Plus.Utf8
  import opened Std.BoundedInts
  import opened Std.Wrappers

  // The examples of RFC 4648.
  method {:test} WritesAndReads() {
    var cases := [("", ""), ("f", "Zg=="), ("fo", "Zm8="), ("foo", "Zm9v"), ("foob", "Zm9vYg=="), ("fooba", "Zm9vYmE="), ("foobar", "Zm9vYmFy")];
    for i := 0 to |cases| {
      var bytes := Utf8.Encode(cases[i].0);
      expect Base64.OfBytes(bytes) == cases[i].1, cases[i].1;
      expect Base64.ToBytes(cases[i].1) == Success(bytes);
    }
    expect Base64.OfBytes([0xFB, 0xFF, 0xFE]) == "+//+" && Base64.ForUrl([0xFB, 0xFF, 0xFE]) == "-__-";
    expect Base64.ForUrl([255]) == "_w" && Base64.FromUrl("_w") == Success([255]);
  }

  method {:test} RefusesTheRest() {
    var cases := [("Zg", Base64.WrongLength), ("Zg=", Base64.WrongLength), ("Zg==Zg==", Base64.InvalidCharacter(2)), ("Z g=", Base64.InvalidCharacter(1)), ("Zh==", Base64.WrongEnd),
                  ("Zm9=", Base64.WrongEnd), ("====", Base64.InvalidCharacter(0)), ("Z===", Base64.InvalidCharacter(1)), ("_w==", Base64.InvalidCharacter(0)), ("Zg==\n", Base64.WrongLength)];
    for i := 0 to |cases| {
      var got := Base64.ToBytes(cases[i].0);
      expect got == Failure(cases[i].1), cases[i].0;
    }
    expect Base64.FromUrl("Zg==") == Failure(Base64.InvalidCharacter(2)) && Base64.FromUrl("Z") == Failure(Base64.WrongLength) && Base64.FromUrl("+w") == Failure(Base64.InvalidCharacter(0));
  }

  method {:test} HasNoTroubleWithMuch() {
    var bytes := seq(1_000_001, i => (i * 7 % 256) as uint8);
    var text := Base64.OfBytes(bytes);
    expect |text| == 1_333_336;
    var back := Base64.ToBytes(text);
    expect back == Success(bytes);
  }
}
