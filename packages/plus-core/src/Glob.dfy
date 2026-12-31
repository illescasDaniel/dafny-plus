// Plus.Glob: patterns for paths, as in a shell and in .gitignore. Pure and verified.
//
//   Glob.Matches("src/**/*.dfy", "src/a/b/Main.dfy")
//
//   *      any characters but /            ?       one character but /
//   **     in place of a folder's name: any number of folders, also none; at the end: all that is below
//   [a-z]  one of these; [!a-z] another one           {dfy,md}  one of these; they can hold patterns
//   \*     the character itself
//
// Every text is a pattern: a [ or { that is not closed stands for itself. The time grows with the length of the path times that of the pattern, never faster.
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

  // One list for each choice of the braces, and no more than 1000: what is beyond them does not match.
  function Parse(pattern: string): seq<seq<Token>> {
    var texts := Choices(pattern, 1000);
    seq(|texts|, i requires 0 <= i < |texts| => TokensOf(texts[i], 0, true))
  }

  const Most := 1000

  // a{b,c}d is abd and acd.
  function Choices(pattern: string, fuel: nat): (r: seq<string>)
    ensures |r| <= Most
    decreases fuel, 1
  {
    if fuel == 0 then []
    else
      match Brace(pattern, 0)
      case None => [pattern]
      case Some((open, close, parts)) => Each(pattern[..open], parts, if close < |pattern| then pattern[close + 1..] else "", fuel - 1)
  }

  function Each(before: string, parts: seq<string>, after: string, fuel: nat): (r: seq<string>)
    ensures |r| <= Most
    decreases fuel, 2, |parts|
  {
    if parts == [] then []
    else
      var first := Choices(before + parts[0] + after, fuel);
      var rest := if |first| >= Most then [] else Each(before, parts[1..], after, fuel);
      var all := first + rest;
      if |all| <= Most then all else all[..Most]
  }

  // The first { that is closed and has a comma: where it is, where it ends, and what is between the commas.
  function Brace(s: string, i: nat): (r: Option<(nat, nat, seq<string>)>)
    ensures r.Some? ==> r.value.0 < |s|
    decreases |s| - i
  {
    if i >= |s| then None
    else if s[i] == '\\' then Brace(s, i + 2)
    else if s[i] == '{' then
      match Parts(s, i + 1, 0, "", [])
      case Some((close, parts)) => if |parts| > 1 then Some((i, close, parts)) else Brace(s, i + 1)
      case None => Brace(s, i + 1)
    else Brace(s, i + 1)
  }

  function {:tailrecursion} Parts(s: string, i: nat, depth: nat, part: string, done: seq<string>): Option<(nat, seq<string>)>
    decreases |s| - i
  {
    if i >= |s| then None
    else if s[i] == '\\' && i + 1 < |s| then Parts(s, i + 2, depth, part + s[i..i + 2], done)
    else if s[i] == '{' then Parts(s, i + 1, depth + 1, part + [s[i]], done)
    else if s[i] == '}' then (if depth == 0 then Some((i, done + [part])) else Parts(s, i + 1, depth - 1, part + [s[i]], done))
    else if s[i] == ',' && depth == 0 then Parts(s, i + 1, depth, "", done + [part])
    else Parts(s, i + 1, depth, part + [s[i]], done)
  }

  // isStart: does the name of a file or a folder begin here?
  function TokensOf(s: string, i: nat, isStart: bool): seq<Token>
    decreases |s| - i
  { if i >= |s| then [] else var (token, next, starts) := TokenAt(s, i, isStart); [token] + TokensOf(s, next, starts) }

  // What is at i, where it ends, and isStart for there.
  function TokenAt(s: string, i: nat, isStart: bool): (r: (Token, nat, bool))
    requires i < |s|
    ensures r.1 > i
  {
    if s[i] == '\\' && i + 1 < |s| then (Exactly(s[i + 1]), i + 2, false)
    else if s[i] == '*' then
      if isStart && i + 1 < |s| && s[i + 1] == '*' && (i + 2 == |s| || s[i + 2] == '/') then (if i + 2 == |s| then (Everything, i + 2, false) else (Folders, i + 3, true))
      else (Many, i + 1, false)
    else if s[i] == '?' then (Any, i + 1, false)
    else if s[i] == '[' then
      var isNot := i + 1 < |s| && (s[i + 1] == '!' || s[i + 1] == '^');
      match RangesAt(s, if isNot then i + 2 else i + 1, [])
      case Some((ranges, end)) => (OneOf(ranges, isNot), end, false)
      case None => (Exactly('['), i + 1, false)
    else (Exactly(s[i]), i + 1, s[i] == '/')
  }

  // Up to the ], which can also be the first one of them.
  function RangesAt(s: string, i: nat, done: seq<(char, char)>): (r: Option<(seq<(char, char)>, nat)>)
    ensures r.Some? ==> r.value.1 > i
    decreases |s| - i
  {
    if i >= |s| then None
    else if s[i] == ']' && done != [] then Some((done, i + 1))
    else if i + 2 < |s| && s[i + 1] == '-' && s[i + 2] != ']' then RangesAt(s, i + 3, done + [(s[i], s[i + 2])])
    else RangesAt(s, i + 1, done + [(s[i], s[i])])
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
