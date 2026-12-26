// Plus.Text: splitting, joining, trimming and line handling for `string`.
// Pure and verified. Functions that walk long inputs have `by method` bodies, so compiled
// code runs as loops (no deep recursion, no quadratic slicing).
module Plus.Text {
  import opened Std.Wrappers

  // ---------------------------------------------------------------- characters

  // ASCII whitespace: space, tab, line feed, vertical tab, form feed, carriage return.
  predicate IsWhitespace(c: char) {
    c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == 11 as char || c == 12 as char
  }

  // The predicate "is exactly `c`". A named function, so that every use denotes the same value.
  function IsChar(c: char): char -> bool {
    x => x == c
  }

  predicate StartsWith(s: string, prefix: string) {
    prefix <= s
  }

  predicate EndsWith(s: string, suffix: string) {
    |suffix| <= |s| && s[|s| - |suffix|..] == suffix
  }

  // ---------------------------------------------------------------- searching

  // Number of occurrences of `c` in `s`.
  function Count(s: string, c: char): (n: nat)
    ensures n <= |s|
  {
    if |s| == 0 then 0 else Count(s[..|s| - 1], c) + (if s[|s| - 1] == c then 1 else 0)
  } by method {
    n := 0;
    for i := 0 to |s|
      invariant n == Count(s[..i], c)
    {
      assert s[..i + 1][..i] == s[..i];
      if s[i] == c { n := n + 1; }
    }
    assert s[..|s|] == s;
  }

  // Index of the first occurrence of `c`.
  function IndexOf(s: string, c: char): (r: Option<nat>)
    ensures r.Some? ==> r.value < |s| && s[r.value] == c && c !in s[..r.value]
    ensures r.None? ==> c !in s
  {
    if |s| == 0 then None
    else if s[0] == c then Some(0)
    else
      var rest := IndexOf(s[1..], c);
      if rest.Some? then
        assert s[..rest.value + 1] == [s[0]] + s[1..][..rest.value];
        Some(rest.value + 1)
      else
        assert s == [s[0]] + s[1..];
        None
  } by method {
    for i := 0 to |s|
      invariant c !in s[..i]
    {
      if s[i] == c {
        IndexOfUnique(s, c, i);
        return Some(i);
      }
      assert s[..i + 1] == s[..i] + [s[i]];
    }
    assert s[..|s|] == s;
    return None;
  }

  // Index of the last occurrence of `c`.
  function LastIndexOf(s: string, c: char): (r: Option<nat>)
    ensures r.Some? ==> r.value < |s| && s[r.value] == c && c !in s[r.value + 1..]
    ensures r.None? ==> c !in s
  {
    if |s| == 0 then None
    else if s[|s| - 1] == c then Some(|s| - 1)
    else
      var rest := LastIndexOf(s[..|s| - 1], c);
      if rest.Some? then
        assert s[rest.value + 1..] == s[..|s| - 1][rest.value + 1..] + [s[|s| - 1]];
        rest
      else
        assert s == s[..|s| - 1] + [s[|s| - 1]];
        None
  } by method {
    var i := |s|;
    while i > 0
      invariant 0 <= i <= |s|
      invariant c !in s[i..]
    {
      i := i - 1;
      if s[i] == c {
        LastIndexOfUnique(s, c, i);
        return Some(i);
      }
      assert s[i..] == [s[i]] + s[i + 1..];
    }
    assert s[0..] == s;
    return None;
  }

  // The postcondition of IndexOf determines its result.
  lemma IndexOfUnique(s: string, c: char, i: nat)
    requires i < |s| && s[i] == c && c !in s[..i]
    ensures IndexOf(s, c) == Some(i)
  {
    var r := IndexOf(s, c);
    if r.None? {
      assert s[i] in s;
    } else if r.value < i {
      assert s[..i][r.value] == c;
    } else if r.value > i {
      assert s[..r.value][i] == c;
    }
  }

  // The postcondition of LastIndexOf determines its result.
  lemma LastIndexOfUnique(s: string, c: char, i: nat)
    requires i < |s| && s[i] == c && c !in s[i + 1..]
    ensures LastIndexOf(s, c) == Some(i)
  {
    var r := LastIndexOf(s, c);
    if r.None? {
      assert s[i] in s;
    } else if r.value < i {
      assert s[r.value + 1..][i - r.value - 1] == c;
    } else if r.value > i {
      assert s[i + 1..][r.value - i - 1] == c;
    }
  }

  // ---------------------------------------------------------------- split and join

  // Cuts `s` at every character for which `isSeparator` holds. The separators are dropped,
  // empty pieces are kept, and the result always has at least one piece:
  //   SplitBy("a,,b", IsChar(',')) == ["a", "", "b"]      SplitBy("", f) == [""]
  function SplitBy(s: string, isSeparator: char -> bool): (parts: seq<string>)
    ensures |parts| >= 1
  {
    if |s| == 0 then [""]
    else
      var rest := SplitBy(s[1..], isSeparator);
      if isSeparator(s[0]) then [""] + rest else [[s[0]] + rest[0]] + rest[1..]
  } by method {
    // Right to left: `s[i..end]` is the piece being grown, `tail` the finished pieces after it.
    var i, end := |s|, |s|;
    var tail: seq<string> := [];
    assert s[i..] == "" && s[i..end] == "";
    while i > 0
      invariant 0 <= i <= end <= |s|
      invariant SplitBy(s[i..], isSeparator) == [s[i..end]] + tail
    {
      i := i - 1;
      assert s[i..][1..] == s[i + 1..];
      if isSeparator(s[i]) {
        tail := [s[i + 1..end]] + tail;
        end := i;
        assert s[i..end] == "";
      } else {
        assert [s[i]] + s[i + 1..end] == s[i..end];
      }
    }
    assert s[0..] == s;
    return [s[..end]] + tail;
  }

  // Cuts `s` at every `separator`: Split("a,b", ',') == ["a", "b"].
  // Inverse of Join (lemmas JoinSplit and SplitJoin).
  function Split(s: string, separator: char): (parts: seq<string>)
    ensures |parts| >= 1
  {
    SplitBy(s, IsChar(separator))
  }

  // Concatenates `parts` with `separator` between neighbours.
  function Join(parts: seq<string>, separator: string): string {
    if |parts| == 0 then ""
    else if |parts| == 1 then parts[0]
    else parts[0] + separator + Join(parts[1..], separator)
  } by method {
    var i := |parts|;
    var acc := "";
    while i > 0
      invariant 0 <= i <= |parts|
      invariant acc == Join(parts[i..], separator)
    {
      i := i - 1;
      assert parts[i..][1..] == parts[i + 1..];
      if i == |parts| - 1 {
        acc := parts[i];
      } else {
        acc := parts[i] + separator + acc;
      }
    }
    assert parts[0..] == parts;
    return acc;
  }

  // Drops the empty strings from `parts`.
  function NonEmpty(parts: seq<string>): (r: seq<string>)
    ensures forall p <- r :: p != "" && p in parts
  {
    if |parts| == 0 then []
    else (if parts[0] == "" then [] else [parts[0]]) + NonEmpty(parts[1..])
  } by method {
    r := [];
    for i := 0 to |parts|
      invariant NonEmpty(parts) == r + NonEmpty(parts[i..])
    {
      assert parts[i..][1..] == parts[i + 1..];
      if parts[i] != "" { r := r + [parts[i]]; }
    }
  }

  // The maximal runs of non-whitespace characters: Words("  to be\tor ") == ["to", "be", "or"].
  function Words(s: string): (words: seq<string>)
    ensures forall w <- words :: w != "" && forall c <- w :: !IsWhitespace(c)
  {
    PartsHaveNoSeparator(s, IsWhitespace);
    NonEmpty(SplitBy(s, IsWhitespace))
  }

  // ---------------------------------------------------------------- trimming

  // Removes leading whitespace.
  function TrimStart(s: string): (r: string)
    ensures |r| <= |s| && r == s[|s| - |r|..]
    ensures |r| > 0 ==> !IsWhitespace(r[0])
  {
    if |s| > 0 && IsWhitespace(s[0]) then TrimStart(s[1..]) else s
  } by method {
    var i := 0;
    assert s[0..] == s;
    while i < |s| && IsWhitespace(s[i])
      invariant 0 <= i <= |s|
      invariant TrimStart(s) == TrimStart(s[i..])
    {
      assert s[i..][1..] == s[i + 1..];
      i := i + 1;
    }
    return s[i..];
  }

  // Removes trailing whitespace.
  function TrimEnd(s: string): (r: string)
    ensures r <= s
    ensures |r| > 0 ==> !IsWhitespace(r[|r| - 1])
  {
    if |s| > 0 && IsWhitespace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
  } by method {
    var i := |s|;
    assert s[..|s|] == s;
    while i > 0 && IsWhitespace(s[i - 1])
      invariant 0 <= i <= |s|
      invariant TrimEnd(s) == TrimEnd(s[..i])
    {
      assert s[..i][..i - 1] == s[..i - 1];
      i := i - 1;
    }
    return s[..i];
  }

  // Removes whitespace at both ends.
  function Trim(s: string): (r: string)
    ensures |r| <= |s|
    ensures |r| > 0 ==> !IsWhitespace(r[0]) && !IsWhitespace(r[|r| - 1])
  {
    TrimEnd(TrimStart(s))
  }

  // ---------------------------------------------------------------- lines

  // Removes one trailing carriage return, if present.
  function StripCarriageReturn(line: string): (r: string)
    ensures r <= line
  {
    if |line| > 0 && line[|line| - 1] == '\r' then line[..|line| - 1] else line
  }

  // The lines of `s`. Lines end at "\n" or "\r\n"; the terminator of the last line is optional,
  // so Lines("a\nb\n") == Lines("a\nb") == ["a", "b"], Lines("") == [] and Lines("\n") == [""].
  function Lines(s: string): (lines: seq<string>)
    ensures forall line <- lines :: '\n' !in line
  {
    if |s| == 0 then []
    else
      var body := if s[|s| - 1] == '\n' then s[..|s| - 1] else s;
      var parts := Split(body, '\n');
      PartsHaveNoSeparator(body, IsChar('\n'));
      var lines := seq(|parts|, i requires 0 <= i < |parts| => StripCarriageReturn(parts[i]));
      assert forall i, c | 0 <= i < |lines| && c in lines[i] :: lines[i] <= parts[i] && c in parts[i];
      lines
  }

  // ---------------------------------------------------------------- lemmas

  // No piece of a split contains a separator.
  lemma PartsHaveNoSeparator(s: string, isSeparator: char -> bool)
    ensures forall p <- SplitBy(s, isSeparator), c <- p :: !isSeparator(c)
  {
    if |s| > 0 {
      PartsHaveNoSeparator(s[1..], isSeparator);
    }
  }

  // A text without separators is a single piece.
  lemma SplitWithoutSeparator(s: string, isSeparator: char -> bool)
    requires forall c <- s :: !isSeparator(c)
    ensures SplitBy(s, isSeparator) == [s]
  {
    if |s| > 0 {
      assert s == [s[0]] + s[1..];
      assert s[0] in s && forall c <- s[1..] :: c in s;
      SplitWithoutSeparator(s[1..], isSeparator);
    }
  }

  // Splitting `first + [separator] + rest` cuts off `first` when it has no separator itself.
  lemma SplitAtFirstSeparator(first: string, separator: char, rest: string, isSeparator: char -> bool)
    requires isSeparator(separator)
    requires forall c <- first :: !isSeparator(c)
    ensures SplitBy(first + [separator] + rest, isSeparator) == [first] + SplitBy(rest, isSeparator)
  {
    var s := first + [separator] + rest;
    if |first| == 0 {
      assert s[1..] == rest;
    } else {
      assert s[1..] == first[1..] + [separator] + rest;
      SplitAtFirstSeparator(first[1..], separator, rest, isSeparator);
      assert [s[0]] + first[1..] == first;
    }
  }

  // Splitting then joining with the same separator gives back the text.
  lemma JoinSplit(s: string, separator: char)
    ensures Join(Split(s, separator), [separator]) == s
  {
    var isSeparator := IsChar(separator);
    if |s| > 0 {
      var rest := SplitBy(s[1..], isSeparator);
      JoinSplit(s[1..], separator);
      if isSeparator(s[0]) {
        assert ([""] + rest)[1..] == rest;
      } else {
        var parts := [[s[0]] + rest[0]] + rest[1..];
        assert SplitBy(s, isSeparator) == parts;
        if |rest| > 1 {
          assert parts[1..] == rest[1..];
        }
      }
    }
  }

  // Joining then splitting gives back the pieces, when no piece contains the separator.
  // (`parts` must be non-empty: Join([], _) == "" and Split("", _) == [""].)
  lemma SplitJoin(parts: seq<string>, separator: char)
    requires |parts| >= 1
    requires forall p <- parts :: separator !in p
    ensures Split(Join(parts, [separator]), separator) == parts
  {
    var isSeparator := IsChar(separator);
    if |parts| == 1 {
      SplitWithoutSeparator(parts[0], isSeparator);
    } else {
      SplitJoin(parts[1..], separator);
      SplitAtFirstSeparator(parts[0], separator, Join(parts[1..], [separator]), isSeparator);
    }
  }

  // A split has one more piece than there are separators.
  lemma SplitCount(s: string, separator: char)
    ensures |Split(s, separator)| == Count(s, separator) + 1
  {
    if |s| > 0 {
      SplitCount(s[1..], separator);
      CountFromFront(s, separator);
    }
  }

  // Count, unfolded at the front instead of the back.
  lemma CountFromFront(s: string, c: char)
    requires |s| > 0
    ensures Count(s, c) == (if s[0] == c then 1 else 0) + Count(s[1..], c)
  {
    if |s| > 1 {
      var init := s[..|s| - 1];
      CountFromFront(init, c);
      assert init[1..] == s[1..][..|s| - 2];
    }
  }

  lemma TrimStartIsIdentity(s: string)
    requires |s| == 0 || !IsWhitespace(s[0])
    ensures TrimStart(s) == s
  {}

  lemma TrimEndIsIdentity(s: string)
    requires |s| == 0 || !IsWhitespace(s[|s| - 1])
    ensures TrimEnd(s) == s
  {}

  lemma TrimIsIdempotent(s: string)
    ensures Trim(Trim(s)) == Trim(s)
  {
    var t := Trim(s);
    TrimStartIsIdentity(t);
    TrimEndIsIdentity(t);
  }

  // Lines of a text that ends with a line feed: split what is before it.
  lemma LinesOfTerminated(body: string)
    ensures |Lines(body + "\n")| == |Split(body, '\n')|
    ensures forall i | 0 <= i < |Split(body, '\n')| ::
              Lines(body + "\n")[i] == StripCarriageReturn(Split(body, '\n')[i])
  {
    var s := body + "\n";
    assert s[..|s| - 1] == body;
  }

  // Lines undoes "join with \n and terminate with \n".
  lemma LinesOfJoin(lines: seq<string>)
    requires |lines| >= 1
    requires forall line <- lines :: '\n' !in line && !EndsWith(line, "\r")
    ensures Lines(Join(lines, "\n") + "\n") == lines
  {
    var body := Join(lines, "\n");
    assert body == Join(lines, ['\n']) by { assert "\n" == ['\n']; }
    assert Split(body, '\n') == lines by { SplitJoin(lines, '\n'); }
    LinesOfTerminated(body);
    var result := Lines(body + "\n");
    forall i | 0 <= i < |lines|
      ensures result[i] == lines[i]
    {
      var line := lines[i];
      assert line in lines;
      if |line| > 0 && line[|line| - 1] == '\r' {
        assert line[|line| - 1..] == "\r";
        assert EndsWith(line, "\r");
      }
    }
  }
}
