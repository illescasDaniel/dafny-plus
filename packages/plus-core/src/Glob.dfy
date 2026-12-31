// Plus.Glob: patterns for paths, as in a shell. Pure and verified.
//
//   Glob.Matches("src/**/*.dfy", "src/a/b/Main.dfy")
//
//   *      any characters but /            ?       one character but /
//   **     in place of a folder's name: any number of folders, also none; at the end: all that is below
//   [a-z]  one of these; [!a-z] another one           {dfy,md}  one of these; they can hold patterns
//   \*     the character itself
//
// Every text is a pattern: a [ or { that is not closed stands for itself. The time grows with the length of the path times that
// of the pattern, never faster; and with the number of choices in braces, of which the first 1000 count.
module Plus.Glob {
  import opened Std.Wrappers

  datatype Token =
    | Exactly(c: char)
    | Any
    | OneOf(ranges: seq<(char, char)>, isNot: bool)
    // * and **; Folders is **/, which ends at the beginning of a name.
    | Many
    | Everything
    | Folders

  predicate Matches(pattern: string, path: string) { MatchesAny(Parse(pattern), path) }

  // For many paths: read the pattern once.
  predicate MatchesAny(patterns: seq<seq<Token>>, path: string) { exists k | 0 <= k < |patterns| :: Meets(patterns[k], path) }
  by method {
    for i := 0 to |patterns|
      invariant forall k | 0 <= k < i :: !Meets(patterns[k], path)
    { if Meets(patterns[i], path) { return true; } }
    return false;
  }

  // ---------------------------------------------------------------- reading

  // One list for each choice of the braces, and no more than 1000: a path that needs one beyond them does not match.
  function Parse(pattern: string): seq<seq<Token>> {
    var texts := Choices([pattern], if |pattern| > MostLetters then 0 else if |pattern| < 10_000 then |pattern| + 2 * Most else 3 * Most, MostTogether);
    seq(|texts|, i requires 0 <= i < |texts| => TokensOf(texts[i], 0, true, LastClosing(texts[i], 0)))
  }

  const Most := 1000
  // With these, no pattern takes more than a few seconds and some megabytes: in a longer one a { is only that, and choices end when they are so long together.
  const MostLetters := 50_000
  const MostTogether := 1_000_000

  // a{b,c}d is abd and acd. The first of `todo` is next. Each step makes one text of it, or two and more: so there are 1000 before the steps end.
  function {:tailrecursion} Choices(todo: seq<string>, steps: nat, room: nat, done: seq<string> := []): (r: seq<string>)
    requires todo != [] || done != []
    requires |done| <= Most
    ensures 0 < |r| <= Most
    decreases steps
  {
    if todo == [] || |done| == Most || (done != [] && |todo[0]| > room) then done
    else if steps == 0 then UpToMost(done + todo)
    else
      match Brace(todo[0], 0, Outside, None)
      case None => Choices(todo[1..], steps - 1, if |todo[0]| < room then room - |todo[0]| else 0, done + [todo[0]])
      case Some(braces) => Choices(UpToMost(Each(todo[0], braces) + todo[1..]), steps - 1, room, done)
  }

  function UpToMost(texts: seq<string>): (r: seq<string>)
    ensures |r| <= Most && (texts != [] ==> r != [])
  { texts[..Fitting(texts, 0, MostTogether)] }

  // How many of them: the first one always.
  function {:tailrecursion} Fitting(texts: seq<string>, i: nat, room: nat): (n: nat)
    requires i <= |texts| && i <= Most
    ensures i <= n <= |texts| && n <= Most && (i == 0 < |texts| ==> n > 0)
    decreases |texts| - i
  { if i == |texts| || i == Most || (i > 0 && |texts[i]| > room) then i else Fitting(texts, i + 1, if |texts[i]| < room then room - |texts[i]| else 0) }

  function Each(text: string, braces: Braces): (r: seq<string>)
    requires braces.commas != []
    ensures r != []
  {
    var Braces(open, close, commas) := braces;
    var before, after := Part(text, 0, open), Part(text, close + 1, |text|);
    [before + Part(text, open + 1, commas[0]) + after]
    + seq(|commas|, i requires 0 <= i < |commas| => before + Part(text, commas[i] + 1, if i + 1 < |commas| then commas[i + 1] else close) + after)
  }

  function Part(s: string, from: nat, to: nat): string { if from <= to <= |s| then s[from..to] else "" }

  // Where a { is, where it ends, and the commas in between that are its own.
  datatype Braces = Braces(open: nat, close: nat, commas: seq<nat>)

  // Those that are open here, the last one first.
  datatype Open = Outside | Inside(at: nat, commas: seq<nat>, around: Open)

  // The first { that is closed and has a comma, in one pass.
  function {:tailrecursion} Brace(s: string, i: nat, open: Open, best: Option<Braces>): (r: Option<Braces>)
    requires best.Some? ==> best.value.commas != []
    ensures r.Some? ==> r.value.commas != []
    decreases |s| - i
  {
    if i >= |s| then best
    else if s[i] == '\\' then Brace(s, i + 2, open, best)
    else if s[i] == '{' then Brace(s, i + 1, Inside(i, [], open), best)
    else if s[i] == ',' && open.Inside? then Brace(s, i + 1, open.(commas := open.commas + [i]), best)
    else if s[i] == '}' && open.Inside? then
      var first := if open.commas != [] && (best.None? || open.at < best.value.open) then Some(Braces(open.at, i, open.commas)) else best;
      if first.Some? && open.around.Outside? then first else Brace(s, i + 1, open.around, first)
    else Brace(s, i + 1, open, best)
  }

  // Where the last ] without a \ is, or 0. After it, nobody has to look for one again.
  function {:tailrecursion} LastClosing(s: string, i: nat, last: nat := 0): nat
    decreases |s| - i
  { if i >= |s| then last else if s[i] == '\\' then LastClosing(s, i + 2, last) else LastClosing(s, i + 1, if s[i] == ']' then i else last) }

  // isStart: does the name of a file or a folder begin here?
  function TokensOf(s: string, i: nat, isStart: bool, last: nat): seq<Token>
    decreases |s| - i
  { if i >= |s| then [] else var (token, next, starts) := TokenAt(s, i, isStart, last); [token] + TokensOf(s, next, starts, last) }

  // What is at i, where it ends, and isStart for there.
  function TokenAt(s: string, i: nat, isStart: bool, last: nat): (r: (Token, nat, bool))
    requires i < |s|
    ensures r.1 > i
  {
    if s[i] == '\\' && i + 1 < |s| then (Exactly(s[i + 1]), i + 2, false)
    else if s[i] == '*' then
      if isStart && i + 1 < |s| && s[i + 1] == '*' && (i + 2 == |s| || s[i + 2] == '/') then (if i + 2 == |s| then (Everything, i + 2, false) else (Folders, i + 3, true))
      else (Many, i + 1, false)
    else if s[i] == '?' then (Any, i + 1, false)
    else if s[i] == '[' && i < last then
      var isNot := i + 1 < |s| && (s[i + 1] == '!' || s[i + 1] == '^');
      match RangesAt(s, if isNot then i + 2 else i + 1, [])
      case Some((ranges, end)) => (OneOf(ranges, isNot), end, false)
      case None => (Exactly('['), i + 1, false)
    else (Exactly(s[i]), i + 1, s[i] == '/')
  }

  // The character at i in [ ], and where it ends: behind a \ it is itself, also a ] or a -.
  function InClass(s: string, i: nat): (r: (char, nat))
    requires i < |s|
    ensures i < r.1 <= |s|
  { if s[i] == '\\' && i + 1 < |s| then (s[i + 1], i + 2) else (s[i], i + 1) }

  // Up to the ], which can also be the first one of them.
  function RangesAt(s: string, i: nat, done: seq<(char, char)>): (r: Option<(seq<(char, char)>, nat)>)
    ensures r.Some? ==> r.value.1 > i
    decreases |s| - i
  {
    if i >= |s| then None
    else if s[i] == ']' && done != [] then Some((done, i + 1))
    else
      var (c, next) := InClass(s, i);
      if next + 1 < |s| && s[next] == '-' && s[next + 1] != ']' then (var (to, end) := InClass(s, next + 1); RangesAt(s, end, done + [(c, to)]))
      else RangesAt(s, next, done + [(c, c)])
  }

  // ---------------------------------------------------------------- what a pattern means

  predicate Fits(token: Token, c: char) {
    match token
    case Exactly(e) => c == e
    case Any => c != '/'
    case OneOf(ranges, isNot) => c != '/' && isNot != exists r <- ranges :: r.0 <= c <= r.1
    case Many => c != '/'
    case _ => true
  }

  predicate Meets(tokens: seq<Token>, path: string) {
    Means(tokens, 0, path, 0)
  } by method {
    // One row for each place in the path, from its end: which rests of the pattern fit to what is behind this place.
    var row := Row(tokens, path, |path|, [], |tokens|);
    for k := |path| downto 0
      invariant |row| == |tokens| + 1 && forall j | 0 <= j <= |tokens| :: row[j] == Means(tokens, j, path, k)
    { row := Row(tokens, path, k, row, |tokens|); }
    return row[0];
  }

  // Does tokens[j..] stand for path[i..]?
  ghost predicate Means(tokens: seq<Token>, j: nat, path: string, i: nat)
    requires j <= |tokens| && i <= |path|
    decreases |path| - i, |tokens| - j
  {
    if j == |tokens| then i == |path|
    else
      match tokens[j]
      case Many => Means(tokens, j + 1, path, i) || (i < |path| && path[i] != '/' && Means(tokens, j, path, i + 1))
      case Everything => Means(tokens, j + 1, path, i) || (i < |path| && Means(tokens, j, path, i + 1))
      case Folders => ((i == 0 || path[i - 1] == '/') && Means(tokens, j + 1, path, i)) || (i < |path| && Means(tokens, j, path, i + 1))
      case token => i < |path| && Fits(token, path[i]) && Means(tokens, j + 1, path, i + 1)
  }

  // The row for place i, given the one for i + 1; from its end, so `done` has the last ones.
  method Row(tokens: seq<Token>, path: string, i: nat, next: seq<bool>, size: nat) returns (row: seq<bool>)
    requires i <= |path| && size == |tokens|
    requires i < |path| ==> |next| == |tokens| + 1 && forall j | 0 <= j <= |tokens| :: next[j] == Means(tokens, j, path, i + 1)
    ensures |row| == |tokens| + 1 && forall j | 0 <= j <= |tokens| :: row[j] == Means(tokens, j, path, i)
  {
    var a := new bool[size + 1];
    var isIn := i < |path|;
    a[size] := !isIn;
    for j := size downto 0
      invariant forall k | j <= k <= size :: a[k] == Means(tokens, k, path, i)
    {
      a[j] := match tokens[j]
        case Many => a[j + 1] || (isIn && path[i] != '/' && next[j])
        case Everything => a[j + 1] || (isIn && next[j])
        case Folders => ((i == 0 || path[i - 1] == '/') && a[j + 1]) || (isIn && next[j])
        case token => isIn && Fits(token, path[i]) && next[j + 1];
    }
    return a[..];
  }
}
