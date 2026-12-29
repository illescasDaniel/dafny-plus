// Plus.Text: splitting, joining, trimming and line handling for `string`.
// Pure and verified. Functions that walk long inputs have `by method` bodies, so compiled
// code runs as loops (no deep recursion, no quadratic slicing).
module Plus.Text {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers

  // ---------------------------------------------------------------- characters

  // ASCII whitespace: space, tab, line feed, vertical tab, form feed, carriage return.
  predicate IsWhitespace(c: char) {
    c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\U{B}' || c == '\U{C}'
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

  // ---------------------------------------------------------------- case (ASCII only)

  function ToLowerAsciiChar(c: char): char {
    if 'A' <= c <= 'Z' then c + ' ' else c
  }

  function ToUpperAsciiChar(c: char): char {
    if 'a' <= c <= 'z' then c - ' ' else c
  }

  // Lower-cases the letters A to Z and leaves every other character alone.
  function ToLowerAscii(s: string): (r: string)
    ensures |r| == |s|
  {
    seq(|s|, i requires 0 <= i < |s| => ToLowerAsciiChar(s[i]))
  } by method {
    r := Changed(s, ToLowerAsciiChar);
  }

  // Upper-cases the letters a to z and leaves every other character alone.
  function ToUpperAscii(s: string): (r: string)
    ensures |r| == |s|
  {
    seq(|s|, i requires 0 <= i < |s| => ToUpperAsciiChar(s[i]))
  } by method {
    r := Changed(s, ToUpperAsciiChar);
  }

  // Every character changed by `change`, or `s` itself when nothing changes.
  method Changed(s: string, change: char -> char) returns (r: string)
    ensures |r| == |s| && forall i | 0 <= i < |s| :: r[i] == change(s[i])
  {
    var n := Size(s);
    var i: uint32 := 0;
    while i < n && change(s[i]) == s[i]
      invariant i <= n && forall k | 0 <= k < i as int :: change(s[k]) == s[k]
    {
      i := i + 1;
    }
    if i == n { return s; }
    var a := new char[n];
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: a[k] == change(s[k])
    {
      a[i] := change(s[i]);
    }
    return a[..];
  }

  // Equality that ignores the case of ASCII letters.
  predicate EqualsIgnoreAsciiCase(a: string, b: string) {
    ToLowerAscii(a) == ToLowerAscii(b)
  } by method {
    if |a| != |b| { return false; }
    var n := Size(a);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: ToLowerAsciiChar(a[k]) == ToLowerAsciiChar(b[k])
    {
      if a[i] != b[i] && ToLowerAsciiChar(a[i]) != ToLowerAsciiChar(b[i]) {
        assert ToLowerAscii(a)[i] != ToLowerAscii(b)[i];
        return false;
      }
    }
    return true;
  }

  // ---------------------------------------------------------------- searching

  // Whether `t` is in `s` at position `i`.
  predicate At(s: string, i: nat, t: string) {
    i + |t| <= |s| && s[i..i + |t|] == t
  } by method {
    // In place: most comparisons end at the first characters.
    if i + |t| > |s| { return false; }
    var size := Size(s);
    var from, k, n := i as uint32, 0 as uint32, |t| as uint32;
    while k < n
      invariant k <= n && s[i..i + k as nat] == t[..k]
    {
      if s[from + k] != t[k] {
        assert s[i..i + |t|][k] != t[k];
        return false;
      }
      assert s[i..i + k as nat + 1] == s[i..i + k as nat] + [s[from + k]];
      k := k + 1;
    }
    assert t[..k] == t;
    return true;
  }

  // Position of the first character from `start` on for which `p` does not hold; |s| if there is none.
  // The building block for parsers that walk a text by position.
  function SkipWhile(s: string, start: nat, p: char -> bool): (end: nat)
    requires start <= |s|
    ensures start <= end <= |s|
    ensures forall k | start <= k < end :: p(s[k])
    ensures end < |s| ==> !p(s[end])
    decreases |s| - start
  {
    if start < |s| && p(s[start]) then SkipWhile(s, start + 1, p) else start
  } by method {
    var n := Size(s);
    var i := start as uint32;
    while i < n && p(s[i])
      invariant start <= i as nat <= |s|
      invariant SkipWhile(s, start, p) == SkipWhile(s, i as nat, p)
    {
      i := i + 1;
    }
    return i as nat;
  }

  // Position of the first occurrence of `t` from `start` on. An empty `t` occurs everywhere.
  // Compares at every place where `t` can start: |s| * |t| steps at worst, for texts like "aaaa...", and
  // about |s| for ordinary ones.
  function Find(s: string, t: string, start: nat := 0): (r: Option<nat>)
    requires start <= |s|
    ensures r.Some? ==> start <= r.value && At(s, r.value, t) && forall k | start <= k < r.value :: !At(s, k, t)
    ensures r.None? ==> forall k | start <= k :: !At(s, k, t)
    decreases |s| - start
  {
    if start + |t| > |s| then None
    else if At(s, start, t) then Some(start)
    else Find(s, t, start + 1)
  } by method {
    var i := start;
    while i + |t| <= |s|
      invariant start <= i <= |s|
      invariant Find(s, t, start) == Find(s, t, i)
      decreases |s| - i
    {
      if |t| == 0 { return Some(i); }
      // Jump to the next character that can start an occurrence.
      var first := t[0];
      var next := SkipWhile(s, i, c => c != first);
      FindSkips(s, t, i, next);
      i := next;
      if i + |t| > |s| { return None; }
      if At(s, i, t) { return Some(i); }
      i := i + 1;
    }
    return None;
  }

  // No occurrence starts at a character that is not the first of `t`.
  lemma FindSkips(s: string, t: string, from: nat, to: nat)
    requires |t| > 0
    requires from <= to && to <= |s|
    requires forall k | from <= k < to :: s[k] != t[0]
    ensures Find(s, t, from) == Find(s, t, to)
    decreases |s| - from
  {
    if from < to {
      if At(s, from, t) {
        assert s[from..from + |t|][0] == t[0];
      }
      FindSkips(s, t, from + 1, to);
    }
  }

  // `s` with a '?' for every control character: for text from outside in a log or a terminal, where it could
  // otherwise make up lines or change colours.
  function Printable(s: string): (r: string)
    ensures |r| == |s| && forall i | 0 <= i < |r| :: !IsControl(r[i])
  {
    seq(|s|, i requires 0 <= i < |s| => if IsControl(s[i]) then '?' else s[i])
  } by method {
    r := Changed(s, c => if IsControl(c) then '?' else c);
  }

  // Also the ends of lines and the changes of direction that Unicode has, which can make a line look like another one.
  predicate IsControl(c: char) {
    c < ' ' || '\U{7f}' <= c <= '\U{9f}' || '\U{2028}' <= c <= '\U{202e}' || '\U{2066}' <= c <= '\U{2069}'
  }

  predicate Contains(s: string, t: string) {
    Find(s, t).Some?
  }

  // Number of occurrences of `c` in `s`.
  function Count(s: string, c: char): (n: nat)
    ensures n <= |s|
  {
    if |s| == 0 then 0 else Count(s[..|s| - 1], c) + (if s[|s| - 1] == c then 1 else 0)
  } by method {
    var size := Size(s);
    var found: uint32 := 0;
    for i: uint32 := 0 to size
      invariant found as nat == Count(s[..i], c) <= i as nat
    {
      assert s[..i + 1][..i] == s[..i];
      if s[i] == c { found := found + 1; }
    }
    assert s[..|s|] == s;
    return found as nat;
  }

  // Number of characters of `s` for which `p` holds.
  function CountWhere(s: string, p: char -> bool): (n: nat)
    ensures n <= |s|
  {
    if |s| == 0 then 0 else CountWhere(s[..|s| - 1], p) + (if p(s[|s| - 1]) then 1 else 0)
  } by method {
    var size := Size(s);
    var found: uint32 := 0;
    for i: uint32 := 0 to size
      invariant found as nat == CountWhere(s[..i], p) <= i as nat
    {
      assert s[..i + 1][..i] == s[..i];
      if p(s[i]) { found := found + 1; }
    }
    assert s[..|s|] == s;
    return found as nat;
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
    var n := Size(s);
    for i: uint32 := 0 to n
      invariant c !in s[..i]
    {
      if s[i] == c {
        IndexOfUnique(s, c, i as nat);
        return Some(i as nat);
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
    var n := Size(s);
    var i := n;
    while i > 0
      invariant i <= n
      invariant c !in s[i..]
    {
      i := i - 1;
      if s[i] == c {
        LastIndexOfUnique(s, c, i as nat);
        return Some(i as nat);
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
    // Left to right into an array of exactly the right size: `done` are the finished pieces
    // (the first `k` slots), `s[start..i]` is the piece being read.
    var separators := CountWhere(s, isSeparator);
    var a := new string[separators + 1];
    var n := Size(s);
    var k: uint32, start: uint32 := 0, 0;
    ghost var done: seq<string> := [];
    ghost var whole := SplitBy(s, isSeparator);
    assert s[0..] == s && s[..0] == "";
    for i: uint32 := 0 to n
      invariant k <= i && start <= i
      invariant k as nat == CountWhere(s[..i], isSeparator) <= separators
      invariant forall j | start as nat <= j < i as nat :: !isSeparator(s[j])
      invariant |done| == k as nat && forall j | 0 <= j < k as nat :: a[j] == done[j]
      invariant whole == done + SplitBy(s[start..], isSeparator)
    {
      CountWhereStep(s, i as nat, isSeparator);
      if isSeparator(s[i]) {
        SplitByStep(s, start as nat, i as nat, isSeparator);
        ghost var rest := SplitBy(s[i + 1..], isSeparator);
        assert whole == (done + [s[start..i]]) + rest;
        a[k] := s[start..i];
        done := done + [s[start..i]];
        k, start := k + 1, i + 1;
      }
    }
    assert s[..|s|] == s;
    SplitByEnd(s, start as nat, isSeparator);
    a[k] := s[start..];
    done := done + [s[start..]];
    assert whole == done;
    assert a[..] == done;
    return a[..];
  }

  // Cuts `s` at every `separator`: Split("a,b", ',') == ["a", "b"].
  // Inverse of Join (lemmas JoinSplit and SplitJoin).
  function Split(s: string, separator: char): (parts: seq<string>)
    ensures |parts| >= 1
  {
    SplitBy(s, IsChar(separator))
  }

  // Concatenates `parts` with `separator` between neighbours.
  function Join(parts: seq<string>, separator: string): (s: string) {
    if |parts| == 0 then ""
    else if |parts| == 1 then parts[0]
    else parts[0] + separator + Join(parts[1..], separator)
  } by method {
    if |parts| == 0 { return ""; }
    var n := Size(parts);
    var out := new Buffer<char>();
    out.PutAll(parts[0]);
    for i: uint32 := 1 to n
      invariant out.Valid() && fresh(out.Own())
      invariant Join(parts, separator) == out.all + JoinRest(parts, i as nat, separator)
    {
      ghost var before := out.all;
      out.PutAll(separator);
      out.PutAll(parts[i]);
      assert parts[i..][1..] == parts[i + 1..];
      assert before + JoinRest(parts, i as nat, separator)
          == before + separator + parts[i] + JoinRest(parts, i as nat + 1, separator);
    }
    s := out.Contents();
  }

  // What Join writes after the first `i` parts.
  ghost function JoinRest(parts: seq<string>, i: nat, separator: string): string
    requires i <= |parts|
  {
    if i == |parts| then "" else separator + Join(parts[i..], separator)
  }

  // Drops the empty strings from `parts`.
  function NonEmpty(parts: seq<string>): (r: seq<string>)
    ensures forall p <- r :: p != "" && p in parts
  {
    if |parts| == 0 then []
    else (if parts[0] == "" then [] else [parts[0]]) + NonEmpty(parts[1..])
  } by method {
    var n := Size(parts);
    var a, k: uint32 := new string[n], 0;
    for i: uint32 := 0 to n
      invariant k <= i
      invariant NonEmpty(parts) == a[..k] + NonEmpty(parts[i..])
    {
      assert parts[i..][1..] == parts[i + 1..];
      if |parts[i]| != 0 {   // cheaper than comparing with ""
        ghost var done := a[..k];
        a[k] := parts[i];
        assert a[..k + 1] == done + [parts[i]];
        k := k + 1;
      }
    }
    return a[..k];
  }

  // The maximal runs of non-whitespace characters: Words("  to be\tor ") == ["to", "be", "or"].
  function Words(s: string): (words: seq<string>)
    ensures forall w <- words :: w != "" && forall c <- w :: !IsWhitespace(c)
  {
    PartsHaveNoSeparator(s, IsWhitespace);
    NonEmpty(SplitBy(s, IsWhitespace))
  }

  // How many words there are, without making them.
  function CountWords(s: string): nat {
    |Words(s)|
  } by method {
    var n := Size(s);
    var words: uint32, i, inside := 0, n, false;   // `inside`: s[i] is part of a word that is counted
    assert SplitBy(s[n..], IsWhitespace) == [""] && NonEmpty([""]) == NonEmpty([""][1..]) == [];
    while i > 0
      invariant i <= n && words <= n - i
      invariant words as nat == |Words(s[i..])| && (inside <==> SplitBy(s[i..], IsWhitespace)[0] != "")
    {
      WordsStep(s, i as nat - 1);
      i := i - 1;
      if IsWhitespace(s[i]) {
        inside := false;
      } else {
        if !inside { words := words + 1; }
        inside := true;
      }
    }
    assert s[0..] == s;
    return words as nat;
  }

  // What the character before s[i + 1..] does to its words.
  lemma WordsStep(s: string, i: nat)
    requires i < |s|
    ensures var after, all := SplitBy(s[i + 1..], IsWhitespace), SplitBy(s[i..], IsWhitespace);
      if IsWhitespace(s[i]) then all[0] == "" && |Words(s[i..])| == |Words(s[i + 1..])|
      else all[0] != "" && |Words(s[i..])| == |Words(s[i + 1..])| + (if after[0] == "" then 1 else 0)
  {
    assert s[i..][1..] == s[i + 1..];
    var after := SplitBy(s[i + 1..], IsWhitespace);
    assert NonEmpty(after) == (if after[0] == "" then [] else [after[0]]) + NonEmpty(after[1..]);
    if IsWhitespace(s[i]) {
      assert ([""] + after)[1..] == after;
    } else {
      var all := [[s[i]] + after[0]] + after[1..];
      assert SplitBy(s[i..], IsWhitespace) == all && all[1..] == after[1..];
    }
  }

  // ---------------------------------------------------------------- trimming

  // Removes leading whitespace.
  function TrimStart(s: string): (r: string)
    ensures |r| <= |s| && r == s[|s| - |r|..]
    ensures |r| > 0 ==> !IsWhitespace(r[0])
  {
    if |s| > 0 && IsWhitespace(s[0]) then TrimStart(s[1..]) else s
  } by method {
    var n := Size(s);
    var i: uint32 := 0;
    assert s[0..] == s;
    while i < n && IsWhitespace(s[i])
      invariant i <= n
      invariant TrimStart(s) == TrimStart(s[i..])
    {
      assert s[i..][1..] == s[i + 1..];
      i := i + 1;
    }
    return if i == 0 then s else s[i..];
  }

  // Removes trailing whitespace.
  function TrimEnd(s: string): (r: string)
    ensures r <= s
    ensures |r| > 0 ==> !IsWhitespace(r[|r| - 1])
  {
    if |s| > 0 && IsWhitespace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
  } by method {
    var n := Size(s);
    var i := n;
    assert s[..|s|] == s;
    while i > 0 && IsWhitespace(s[i - 1])
      invariant i <= n
      invariant TrimEnd(s) == TrimEnd(s[..i])
    {
      assert s[..i][..i - 1] == s[..i - 1];
      i := i - 1;
    }
    return if i == n then s else s[..i];
  }

  // Removes whitespace at both ends.
  function Trim(s: string): (r: string)
    ensures |r| <= |s|
    ensures |r| > 0 ==> !IsWhitespace(r[0]) && !IsWhitespace(r[|r| - 1])
  {
    TrimEnd(TrimStart(s))
  }

  // ---------------------------------------------------------------- building

  // `c`, `count` times.
  function Repeat(c: char, count: nat): (r: string)
    ensures |r| == count
  {
    seq(count, i => c)
  }

  // Puts `fill` before `s` until it has at least `width` characters. Longer texts are left alone.
  function PadStart(s: string, width: nat, fill: char := ' '): (r: string)
    ensures |r| == if |s| < width then width else |s|
    ensures EndsWith(r, s)
  {
    if |s| < width then Repeat(fill, width - |s|) + s else s
  }

  // Puts `fill` after `s` until it has at least `width` characters. Longer texts are left alone.
  function PadEnd(s: string, width: nat, fill: char := ' '): (r: string)
    ensures |r| == if |s| < width then width else |s|
    ensures StartsWith(r, s)
  {
    if |s| < width then s + Repeat(fill, width - |s|) else s
  }

  // `s` from `start` on, with every occurrence of `pattern` replaced, left to right, without overlaps.
  function ReplaceFrom(s: string, pattern: string, replacement: string, start: nat): (r: string)
    requires |pattern| > 0 && start <= |s|
    decreases |s| - start
  {
    match Find(s, pattern, start)
    case None => s[start..]
    case Some(i) => s[start..i] + replacement + ReplaceFrom(s, pattern, replacement, i + |pattern|)
  } by method {
    var i := start;
    var next := Find(s, pattern, i);
    if next.None? { return s[i..]; }
    var out := new Buffer<char>();
    while next.Some?
      invariant start <= i <= |s| && next == Find(s, pattern, i)
      invariant out.Valid() && fresh(out.Own())
      invariant ReplaceFrom(s, pattern, replacement, start) == out.all + ReplaceFrom(s, pattern, replacement, i)
      decreases |s| - i
    {
      ghost var before, rest := out.all, ReplaceFrom(s, pattern, replacement, next.value + |pattern|);
      out.PutAll(s[i..next.value]);
      out.PutAll(replacement);
      assert before + (s[i..next.value] + replacement + rest) == (before + s[i..next.value] + replacement) + rest;
      i := next.value + |pattern|;
      next := Find(s, pattern, i);
    }
    out.PutAll(s[i..]);
    r := out.Contents();
  }

  // Replaces every occurrence of `pattern`: Replace("a-b-c", "-", ", ") == "a, b, c".
  function Replace(s: string, pattern: string, replacement: string): string
    requires |pattern| > 0
  {
    ReplaceFrom(s, pattern, replacement, 0)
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
  } by method {
    if |s| == 0 { return []; }
    var parts := Split(if s[|s| - 1] == '\n' then s[..|s| - 1] else s, '\n');
    var n := Size(parts);
    var a := new string[n];
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: a[k] == StripCarriageReturn(parts[k])
    {
      a[i] := StripCarriageReturn(parts[i]);
    }
    return a[..];
  }

  // ---------------------------------------------------------------- lemmas

  // The parts of a concatenation are at consecutive positions.
  lemma AtConcat(s: string, i: nat, a: string, b: string)
    ensures At(s, i, a + b) <==> At(s, i, a) && At(s, i + |a|, b)
  {
    if At(s, i, a + b) {
      assert s[i..i + |a|] == (a + b)[..|a|];
      assert s[i + |a|..i + |a| + |b|] == (a + b)[|a|..];
    } else if At(s, i, a) && At(s, i + |a|, b) {
      assert s[i..i + |a + b|] == s[i..i + |a|] + s[i + |a|..i + |a| + |b|];
    }
  }

  // What SkipWhile promises determines its result.
  lemma SkipWhileIs(s: string, start: nat, end: nat, p: char -> bool)
    requires start <= end <= |s| && (forall k | start <= k < end :: p(s[k])) && (end < |s| ==> !p(s[end]))
    ensures SkipWhile(s, start, p) == end
  {}

  // SkipWhile stops right after `t` when `p` holds in all of it but not after it.
  lemma SkipWhileAt(s: string, i: nat, t: string, p: char -> bool)
    requires At(s, i, t)
    requires forall c <- t :: p(c)
    requires i + |t| < |s| ==> !p(s[i + |t|])
    ensures SkipWhile(s, i, p) == i + |t|
  {
    var end := SkipWhile(s, i, p);
    if end < i + |t| {
      assert s[end] == s[i..i + |t|][end - i];
      assert s[end] in t;
    }
  }

  // Replacing a text that does not occur changes nothing.
  lemma ReplaceAbsent(s: string, pattern: string, replacement: string)
    requires |pattern| > 0 && !Contains(s, pattern)
    ensures Replace(s, pattern, replacement) == s
  {}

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

  // A prefix has at most as many matching characters as the whole text.
  lemma CountWherePrefix(s: string, length: nat, p: char -> bool)
    requires length <= |s|
    ensures CountWhere(s[..length], p) <= CountWhere(s, p)
    decreases |s| - length
  {
    if length < |s| {
      assert s[..|s| - 1][..length] == s[..length];
      CountWherePrefix(s[..|s| - 1], length, p);
    } else {
      assert s[..length] == s;
    }
  }

  // Steps of the SplitBy loop.
  lemma CountWhereStep(s: string, i: nat, p: char -> bool)
    requires i < |s|
    ensures CountWhere(s[..i + 1], p) == CountWhere(s[..i], p) + (if p(s[i]) then 1 else 0)
    ensures CountWhere(s[..i + 1], p) <= CountWhere(s, p)
  {
    assert s[..i + 1][..i] == s[..i];
    CountWherePrefix(s, i + 1, p);
  }

  lemma SplitByStep(s: string, start: nat, i: nat, isSeparator: char -> bool)
    requires start <= i < |s| && isSeparator(s[i])
    requires forall j | start <= j < i :: !isSeparator(s[j])
    ensures SplitBy(s[start..], isSeparator) == [s[start..i]] + SplitBy(s[i + 1..], isSeparator)
  {
    assert s[start..] == s[start..i] + [s[i]] + s[i + 1..];
    SplitAtFirstSeparator(s[start..i], s[i], s[i + 1..], isSeparator);
  }

  lemma SplitByEnd(s: string, start: nat, isSeparator: char -> bool)
    requires start <= |s|
    requires forall j | start <= j < |s| :: !isSeparator(s[j])
    ensures SplitBy(s[start..], isSeparator) == [s[start..]]
  {
    SplitWithoutSeparator(s[start..], isSeparator);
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

  lemma ToLowerAsciiIsIdempotent(s: string)
    ensures ToLowerAscii(ToLowerAscii(s)) == ToLowerAscii(s)
  {}

  lemma ToLowerAsciiOfUpper(s: string)
    ensures ToLowerAscii(ToUpperAscii(s)) == ToLowerAscii(s)
  {}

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

  // Lines of a text that ends with a line feed: split what is before it, strip each piece.
  lemma LinesOfTerminated(body: string)
    ensures |Lines(body + "\n")| == |Split(body, '\n')|
    ensures forall i | 0 <= i < |Split(body, '\n')| ::
              Lines(body + "\n")[i] == StripCarriageReturn(Split(body, '\n')[i])
  {
    var s := body + "\n";
    assert s[..|s| - 1] == body;
  }

  lemma StripCarriageReturnIsIdentity(line: string)
    requires !EndsWith(line, "\r")
    ensures StripCarriageReturn(line) == line
  {
    if |line| > 0 && line[|line| - 1] == '\r' {
      assert line[|line| - 1..] == "\r";
    }
  }

  // Lines undoes "join with \n and terminate with \n".
  lemma LinesOfJoin(lines: seq<string>)
    requires |lines| >= 1
    requires forall line <- lines :: '\n' !in line && !EndsWith(line, "\r")
    ensures Lines(Join(lines, "\n") + "\n") == lines
  {
    var body := Join(lines, "\n");
    var pieces := Split(body, '\n');
    assert pieces == lines by {
      assert "\n" == ['\n'];
      SplitJoin(lines, '\n');
    }
    var result := Lines(body + "\n");
    LinesOfTerminated(body);
    assert |result| == |lines|;
    forall i | 0 <= i < |lines|
      ensures result[i] == lines[i]
    {
      assert result[i] == StripCarriageReturn(pieces[i]);
      assert lines[i] in lines;
      StripCarriageReturnIsIdentity(lines[i]);
    }
  }
}
