// Plus.Unicode next to what others say, and how long it takes. scripts/unicode-live.sh runs it.
//   unicode-live go FILE           the lines that go/main.go writes
//   unicode-live standard FILE     NormalizationTest.txt of the Unicode Character Database
//   unicode-live time              nanoseconds for each character
module UnicodeLive {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Buffers
  import Plus.Clock
  import Plus.Env
  import Plus.Files
  import Plus.Parse
  import Plus.Text
  import Plus.Unicode

  method Main() decreases * {
    var arguments := Env.Args();
    if arguments == ["time"] { Times(); return; }
    if |arguments| != 2 { print "unicode-live go FILE | standard FILE | time\n"; Env.Exit(2); }
    var opening := Files.OpenRead(arguments[1]);
    if opening.Failure? { print Files.Describe(opening.error), "\n"; Env.Exit(2); }
    var lines, wrong := 0, 0;
    if arguments[0] == "go" { lines, wrong := CompareAll(opening.value); } else { lines, wrong := Standard(opening.value); }
    print lines, " lines, ", wrong, " are different\n";
    if wrong > 0 || lines == 0 { Env.Exit(1); }
  }

  method Next(file: Files.Reader) returns (line: Option<string>) {
    var read := file.ReadLine();
    return if read.Success? then read.value else None;
  }

  // "61 30A" is "å" in NFD.
  function Characters(hex: string): string {
    var numbers := if hex == "" then [] else Text.Split(hex, ' ');
    seq(|numbers|, i requires 0 <= i < |numbers| => Character(numbers[i]))
  }

  function Character(hex: string): char {
    match Parse.NatIn(hex, 16)
    case Success(n) => if n < 0xD800 || 0xE000 <= n < 0x11_0000 then n as char else '?'
    case Failure(_) => '?'
  }

  function Hex(s: string): string { Text.Join(seq(|s|, i requires 0 <= i < |s| => HexOf(s[i] as int)), " ") }
  function HexOf(n: nat): string { if n < 16 then ["0123456789ABCDEF"[n]] else HexOf(n / 16) + ["0123456789ABCDEF"[n % 16]] }

  method Say(what: string, input: string, got: string, should: string) { print what, " of ", Hex(input), " is ", Hex(got), " and not ", Hex(should), "\n"; }

  // ---------------------------------------------------------------- Go

  method CompareAll(file: Files.Reader) returns (lines: nat, wrong: nat) decreases * {
    lines, wrong := 0, 0;
    // The smallest character that folds to this one. Characters come in their order.
    var least: map<char, char> := map[];
    while true decreases * {
      var line := Next(file);
      if line.None? { return; }
      lines := lines + 1;
      var fields := Text.Split(line.value, ';');
      if |fields| < 7 { wrong := wrong + 1; print "not a line: ", line.value, "\n"; continue; }
      var s := Characters(fields[0]);
      var results := [Unicode.Nfd(s), Unicode.Nfc(s), Unicode.Fold(s), Unicode.Lower(s)];
      var right := true;
      for i := 0 to 4 {
        var should := Characters(fields[i + 1]);
        if results[i] != should { right := false; if wrong < 20 { Say(["Nfd", "Nfc", "Fold", "Lower"][i], s, results[i], should); } }
      }
      if |fields| == 8 && |s| == 1 {
        var c := s[0];
        var folded := Unicode.FoldOf(c);
        if folded > c && folded !in least { least := least[folded := c]; }
        var smallest := if folded in least then least[folded] else folded;
        var flags := HexOf(Flags(c));
        var class_ := HexOf(Unicode.CombiningClass(c) as nat);
        if flags != fields[5] || class_ != fields[6] || [smallest] != Characters(fields[7]) {
          right := false;
          if wrong < 20 { print Hex(s), ": ", flags, ";", class_, ";", Hex([smallest]), " and not ", line.value, "\n"; }
        }
      } else if |fields| == 7 {
        var other := Characters(fields[5]);
        var same := Unicode.SameFold(s, other);
        if same != (fields[6] == "true") { right := false; if wrong < 20 { print "SameFold of ", Hex(s), " and ", Hex(other), " is ", same, "\n"; } }
      }
      if !right { wrong := wrong + 1; }
    }
  }

  function Flags(c: char): nat {
    (if Unicode.IsSpace(c) then 1 else 0) + (if Unicode.IsControl(c) then 2 else 0) + (if Unicode.IsMark(c) then 4 else 0) + (if Unicode.IsPunctuation(c) then 8 else 0)
    + (if Unicode.IsLetter(c) then 16 else 0) + (if Unicode.IsUpper(c) then 32 else 0) + (if Unicode.IsLower(c) then 64 else 0) + (if Unicode.IsDigit(c) then 128 else 0)
  }

  // ---------------------------------------------------------------- the official test

  // Each line has five columns: c2 == NFC(c1) == NFC(c2) == NFC(c3), c3 == NFD(c1) == NFD(c2) == NFD(c3), c4 == NFC(c4) == NFC(c5), c5 == NFD(c4) == NFD(c5).
  // And what is not in the part about single characters stays as it is.
  method Standard(file: Files.Reader) returns (lines: nat, wrong: nat) decreases * {
    lines, wrong := 0, 0;
    var inFirst := false;
    var listed: set<char> := {};
    while true decreases * {
      var line := Next(file);
      if line.None? { break; }
      if "@Part" <= line.value { inFirst := "@Part1" <= line.value; }
      var fields := Text.Split(line.value, ';');
      if |fields| < 6 || line.value[0] == '#' { continue; }
      lines := lines + 1;
      var c1, c2, c3, c4, c5 := Characters(fields[0]), Characters(fields[1]), Characters(fields[2]), Characters(fields[3]), Characters(fields[4]);
      if inFirst && |c1| == 1 { listed := listed + {c1[0]}; }
      var inputs := [(c1, c2, c3), (c2, c2, c3), (c3, c2, c3), (c4, c4, c5), (c5, c4, c5)];
      for i := 0 to |inputs| {
        var (s, nfc, nfd) := inputs[i];
        var c, d := Unicode.Nfc(s), Unicode.Nfd(s);
        if c != nfc { wrong := wrong + 1; Say("Nfc", s, c, nfc); }
        if d != nfd { wrong := wrong + 1; Say("Nfd", s, d, nfd); }
      }
    }
    if listed == {} { wrong := wrong + 1; print "No part about single characters\n"; }
    for n := 0 to 0x11_0000 {
      if 0xD800 <= n < 0xE000 || n as char in listed { continue; }
      var s := [n as char];
      if Unicode.Nfc(s) != s || Unicode.Nfd(s) != s { wrong := wrong + 1; print Hex(s), " has to stay as it is\n"; }
    }
    print |listed|, " characters have a line, and all others were tried\n";
  }

  // ---------------------------------------------------------------- time

  method Times() {
    Time("ASCII", ["dictionary", "house", "Unabridged", "set theory", "well-known"]);
    Time("German, NFC", ["Straße", "Mädchen", "überall", "Öffnung", "schön"]);
    Time("French, NFD", ["e\U{301}le\U{300}ve", "fore\U{302}t", "garc\U{327}on", "no\U{308}el"]);
    Time("Vietnamese, NFC", ["Việt", "nghĩa", "đường", "trưởng", "những"]);
    Time("Greek, NFC", ["ἄνθρωπος", "λόγος", "Ὀδυσσεύς", "ἀρετή"]);
    Time("Russian", ["словарь", "Москва", "ещё", "книга"]);
    Time("Arabic with marks", ["كِتَاب", "مُعَلِّم", "السَّلَام"]);
    Time("Korean", ["사전", "한국어", "안녕하세요"]);
    Time("Chinese", ["字典", "中文", "你好世界"]);
  }

  method Time(name: string, words: seq<string>) {
    var count := 0;
    for i := 0 to |words| { count := count + |words[i]|; }
    if count == 0 { return; }
    print name, ":";
    for what := 0 to 6 {
      // The best of ten: what else the machine does can only add to it.
      var n: uint32, best := 0, 1_000_000_000_000;
      var rounds: uint32 := 300_000 / Size32(count);
      for try := 0 to 10
        invariant n < 2001
      {
        var start := Clock.Monotonic();
        for round: uint32 := 0 to rounds
          invariant n < 2001
        { var more := Once(what, words); n := (n % 1000) + more; }
        var end := Clock.Monotonic();
        var time := Clock.NanosecondsBetween(start, end);
        if time < best { best := time; }
      }
      print " ", ["Nfd", "Nfc", "Fold", "Lower", "IsMark and IsPunctuation", "IsSpace and IsLetter"][what], " ", (best * 10 / (rounds as int * count + 1)) as real / 10.0, if n == 7 then "." else ",";
    }
    print "\n";
  }

  function Size32(n: int): (r: uint32) ensures r > 0 { if 0 < n < 1000 then n as uint32 else 1000 }

  method Once(what: nat, words: seq<string>) returns (n: uint32)
    ensures n < 1001
  {
    n := 0;
    var count := Size(words);
    for i: uint32 := 0 to count
      invariant n < 1000
    {
      var s := words[i];
      if what == 0 { s := Unicode.Nfd(s); } else if what == 1 { s := Unicode.Nfc(s); } else if what == 2 { s := Unicode.Fold(s); } else if what == 3 { s := Unicode.Lower(s); }
      else {
        var size := Size(s);
        for k: uint32 := 0 to size
          invariant n < 1000
        {
          if what == 4 { if Unicode.IsMark(s[k]) || Unicode.IsPunctuation(s[k]) { n := (n + 1) % 1000; } }
          else if Unicode.IsSpace(s[k]) || Unicode.IsLetter(s[k]) { n := (n + 1) % 1000; }
        }
      }
      if |s| == 3 { n := (n + 1) % 1000; }
    }
  }
}
