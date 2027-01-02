module UnicodeTests {
  import opened Std.Wrappers
  import opened Plus.Unicode
  import Plus.Buffers
  import Plus.Parse
  import Plus.Text
  import UnicodeSamples

  method AreForms(cases: seq<(string, string, string)>) {
    for i := 0 to |cases| {
      var (s, nfd, nfc) := cases[i];
      expect Nfd(s) == nfd, s;
      expect Nfc(s) == nfc, s;
      expect Nfd(nfc) == nfd && Nfc(nfd) == nfc, s;
    }
  }

  method {:test} Accents() {
    AreForms([
      ("", "", ""),
      ("plain text, 1 + 1", "plain text, 1 + 1", "plain text, 1 + 1"),
      ("\U{0}\U{7F}", "\U{0}\U{7F}", "\U{0}\U{7F}"),
      ("é", "e\U{301}", "é"),
      ("e\U{301}", "e\U{301}", "é"),
      ("Ünïcödé", "U\U{308}ni\U{308}co\U{308}de\U{301}", "Ünïcödé"),
      ("ǖ", "u\U{308}\U{304}", "ǖ"),                       // in two steps
      ("ệ", "e\U{323}\U{302}", "ệ"),
      ("\U{212B}", "A\U{30A}", "Å"),                        // the sign for ångström is only another name of the letter
      ("\U{2126}", "Ω", "Ω"),
      ("ﬁ①", "ﬁ①", "ﬁ①"),                                   // these are only alike: no change
      ("豈", "豈", "豈"),
      ("\U{1D15E}", "\U{1D157}\U{1D165}", "\U{1D157}\U{1D165}")
    ]);
  }

  method {:test} MarksAreSorted() {
    AreForms([
      ("a\U{301}\U{323}", "a\U{323}\U{301}", "ạ\U{301}"),                 // below (220) before above (230)
      ("s\U{307}\U{323}", "s\U{323}\U{307}", "ṩ"),
      ("a\U{301}\U{300}", "a\U{301}\U{300}", "á\U{300}"),                 // the same class: in their order
      ("a\U{300}\U{301}", "a\U{300}\U{301}", "à\U{301}"),
      ("a\U{345}\U{301}\U{323}\U{328}\U{300}", "a\U{328}\U{323}\U{301}\U{300}\U{345}", "ą\U{323}\U{301}\U{300}\U{345}"),
      ("\U{301}\U{323}a\U{301}", "\U{323}\U{301}a\U{301}", "\U{323}\U{301}á"),     // marks without a letter before them
      ("a\U{34F}\U{323}", "a\U{34F}\U{323}", "a\U{34F}\U{323}"),          // what is no mark keeps them apart
      ("a\U{301}b\U{323}", "a\U{301}b\U{323}", "áḅ"),
      ("q\U{307}\U{323}x", "q\U{323}\U{307}x", "q\U{323}\U{307}x")
    ]);
  }

  // Letters that are taken apart, and never put together again.
  method {:test} Exclusions() {
    AreForms([
      ("\U{958}", "\U{915}\U{93C}", "\U{915}\U{93C}"),
      ("\U{FB1D}", "\U{5D9}\U{5B4}", "\U{5D9}\U{5B4}"),
      ("\U{2ADC}", "\U{2ADD}\U{338}", "\U{2ADD}\U{338}"),
      ("\U{344}", "\U{308}\U{301}", "\U{308}\U{301}"),
      ("\U{FB49}\U{5C1}", "\U{5E9}\U{5BC}\U{5C1}", "\U{5E9}\U{5BC}\U{5C1}")
    ]);
  }

  method {:test} HangulIsCalculated() {
    AreForms([
      ("가", "\U{1100}\U{1161}", "가"),
      ("각", "\U{1100}\U{1161}\U{11A8}", "각"),
      ("힣", "\U{1112}\U{1175}\U{11C2}", "힣"),
      ("가\U{11A8}", "\U{1100}\U{1161}\U{11A8}", "각"),
      ("가\U{11A7}", "\U{1100}\U{1161}\U{11A7}", "가\U{11A7}"),            // one before the first of the last letters
      ("각\U{11A8}", "\U{1100}\U{1161}\U{11A8}\U{11A8}", "각\U{11A8}"),
      ("\U{1161}\U{11A8}", "\U{1161}\U{11A8}", "\U{1161}\U{11A8}"),
      ("한국어", "\U{1112}\U{1161}\U{11AB}\U{1100}\U{116E}\U{11A8}\U{110B}\U{1165}", "한국어")
    ]);
  }

  // Scripts where a sign that is no mark joins the one before it.
  method {:test} LettersJoin() {
    AreForms([
      ("\U{9C7}\U{9BE}", "\U{9C7}\U{9BE}", "\U{9CB}"),
      ("\U{CC6}\U{CC2}\U{CD5}", "\U{CC6}\U{CC2}\U{CD5}", "\U{CCB}"),
      ("か\U{3099}", "か\U{3099}", "が"),
      ("\U{11131}\U{11127}", "\U{11131}\U{11127}", "\U{1112E}")
    ]);
  }

  // What is fine is taken over in long stretches, and the rest is calculated in pieces: both have to meet.
  method {:test} LongTexts() {
    var plain := seq(100, i => 'x');
    for k := 0 to 80 {
      var s := plain[..k] + "e\U{301}" + plain[..3] + "\U{323}" + plain[..k] + "가\U{11A8}é";
      var nfc := plain[..k] + "é" + plain[..2] + "x\U{323}" + plain[..k] + "각é";
      expect Nfc(s) == nfc;
      expect Nfc(Nfd(s)) == nfc;
      expect Nfd(nfc) == Nfd(s);
    }
  }

  // Many marks behind one letter, which nobody writes but somebody who wants a program to hang.
  method {:test} ManyMarks() {
    var n := 50_000;
    var s := "a" + seq(2 * n, i => if i % 2 == 0 then '\U{301}' else '\U{323}') + "é";
    var d := Nfd(s);
    expect d == "a" + seq(2 * n, i => if i < n then '\U{323}' else '\U{301}') + "e\U{301}";
    var c := Nfc(s);
    expect |c| == 2 * n + 1 && c[..2] == "ạ\U{323}" && c[2 * n - 1..] == "\U{301}é";
    // The way for many and the way for few do the same: 64 is where they change.
    for k := 60 to 70 {
      var few := seq(k, i => ['\U{345}', '\U{301}', '\U{323}', '\U{328}', '\U{300}'][i % 5]);
      var r := Nfd("x" + few);
      expect Nfd("x" + few + "x" + seq(70, i => '\U{301}')) == r + "x" + seq(70, i => '\U{301}');
      expect multiset(r) == multiset("x" + few);
    }
  }

  method {:test} Folding() {
    var cases := [
      ("Hello, World 42", "hello, world 42"), ("already small", "already small"), ("", ""),
      ("Straße", "strasse"), ("STRASSE", "strasse"), ("ẞ", "ss"), ("ŉ", "ʼn"),
      ("Σίσυφος", "σίσυφοσ"), ("ΣΊΣΥΦΟΣ", "σίσυφοσ"),                      // both forms of sigma
      ("İ", "i\U{307}"), ("I", "i"), ("ı", "ı"),                           // no Turkish rules
      ("ﬁﬂﬃ", "fiflffi"), ("ŒUVRE", "œuvre"), ("Ǆ", "ǆ"), ("ǅ", "ǆ"),
      ("ᾳ", "αι"), ("ᾼ", "αι"), ("ᾷ", "α\U{342}ι"), ("\U{345}", "ι"),
      ("ЩЁ", "щё"), ("\U{10400}", "\U{10428}"), ("\U{1E900}", "\U{1E922}"), ("K", "k"), ("ſ", "s"),
      ("Ꭰ", "Ꭰ"), ("ꭰ", "Ꭰ"),                                             // Cherokee folds to capital letters
      ("É", "é"), ("E\U{301}", "e\U{301}"), ("漢字", "漢字")];
    for i := 0 to |cases| {
      expect Fold(cases[i].0) == cases[i].1, cases[i].0;
      expect Fold(cases[i].1) == cases[i].1, cases[i].0;
    }
  }

  method {:test} SmallLetters() {
    var cases := [
      ("Hello, World 42", "hello, world 42"), ("", ""), ("small", "small"), ("ÀÉÎÕÜÑ", "àéîõüñ"), ("Straße", "straße"), ("ẞ", "ß"),
      ("ΣΊΣΥΦΟΣ", "σίσυφοσ"),                                              // a sigma at the end is like any other, as in Go
      ("İI", "ii"), ("Ǆǅǆ", "ǆǆǆ"), ("ŸĲ", "ÿĳ"), ("K", "k"), ("Ა", "ა"), ("Ꭰ", "ꭰ"), ("Ⅷ", "ⅷ"), ("Ⓐ", "ⓐ")];
    for i := 0 to |cases| { expect Lower(cases[i].0) == cases[i].1, cases[i].0; }
  }

  method {:test} SameButForCapitals() {
    var same := [("", ""), ("Go", "GO"), ("K", "k"), ("K", "K"), ("ſ", "S"), ("σ", "ς"), ("Σ", "ς"), ("ß", "ẞ"), ("Ǆ", "ǅ"), ("ÑU", "ñu"), ("µ", "Μ"), ("Ꭰ", "ꭰ"), ("ᾳ", "ᾼ")];
    for i := 0 to |same| { expect SameFold(same[i].0, same[i].1) && SameFold(same[i].1, same[i].0), same[i].0; }
    var others := [("a", ""), ("", "a"), ("a", "b"), ("ß", "ss"), ("ﬁ", "fi"), ("İ", "i"), ("I", "ı"), ("é", "e"), ("é", "e\U{301}"), ("[", "{"), ("@", "`")];
    for i := 0 to |others| { expect !SameFold(others[i].0, others[i].1) && !SameFold(others[i].1, others[i].0), others[i].0; }
  }

  method AreAll(what: string, is_: char -> bool, those: string, others: string) {
    for i := 0 to |those| { expect is_(those[i]), what + " " + [those[i]]; }
    for i := 0 to |others| { expect !is_(others[i]), what + " " + [others[i]]; }
  }

  method {:test} Kinds() {
    AreAll("space", c => IsSpace(c), " \t\n\U{B}\U{C}\r\U{85}\U{A0}\U{1680}\U{2003}\U{2028}\U{2029}\U{202F}\U{205F}\U{3000}", "a\U{0}\U{8}\U{E}\U{1F}\U{200B}\U{FEFF}\U{180E}_");
    AreAll("control", c => IsControl(c), "\U{0}\n\U{1F}\U{7F}\U{80}\U{9F}", " a~\U{A0}\U{AD}\U{200B}");
    AreAll("mark", c => IsMark(c), "\U{300}\U{323}\U{5B0}\U{64E}\U{94D}\U{20D0}\U{FE0F}\U{E0100}", "a^`\U{903}\U{20DD}\U{488}\U{1100}");
    AreAll("punctuation", c => IsPunctuation(c), "!\"#%&'()*,-./:;?@[\\]_{}¡§«·»¿–—‘’“”…、。「」\U{10100}", "$+<=>^`|~a1 ¢©°±´¸€№\U{301}");
    AreAll("letter", c => IsLetter(c), "azAZªµºßéñΩж文あ가ʰǅא\U{1D400}", "1_ -\U{301}Ⅷ€①");
    AreAll("upper", c => IsUpper(c), "AZÉΩЖẞ\U{1D400}", "az1ßǅªⅧⒶ文");
    AreAll("lower", c => IsLower(c), "azµßéωжſ\U{1D41A}", "AZ1ǅªⅷⓐ文ʰ");
    AreAll("digit", c => IsDigit(c), "09٣३๕９\U{1D7CE}", "a²½Ⅷ①一");
    expect CombiningClass('a') == 0 && CombiningClass('\U{301}') == 230 && CombiningClass('\U{323}') == 220 && CombiningClass('\U{345}') == 240 && CombiningClass('\U{9BE}') == 0;
    expect Decomposed('ṩ') == "s\U{323}\U{307}" && Decomposed('\U{1F82}') == "α\U{313}\U{300}\U{345}" && Decomposed('x') == "x";
  }

  // A line is "1E0A;1E0A;44 307;1E0A;44 307".
  method {:test} OfficialSamples() {
    Samples(UnicodeSamples.Part0()); Samples(UnicodeSamples.Part1()); Samples(UnicodeSamples.Part2());
    Samples(UnicodeSamples.Part3()); Samples(UnicodeSamples.Part4()); Samples(UnicodeSamples.Part5());
  }

  method Samples(text: string) {
    var lines := Text.Split(text, '|');
    expect |lines| > 5;
    for i := 0 to |lines| {
      var fields := Text.Split(lines[i], ';');
      expect |fields| == 5, lines[i];
      var c: seq<string> := [];
      for k := 0 to 5 { var s := Characters(fields[k]); c := c + [s]; }
      expect |c| == 5;
      AreForms([(c[0], c[2], c[1]), (c[3], c[4], c[3])]);
    }
  }

  method Characters(hex: string) returns (s: string) {
    s := "";
    var numbers := Text.Split(hex, ' ');
    for i := 0 to |numbers| {
      var n := Parse.NatIn(numbers[i], 16);
      expect n.Success? && (n.value < 0xD800 || 0xE000 <= n.value < 0x11_0000), hex;
      s := s + [n.value as char];
    }
  }
}
