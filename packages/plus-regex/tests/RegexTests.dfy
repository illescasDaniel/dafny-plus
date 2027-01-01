module PlusRegexTests {
  import Plus.Regex
  import opened Std.Wrappers

  method {:test} FindsGroups() {
    var date :- expect Regex.Parse(@"(?<year>\d{4})-(?<month>\d\d)-(\d\d)");
    var m := date.Find("from 2026-12-31 on");
    expect m.Some?;
    expect m.value.text == "2026-12-31" && m.value.start == 5 && m.value.end == 15;
    expect m.value.Named("year") == "2026" && m.value.Named("month") == "12" && m.value.Group(3) == "31";
    expect m.value.Group(0) == "2026-12-31" && m.value.Group(4) == "" && m.value.Named("day") == "";
    expect date.Find("no date").None? && date.Find("from 2026-12-31 on", 6).None?;
    expect date.Matches("2026-12-31") && !date.Matches("2026-12-31.") && date.IsIn("2026-12-31.") && !date.IsIn("");
    var all := date.Full("2026-12-31");
    expect all.Some? && all.value.Named("year") == "2026" && date.Full(" 2026-12-31").None?;
  }

  method {:test} Replaces() {
    var number :- expect Regex.Parse(@"\d+");
    expect number.Replace("a1b22", "$1") == "a$1b$1";
    expect number.ReplaceWith("a1b22", (m: Regex.Match) => "<" + m.text + ">") == "a<1>b<22>";
    var name :- expect Regex.Parse(@"(\w+) (\w+)");
    expect name.ReplaceWith("Ada Lovelace, Alan Turing", (m: Regex.Match) => m.Group(2) + " " + m.Group(1)) == "Lovelace Ada, Turing Alan";
    var comma :- expect Regex.Parse(@"\s*[,;]\s*");
    expect comma.Split("a, b ;c") == ["a", "b", "c"] && comma.Split("") == [""] && comma.Split(",") == ["", ""];
    var none :- expect Regex.Parse("");
    expect none.Split("ab") == ["", "a", "b", ""] && none.Replace("ab", "-") == "-a-b-";
  }

  // Which of the possible ones is taken, as in Perl and JavaScript.
  method {:test} PrefersAsPerl() {
    var cases := [("a|ab", "ab", "a"), ("ab|a", "ab", "ab"), ("a*", "aab", "aa"), ("a*?", "aab", ""), ("a+?", "aab", "a"), ("<.*>", "<a><b>", "<a><b>"), ("<.*?>", "<a><b>", "<a>"),
                  ("(a|ab)(c|bcd)", "abcd", "abcd"), ("a{2}", "aaa", "aa"), ("a{1,2}?", "aaa", "a"), ("x*", "b", ""), ("(?:a|b)*c", "ababc", "ababc")];
    for i := 0 to |cases| {
      var re := Regex.Parse(cases[i].0);
      expect re.Success?, cases[i].0;
      var m := re.value.Find(cases[i].1);
      expect m.Some? && m.value.text == cases[i].2, cases[i].0;
    }
  }

  method {:test} KnowsPlaces() {
    var cases := [("^b", "a\nb", 0), ("(?m)^b", "a\nb", 1), ("a$", "a\nb", 0), ("(?m)a$", "a\nb", 1), ("a$", "ba", 1), ("a$", "a\n", 0), (@"\bon\b", "on, one, son on", 2), (@"\Bon", "on, one, son on", 1),
                  (@"\Aa", "aa", 1), (@"a\z", "aa", 1), (".", "a\nb", 2), ("(?s).", "a\nb", 3), (@"\b", "ab cd", 4), ("$", "", 1)];
    for i := 0 to |cases| {
      var re := Regex.Parse(cases[i].0);
      expect re.Success?, cases[i].0;
      var all := re.value.All(cases[i].1);
      expect |all| == cases[i].2, cases[i].0;
      expect re.value.IsIn(cases[i].1) == (|all| > 0), cases[i].0;
    }
  }

  method {:test} KnowsCharacters() {
    var cases := [(@"[a-c]+", "abcd", "abc"), (@"[^a-c]+", "abcdé\n", "dé\n"), (@"[\d.]+", "v1.25", "1.25"), (@"[\w-]+", "a-b c", "a-b"), (@"[]a]", "]", ""), (@"[\]a]+", "a]", "a]"), (@"\x41\u0042\u{1F600}", "AB😀", "AB😀"),
                  (@"(?i)ÑU", "ñu", "ñu"), (@"(?i)[a-c]+", "aBC", "aBC"), (@"(?i)[^a]", "A", ""), (@"a(?i:b)c", "aBc", "aBc"), (@"a(?i:b)c", "aBC", ""), (@"\$\.\\\/", @"$.\/", @"$.\/"), (@"😀+", "😀😀", "😀😀"),
                  (@"[^\W\d]+", "12ab", "ab"), (@"\s\S", "a b", " b"), (@"[\t-\r]", "\n", "\n"), (@"\D\W", "1a é", "a "), (@"[a-]+", "a-", "a-")];
    for i := 0 to |cases| {
      var re := Regex.Parse(cases[i].0);
      if cases[i].0 == "[]a]" { expect re.Failure?; continue; }
      expect re.Success?, cases[i].0;
      var m := re.value.Find(cases[i].1);
      expect (if m.Some? then m.value.text else "") == cases[i].2, cases[i].0;
    }
  }

  method {:test} SaysWhatIsWrong() {
    var cases := [("a(b", "a ( has no )"), ("a)b", "without its ( at character 2"), ("*a", "nothing to repeat"), ("a**", "only one of"), ("[a", "has no ]"), ("[b-a]", "from one character to a later one"), (@"\1", "same text as a group"),
                  ("(?=a)", "look ahead"), ("(?<!a)b", "look ahead or back"), (@"\p", @"\p is not known"), ("\\", "stands alone"), ("a{2", "a { counts"), ("a{,2}", "counts"), ("a{3,2}", "smaller"), ("a{2000}", "up to 1000"),
                  ("(?<a>x)(?<b>z)(?<a>y)", "two groups have one name, a, at character 15"), (@"\ud800", "number of a character"), ("\\u{}", "number of a character"), ("((a{100}){100}){100}", "too large"), ("a(?i)b", "stand at the beginning"), ("[[:alpha:]]", "[:alpha:]"), ("(?<1a>x)", "a group with a name")];
    for i := 0 to |cases| {
      var re := Regex.Parse(cases[i].0);
      expect re.Failure?, cases[i].0;
      expect Contains(re.error, cases[i].1), re.error;
    }
  }

  predicate Contains(s: string, t: string) { exists i {:trigger s[i..]} | 0 <= i <= |s| - |t| :: t <= s[i..] }

  method {:test} EscapesText() {
    var text := @"1+1=2? (a[0]^{b}|$c.\d*) - é";
    var re :- expect Regex.Parse(Regex.Escape(text));
    expect re.Matches(text) && !re.Matches("1+1=2");
    var m := re.Find("x" + text + "x");
    expect m.Some? && m.value.text == text;
  }

  method {:test} KnowsAllOtherCharacters() {
    var cases := [("[^b-dc-f]", "abcdefg", "ag"), ("[^x-za-c]", "wxyzabcd", "wd"), (@"[^\0-`{-\u{10FFFF}]", "`az{", "az"), (@"[^\u{D7FF}]", "\U{D7FF}\U{E000}", "\U{E000}"), (@"[^\u{E000}]", "\U{D7FF}\U{E000}", "\U{D7FF}"),
                  ("[^aaa]", "aba", "b"), (@"[^\D3-5]", "1a35x7", "17"), (@"[^\w\W]", "a -", "")];
    for i := 0 to |cases| {
      var re :- expect Regex.Parse(cases[i].0);
      var all := re.All(cases[i].1);
      expect seq(|all|, k requires 0 <= k < |all| => if |all[k].text| == 1 then all[k].text[0] else '?') == cases[i].2, cases[i].0;
    }
    // Many ranges in one, from the last to the first.
    var letters := seq(4900, i requires 0 <= i < 4900 => (0x4E00 + 2 * (4899 - i)) as char);
    var none :- expect Regex.Parse("[^" + letters + "]");
    expect !none.IsIn(letters) && none.Matches("\U{4E01}") && none.Matches("\U{10FFFF}") && none.Matches("\U{4DFF}");
  }

  method {:test} HasNoGroupWithoutName() {
    var re :- expect Regex.Parse("(x)(?<y>y)");
    var m := re.Find("xy");
    expect m.Some? && m.value.Named("") == "" && m.value.Named("y") == "y" && m.value.Group(1) == "x";
  }

  // The marks of many groups, each set in one step.
  method {:test} KnowsManyGroups() {
    var re :- expect Regex.Parse("a(b)" + seq(800, i requires 0 <= i < 800 => if i % 2 == 0 then '(' else ')') + "(b)(?:c|d){300}c");
    var text := "xx" + "a" + "bb" + seq(300, _ => 'd') + "c";
    var m := re.Find(text);
    expect m.Some? && m.value.start == 2 && m.value.end == |text| && |m.value.groups| == 403;
    expect m.value.Group(1) == "b" && m.value.Group(402) == "b" && m.value.groups[2] == Some("") && m.value.groups[401] == Some("");
  }

  // Patterns for which others need forever, and one with too many lists for a table: 2^12.
  method {:test} NeedsNoLuck() {
    var many := seq(20000, _ => 'a');
    var patterns := ["(a*)*b", "(a|a)*b", "(a+)+$b", "(.*)(.*)(.*)(.*)(.*)[^a]", "(?:a?){20}a{20}b"];
    for i := 0 to |patterns| {
      var re := Regex.Parse(patterns[i]);
      expect re.Success?, patterns[i];
      expect !re.value.Matches(many), patterns[i];
    }
    var wide :- expect Regex.Parse("(?:a|b)*a(?:a|b){12}");
    expect wide.search.table.None?;
    expect wide.Matches("bbabbbbbbbbbbbb") && !wide.Matches("bbbbbbbbbbbbbbb") && wide.IsIn("c" + "abbbbbbbbbbbb");
    var all := wide.All("bbabbbbbbbbbbbbcabbbbbbbbbbbb");
    expect |all| == 2 && all[0].end == 15 && all[1].start == 16;
    expect wide.Full("bbabbbbbbbbbbbb").Some?;
  }

  // Close to the limits: how far it goes, and that it says so behind them.
  method {:test} KnowsItsLimits() {
    var fits := [("a{1000}", 1000, true), ("a{1000}", 999, false), ("^a{1,1000}$", 1000, true), ("^a{1,1000}$", 1001, false), ("a.{990}", 991, true), ("(?:(?:a{10}){10}){10}", 1000, true)];
    for i := 0 to |fits| {
      var re := Regex.Parse(fits[i].0);
      expect re.Success?, fits[i].0;
      expect re.value.Matches(seq(fits[i].1, _ => 'a')) == fits[i].2, fits[i].0;
    }
  }

  method {:test} KnowsLimitsOfTexts() {
    var long := Letters();
    var literal :- expect Regex.Parse(Regex.Escape(long));
    expect literal.IsIn("..." + long + "...") && !literal.IsIn(long[1..]);
    var letters := seq(900, i requires 0 <= i < 900 => (0x4E00 + 3 * i) as char);
    var words :- expect Regex.Parse(letters);
    expect words.Matches(letters);
  }

  function Letters(): string { seq(2000, i requires 0 <= i < 2000 => 'a' + (((i + i / 26) % 26) as char)) }

  method {:test} SaysTooLarge() {
    var long := Letters();
    var refused := [long + long, "(?:a?){900}", "(?:a?|b?){300}", "(?:[ab]{1000}){1000}"];
    for i := 0 to |refused| {
      var re := Regex.Parse(refused[i]);
      expect re.Failure? && Contains(re.error, "too large"), refused[i];
    }
  }

  // One after the other, not one in the other: that would end with the stack.
  method {:test} FindsManyWithoutTable() {
    var re :- expect Regex.Parse("(?:a|b)*a(?:a|b){14}|c");
    expect re.search.table.None?;
    expect |re.All(seq(100_000, _ => 'c'))| == 100_000 && |re.Split(seq(100_000, _ => 'c'))| == 100_001;
  }
}
