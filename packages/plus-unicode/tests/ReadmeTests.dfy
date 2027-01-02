// What README.md shows.
module PlusUnicodeReadme {
  import Plus.Unicode

  // What a dictionary looks up: "Café" finds "cafe", "CAFÉ" and "cafe\U{301}".
  function Key(word: string): string {
    var letters := Unicode.Fold(Unicode.Nfd(word));
    Unicode.Nfc(Without(letters))
  }

  function Without(s: string): string {
    if |s| == 0 then "" else
      var c := s[|s| - 1];
      Without(s[..|s| - 1]) + (if Unicode.IsMark(c) || Unicode.IsPunctuation(c) then "" else [c])
  }

  method {:test} KeysAreAsShown() {
    expect Key("Café") == "cafe" && Key("CAFE\U{301}") == "cafe" && Key("well-known") == "wellknown" && Key("Straße") == "strasse";
    expect Unicode.Nfc("e\U{301}") == "é" && Unicode.Nfd("é") == "e\U{301}";
    expect Unicode.SameFold("ÑU", "ñu") && !Unicode.SameFold("ß", "ss");
    expect Unicode.Lower("ÀÉÎ") == "àéî";
  }
}
