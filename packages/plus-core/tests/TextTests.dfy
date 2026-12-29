module PlusCoreTests.TextTests {
  import Plus.Text
  import opened Std.Wrappers

  method {:test} SplitKeepsEmptyPieces() {
    expect Text.Split("a,b,,c", ',') == ["a", "b", "", "c"];
    expect Text.Split("", ',') == [""];
    expect Text.Split(",", ',') == ["", ""];
    expect Text.Split("no separator", ',') == ["no separator"];
  }

  method {:test} SplitByPredicate() {
    expect Text.SplitBy("a b\tc", Text.IsWhitespace) == ["a", "b", "c"];
  }

  method {:test} JoinPutsSeparatorBetween() {
    expect Text.Join(["a", "b", "c"], ", ") == "a, b, c";
    expect Text.Join(["only"], ", ") == "only";
    expect Text.Join([], ", ") == "";
  }

  method {:test} JoinUndoesSplit() {
    var s := "one,two,,three,";
    expect Text.Join(Text.Split(s, ','), ",") == s;
  }

  method {:test} Trimming() {
    expect Text.Trim("  \t hello world \r\n") == "hello world";
    expect Text.TrimStart("  x ") == "x ";
    expect Text.TrimEnd("  x ") == "  x";
    expect Text.Trim(" \n\t ") == "";
    expect Text.Trim("") == "";
  }

  method {:test} LinesHandleBothTerminators() {
    expect Text.Lines("a\nb\r\nc") == ["a", "b", "c"];
    expect Text.Lines("a\nb\n") == ["a", "b"];
    expect Text.Lines("a\n\nb") == ["a", "", "b"];
    expect Text.Lines("") == [];
    expect Text.Lines("\n") == [""];
  }

  method {:test} WordsSkipWhitespaceRuns() {
    expect Text.Words("  to be\tor \n not ") == ["to", "be", "or", "not"];
    expect Text.Words(" \n ") == [];
  }

  method {:test} Searching() {
    expect Text.Count("banana", 'a') == 3;
    expect Text.IndexOf("banana", 'n') == Some(2);
    expect Text.LastIndexOf("banana", 'n') == Some(4);
    expect Text.IndexOf("banana", 'x') == None;
    expect Text.LastIndexOf("", 'x') == None;
    expect Text.StartsWith("banana", "ban") && !Text.StartsWith("banana", "nan");
    expect Text.EndsWith("banana", "nana") && !Text.EndsWith("na", "banana");
  }

  method {:test} AsciiCase() {
    expect Text.ToLowerAscii("Content-TYPE: Ñ") == "content-type: Ñ";
    expect Text.ToUpperAscii("get ñ") == "GET ñ";
    expect Text.EqualsIgnoreAsciiCase("Content-Type", "content-type");
    expect !Text.EqualsIgnoreAsciiCase("Content-Type", "content_type");
    expect Text.CountWhere("a b\tc", Text.IsWhitespace) == 2;
  }

  // Long inputs must not overflow the stack or take quadratic time.
  method {:test} LongInput() {
    var line := "alpha beta gamma\n";
    var text := "";
    var n := 20000;
    for i := 0 to n { text := text + line; }
    expect |Text.Lines(text)| == n;
    expect |Text.Words(text)| == 3 * n;
    expect Text.Count(text, '\n') == n;
    expect Text.Join(Text.Split(text, '\n'), "\n") == text;
    expect |Text.Trim(text)| == |text| - 1;
  }

  method {:test} FindAndReplace() {
    expect Text.Find("a-b-c", "-") == Some(1);
    expect Text.Find("a-b-c", "-", 2) == Some(3);
    expect Text.Find("abc", "x") == None;
    expect Text.Find("aab", "ab") == Some(1);
    expect Text.Find("ab", "abc") == None;
    expect Text.Find(seq(1_000_000, _ => 'a'), "aab") == None;
    expect Text.Contains("abc", "bc") && Text.Contains("abc", "") && !Text.Contains("abc", "cb");
    expect Text.Replace("aXbXc", "X", "--") == "a--b--c";
    expect Text.Replace("aaa", "aa", "b") == "ba" && Text.Replace("abab", "b", "") == "aa" && Text.Replace("", "a", "b") == "";
    var long := Text.Repeat('a', 300_000);
    expect Text.Replace(long, "a", "bb") == Text.Repeat('b', 600_000);
  }

  method {:test} CountsWithoutMaking() {
    var texts := ["", " ", "a", " a", "a ", "one two", "  one \t\n two  three ", "\n\n", "a b c d"];
    for i := 0 to |texts| {
      expect Text.CountWords(texts[i]) == |Text.Words(texts[i])|, texts[i];
    }
    expect Text.EqualsIgnoreAsciiCase("Content-Type", "content-TYPE") && !Text.EqualsIgnoreAsciiCase("a", "ab")
        && !Text.EqualsIgnoreAsciiCase("[", "{") && !Text.EqualsIgnoreAsciiCase("Ñ", "ñ");
  }
}
