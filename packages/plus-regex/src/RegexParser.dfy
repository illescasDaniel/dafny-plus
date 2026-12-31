// Reads the text of a pattern: (?<year>\d{4})-(\d\d) becomes a Node.
module Plus.RegexParser {
  import opened Std.Wrappers
  import opened RegexRules
  import Sort

  datatype Flags = Flags(ignoresCase: bool := false, hasLines: bool := false, dotIsAll: bool := false)

  // A pattern, and the names of its groups in the order of their "("; "" has none.
  datatype Pattern = Pattern(node: Node, names: seq<string>)

  // Larger ones are refused, also after x{1000} is written out.
  const MostNodes := 5000
  const MostDepth := 200
  const Last: char := '\U{10FFFF}'

  // What was read, and where it goes on.
  type Read<T> = Result<(T, nat), string>

  function Wrong<T>(what: string, i: nat): Read<T> { Failure(what + " at character " + Number(i + 1)) }

  function Number(n: nat): string { (if n < 10 then "" else Number(n / 10)) + ["0123456789"[n % 10]] }

  function Parse(p: string): Result<Pattern, string> {
    if |p| > MostNodes then Failure("the pattern is too long")
    else
      var (flags, i) :- FlagsAtStart(p);
      var ((node, names), end) :- Choice(p, i, flags, [], 0);
      if end < |p| then Failure("there is a ) without its ( at character " + Number(end + 1))
      else if NodesIn(node) > MostNodes then Failure("the pattern is too large")
      else Success(Pattern(node, names))
  }

  function NodesIn(node: Node, others: nat := 0): nat {
    match node
    case Then(a, b, _) => var n := NodesIn(a, others + 1); NodesIn(b, n)
    case Either(a, b) => var n := NodesIn(a, others + 1); NodesIn(b, n)
    case Many(a, _) => NodesIn(a, others + 1)
    case _ => others + 1
  }

  function At(p: string, i: nat): char { if i < |p| then p[i] else '\0' }
  predicate Is(p: string, i: nat, c: char) { i < |p| && p[i] == c }

  // ---------------------------------------------------------------- flags and groups

  // (?ims) at the very beginning.
  function FlagsAtStart(p: string): (r: Read<Flags>)
    ensures r.Success? ==> r.value.1 <= |p|
  {
    if Is(p, 0, '(') && Is(p, 1, '?') && At(p, 2) in "ims" then
      var (flags, end) :- FlagsAt(p, 2, Flags());
      if Is(p, end, ')') then Success((flags, end + 1)) else Success((Flags(), 0))
    else Success((Flags(), 0))
  }

  function FlagsAt(p: string, i: nat, flags: Flags): (r: Read<Flags>)
    requires i <= |p|
    ensures r.Success? ==> i <= r.value.1 <= |p|
    decreases |p| - i
  {
    match At(p, i)
    case 'i' => FlagsAt(p, i + 1, flags.(ignoresCase := true))
    case 'm' => FlagsAt(p, i + 1, flags.(hasLines := true))
    case 's' => FlagsAt(p, i + 1, flags.(dotIsAll := true))
    case _ => Success((flags, i))
  }

  // a|b|c, up to the end or a ")".
  function Choice(p: string, i: nat, flags: Flags, names: seq<string>, depth: nat): (r: Read<(Node, seq<string>)>)
    requires i <= |p|
    ensures r.Success? ==> i <= r.value.1 <= |p| && (r.value.1 == |p| || p[r.value.1] == ')')
    decreases |p| - i, 3
  {
    if depth > MostDepth then Wrong("there are too many groups in each other", i)
    else
      var ((items, more), end) :- Sequence(p, i, flags, names, depth, []);
      if !Is(p, end, '|') then Success(((Joined(items), more), end))
      else
        var ((other, all), last) :- Choice(p, end + 1, flags, more, depth);
        Success(((Either(Joined(items), other), all), last))
  }

  function Joined(items: seq<Node>): Node { if items == [] then Nothing else JoinedTo(items, |items| - 1, items[|items| - 1]) }

  // The first k of them, and then `after`.
  function {:tailrecursion} JoinedTo(items: seq<Node>, k: nat, after: Node): Node
    requires k <= |items|
  { if k == 0 then after else JoinedTo(items, k - 1, Both(items[k - 1], after)) }

  // One item after the other, up to the end, a "|" or a ")".
  function Sequence(p: string, i: nat, flags: Flags, names: seq<string>, depth: nat, done: seq<Node>): (r: Read<(seq<Node>, seq<string>)>)
    requires i <= |p|
    ensures r.Success? ==> i <= r.value.1 <= |p| && (r.value.1 == |p| || p[r.value.1] == ')' || p[r.value.1] == '|')
    decreases |p| - i, 2
  {
    if i == |p| || p[i] == '|' || p[i] == ')' then Success(((done, names), i))
    else
      var ((item, more), end) :- Item(p, i, flags, names, depth);
      var (node, last) :- Times(p, end, item);
      Sequence(p, last, flags, more, depth, done + [node])
  }

  function Item(p: string, i: nat, flags: Flags, names: seq<string>, depth: nat): (r: Read<(Node, seq<string>)>)
    requires i < |p|
    ensures r.Success? ==> i < r.value.1 <= |p|
    decreases |p| - i, 1
  {
    match p[i]
    case '(' => Group(p, i, flags, names, depth)
    case '[' => var (ranges, end) :- Class(p, i + 1, flags); Success(((OneOf(ranges), names), end))
    case '.' => Success(((OneOf(if flags.dotIsAll then [('\0', Last)] else Not([('\n', '\n')])), names), i + 1))
    case '^' => Success(((Only(if flags.hasLines then LineStart else TextStart), names), i + 1))
    case '$' => Success(((Only(if flags.hasLines then LineEnd else TextEnd), names), i + 1))
    case '\\' =>
      (match At(p, i + 1)
       case 'b' => Success(((Only(WordEdge), names), i + 2))
       case 'B' => Success(((Only(NoWordEdge), names), i + 2))
       case 'A' => Success(((Only(TextStart), names), i + 2))
       case 'z' => Success(((Only(TextEnd), names), i + 2))
       case _ =>
         var (ranges, end) :- Escape(p, i);
         Success(((OneOf(if |ranges| == 1 then Cased(ranges, flags) else ranges), names), end)))
    case '*' => Wrong("there is nothing to repeat before the *", i)
    case '+' => Wrong("there is nothing to repeat before the +", i)
    case '?' => Wrong("there is nothing to repeat before the ?", i)
    case '{' => Wrong("a { counts, as in x{2,3}; as a character it is \\{,", i)
    case c => Success(((OneOf(Cased([(c, c)], flags)), names), i + 1))
  }

  // From "(" to its ")".
  function Group(p: string, i: nat, flags: Flags, names: seq<string>, depth: nat): (r: Read<(Node, seq<string>)>)
    requires Is(p, i, '(')
    ensures r.Success? ==> i < r.value.1 <= |p|
    decreases |p| - i, 0
  {
    if !Is(p, i + 1, '?') then Kept(p, i + 1, flags, names, depth, "")
    else if Is(p, i + 2, ':') then Inside(p, i + 3, flags, names, depth)
    else if At(p, i + 2) in "ims" then
      var (inner, end) :- FlagsAt(p, i + 2, flags);
      if Is(p, end, ':') then Inside(p, end + 1, inner, names, depth) else Wrong("flags stand at the beginning, (?i), or before a group, (?i:...),", i)
    else
      var start := if Is(p, i + 2, 'P') then i + 3 else i + 2;
      if Is(p, start, '<') && !(At(p, start + 1) in "=!") then
        var end := NameEnd(p, start + 1);
        if end == start + 1 || !Is(p, end, '>') || '0' <= p[start + 1] <= '9' then Wrong("a group with a name is (?<name>...),", i)
        else if p[start + 1..end] in names then Wrong("two groups have one name, " + p[start + 1..end] + ",", i)
        else Kept(p, end + 1, flags, names, depth, p[start + 1..end])
      else if At(p, i + 2) in "=!<" then Wrong("a pattern cannot look ahead or back", i)
      else Wrong("what follows (? is not known", i)
  }

  function NameEnd(p: string, i: nat): (end: nat)
    requires i <= |p|
    ensures i <= end <= |p|
    decreases |p| - i
  { if i < |p| && IsWord(p[i]) then NameEnd(p, i + 1) else i }

  // A group with a number, and perhaps a name. Its slots are 2k and 2k + 1; k = 0 is the whole match.
  function Kept(p: string, i: nat, flags: Flags, names: seq<string>, depth: nat, name: string): (r: Read<(Node, seq<string>)>)
    requires 0 < i <= |p|
    ensures r.Success? ==> i < r.value.1 <= |p|
    decreases |p| - i, 5
  {
    var k := |names| + 1;
    var ((node, more), end) :- Inside(p, i, flags, names + [name], depth);
    Success(((Both(Mark(2 * k), Both(node, Mark(2 * k + 1))), more), end))
  }

  function Inside(p: string, i: nat, flags: Flags, names: seq<string>, depth: nat): (r: Read<(Node, seq<string>)>)
    requires 0 < i <= |p|
    ensures r.Success? ==> i < r.value.1 <= |p|
    decreases |p| - i, 4
  {
    var ((node, more), end) :- Choice(p, i, flags, names, depth + 1);
    if Is(p, end, ')') then Success(((node, more), end + 1)) else Wrong("a ( has no ), looking for it", end)
  }

  // ---------------------------------------------------------------- how often

  function Times(p: string, i: nat, node: Node): (r: Read<Node>)
    requires i <= |p|
    ensures r.Success? ==> i <= r.value.1 <= |p|
  {
    match At(p, i)
    case '*' => Lazily(p, i + 1, node, 0, None)
    case '+' => Lazily(p, i + 1, node, 1, None)
    case '?' => Lazily(p, i + 1, node, 0, Some(1))
    case '{' =>
      var (least, end) :- CountAt(p, i + 1);
      if Is(p, end, '}') then Lazily(p, end + 1, node, least, Some(least))
      else if !Is(p, end, ',') then Wrong("a { counts, as in x{2,3}; as a character it is \\{,", i)
      else if Is(p, end + 1, '}') then Lazily(p, end + 2, node, least, None)
      else
        var (most, last) :- CountAt(p, end + 1);
        if !Is(p, last, '}') then Wrong("a { has no }", i) else if most < least then Wrong("the second number is smaller than the first", i) else Lazily(p, last + 1, node, least, Some(most))
    case _ => Success((node, i))
  }

  function CountAt(p: string, i: nat): (r: Read<nat>)
    requires i <= |p|
    ensures r.Success? ==> i < r.value.1 <= |p| && r.value.0 <= 1000
  {
    if !('0' <= At(p, i) <= '9') then Wrong("a { counts, as in x{2,3}; as a character it is \\{,", i)
    else Counted(p, i + 1, p[i] as nat - '0' as nat)
  }

  function Counted(p: string, i: nat, n: nat): (r: Read<nat>)
    requires i <= |p|
    ensures r.Success? ==> i <= r.value.1 <= |p| && r.value.0 <= 1000
    decreases |p| - i
  {
    if n > 1000 then Wrong("a pattern can count up to 1000, and not further,", i)
    else if '0' <= At(p, i) <= '9' then Counted(p, i + 1, n * 10 + (p[i] as nat - '0' as nat)) else Success((n, i))
  }

  function Lazily(p: string, i: nat, node: Node, least: nat, most: Option<nat>): (r: Read<Node>)
    requires i <= |p| && (most.Some? ==> least <= most.value)
    ensures r.Success? ==> i <= r.value.1 <= |p|
  {
    var isLazy := Is(p, i, '?');
    var end := if isLazy then i + 1 else i;
    if At(p, end) in "*+?{" then Wrong("only one of * + ? {} can follow", end)
    else if (if most.Some? then most.value else least + 1) * NodesIn(node) > MostNodes then Wrong("the pattern is too large", i)
    else Success((Repeated(node, least, most, isLazy), end))
  }

  function Repeated(node: Node, least: nat, most: Option<nat>, isLazy: bool): Node
    requires most.Some? ==> least <= most.value
    decreases least + if most.Some? then most.value else 0
  {
    if least > 0 then
      if least == 1 && most == Some(1) then node else Both(node, Repeated(node, least - 1, if most.Some? then Some(most.value - 1) else None, isLazy))
    else if most.None? then Many(node, isLazy)
    else if most.value == 0 then Nothing
    else
      var more := if most.value == 1 then node else Both(node, Repeated(node, 0, Some(most.value - 1), isLazy));
      if isLazy then Either(Nothing, more) else Either(more, Nothing)
  }

  // ---------------------------------------------------------------- characters

  const Digits: Ranges := [('0', '9')]
  const Words: Ranges := [('0', '9'), ('A', 'Z'), ('_', '_'), ('a', 'z')]
  const Spaces: Ranges := [('\t', '\r'), (' ', ' '), ('\U{A0}', '\U{A0}'), ('\U{1680}', '\U{1680}'), ('\U{2000}', '\U{200A}'), ('\U{2028}', '\U{2029}'), ('\U{202F}', '\U{202F}'), ('\U{205F}', '\U{205F}'), ('\U{3000}', '\U{3000}'), ('\U{FEFF}', '\U{FEFF}')]

  // At a "\": the characters that it stands for.
  function Escape(p: string, i: nat): (r: Read<Ranges>)
    requires Is(p, i, '\\')
    ensures r.Success? ==> i < r.value.1 <= |p|
  {
    if i + 1 == |p| then Wrong("a \\ stands alone", i)
    else
      var c := p[i + 1];
      match c
      case 'd' => Success((Digits, i + 2))
      case 'D' => Success((Not(Digits), i + 2))
      case 'w' => Success((Words, i + 2))
      case 'W' => Success((Not(Words), i + 2))
      case 's' => Success((Spaces, i + 2))
      case 'S' => Success((Not(Spaces), i + 2))
      case 'n' => Success(([('\n', '\n')], i + 2))
      case 't' => Success(([('\t', '\t')], i + 2))
      case 'r' => Success(([('\r', '\r')], i + 2))
      case 'f' => Success(([('\U{C}', '\U{C}')], i + 2))
      case 'v' => Success(([('\U{B}', '\U{B}')], i + 2))
      case '0' => if '0' <= At(p, i + 2) <= '9' then Wrong("a number of a character is \\x or \\u,", i) else Success(([('\0', '\0')], i + 2))
      case 'x' => Coded(p, i, i + 2, 2)
      case 'u' => if Is(p, i + 2, '{') then Braced(p, i, i + 3, 0) else Coded(p, i, i + 2, 4)
      case _ =>
        if '1' <= c <= '9' then Wrong("a pattern cannot ask for the same text as a group before, \\" + [c] + ",", i)
        else if IsWord(c) then Wrong("\\" + [c] + " is not known", i)
        else Success(([(c, c)], i + 2))
  }

  function HexOf(c: char): Option<nat> {
    if '0' <= c <= '9' then Some(c as nat - '0' as nat)
    else if 'a' <= c <= 'f' then Some(c as nat - 'a' as nat + 10)
    else if 'A' <= c <= 'F' then Some(c as nat - 'A' as nat + 10)
    else None
  }

  function CharOf(n: nat, at: nat, end: nat): Read<Ranges> {
    if n < 0xD800 || 0xE000 <= n < 0x11_0000 then Success(([(n as char, n as char)], end)) else Wrong("this is not the number of a character", at)
  }

  function Coded(p: string, at: nat, i: nat, count: nat): (r: Read<Ranges>)
    requires i <= |p|
    ensures r.Success? ==> r.value.1 == i + count <= |p|
  {
    if i + count > |p| || !(forall k | i <= k < i + count :: HexOf(p[k]).Some?) then Wrong("this is not the number of a character", at)
    else CharOf(HexIn(p[i..i + count]), at, i + count)
  }

  function HexIn(digits: string): nat { if digits == "" then 0 else HexIn(digits[..|digits| - 1]) * 16 + HexOf(digits[|digits| - 1]).GetOr(0) }

  // \u{1F600}
  function Braced(p: string, at: nat, i: nat, n: nat): (r: Read<Ranges>)
    requires at < i <= |p|
    ensures r.Success? ==> at < r.value.1 <= |p|
    decreases |p| - i
  {
    if Is(p, i, '}') && p[i - 1] != '{' then CharOf(n, at, i + 1)
    else match HexOf(At(p, i))
      case Some(digit) => if n < 0x11_0000 && i < |p| then Braced(p, at, i + 1, n * 16 + digit) else Wrong("this is not the number of a character", at)
      case None => Wrong("this is not the number of a character", at)
  }

  // After a "[".
  function Class(p: string, i: nat, flags: Flags): (r: Read<Ranges>)
    requires 0 < i <= |p|
    ensures r.Success? ==> i < r.value.1 <= |p|
  {
    var isNot := Is(p, i, '^');
    var start := if isNot then i + 1 else i;
    if Is(p, start, ']') then Wrong("a [ ] has nothing in it; the character is \\],", start)
    else
      var (ranges, end) :- ClassItems(p, start, []);
      var all := Cased(ranges, flags);
      Success((if isNot then Not(all) else all, end))
  }

  function ClassItems(p: string, i: nat, done: Ranges): (r: Read<Ranges>)
    requires i <= |p|
    ensures r.Success? ==> i < r.value.1 <= |p|
    decreases |p| - i
  {
    if i == |p| then Wrong("a [ has no ], looking for it", i)
    else if p[i] == ']' then Success((done, i + 1))
    else if p[i] == '[' && At(p, i + 1) in ":.=" then Wrong("a name such as [:alpha:] is not known; a [ is \\[,", i)
    else
      var (first, end) :- ClassItem(p, i);
      if Is(p, end, '-') && end + 1 < |p| && p[end + 1] != ']' then
        var (second, last) :- ClassItem(p, end + 1);
        if |first| != 1 || |second| != 1 || first[0].0 != first[0].1 || second[0].0 != second[0].1 || second[0].0 < first[0].0 then Wrong("these are not from one character to a later one; the character - is \\-,", i)
        else ClassItems(p, last, done + [(first[0].0, second[0].0)])
      else ClassItems(p, end, done + first)
  }

  function ClassItem(p: string, i: nat): (r: Read<Ranges>)
    requires i < |p|
    ensures r.Success? ==> i < r.value.1 <= |p|
  {
    if p[i] != '\\' then Success(([(p[i], p[i])], i + 1))
    else if At(p, i + 1) == 'b' then Success(([('\U{8}', '\U{8}')], i + 2))
    else Escape(p, i)
  }

  // ---------------------------------------------------------------- sets

  function Before(c: char): char
    requires c > '\0'
  { if c == '\U{E000}' then '\U{D7FF}' else (c as int - 1) as char }

  function Behind(c: char): char
    requires c < Last
  { if c == '\U{D7FF}' then '\U{E000}' else (c as int + 1) as char }

  lemma InBoth(a: Ranges, b: Ranges, c: char)
    ensures In(a + b, c) <==> In(a, c) || In(b, c)
  { if In(a, c) { var r :| r in a && r.0 <= c <= r.1; assert r in a + b; } if In(b, c) { var r :| r in b && r.0 <= c <= r.1; assert r in a + b; } }

  lemma InOne(r: (char, char), c: char)
    ensures In([r], c) <==> r.0 <= c <= r.1
  { assert r in [r]; }

  // All other characters: what is between the ranges, one after the other.
  function Not(ranges: Ranges): (r: Ranges)
    ensures forall c: char :: In(r, c) <==> !In(ranges, c)
  {
    var sorted := Sort.Sorted(ranges, ByStart());
    SortedIsSame(ranges);
    Gaps(sorted, 0, '\0')
  }

  function ByStart(): ((char, char), (char, char)) -> bool { (a: (char, char), b: (char, char)) => a.0 <= b.0 }

  lemma SortedIsSame(ranges: Ranges)
    ensures var sorted := Sort.Sorted(ranges, ByStart()); Sort.IsSorted(sorted, ByStart()) && forall c: char :: In(sorted, c) <==> In(ranges, c)
  {
    var sorted := Sort.Sorted(ranges, ByStart());
    Sort.SortedIsSorted(ranges, ByStart());
    Sort.SortedIsPermutation(ranges, ByStart());
    assert forall x :: x in sorted <==> x in ranges by { forall x ensures x in sorted <==> x in ranges { assert x in multiset(sorted) <==> x in multiset(ranges); } }
  }

  // The characters from `next` on that are in none of ranges[i..].
  function Gaps(ranges: Ranges, i: nat, next: char): (r: Ranges)
    requires i <= |ranges| && Sort.IsSorted(ranges, ByStart())
    ensures forall c: char :: In(r, c) <==> next <= c && !In(ranges[i..], c)
    decreases |ranges| - i
  {
    if i == |ranges| then
      assert forall c: char :: In([(next, Last)], c) <==> next <= c by { forall c: char ensures In([(next, Last)], c) <==> next <= c { InOne((next, Last), c); } }
      [(next, Last)]
    else
      var x := ranges[i];
      var here := if next < x.0 && x.0 <= x.1 then [(next, Before(x.0))] else [];
      var isDone := x.0 <= x.1 && next <= x.1 && x.1 == Last;
      var behind := if x.0 <= x.1 && next <= x.1 && x.1 < Last then Behind(x.1) else next;
      var rest := if isDone then [] else Gaps(ranges, i + 1, behind);
      GapIsRight(ranges, i, next, here, isDone, behind, rest);
      here + rest
  }

  lemma GapIsRight(ranges: Ranges, i: nat, next: char, here: Ranges, isDone: bool, behind: char, rest: Ranges)
    requires i < |ranges| && Sort.IsSorted(ranges, ByStart())
    requires var x := ranges[i];
      && here == (if next < x.0 && x.0 <= x.1 then [(next, Before(x.0))] else [])
      && isDone == (x.0 <= x.1 && next <= x.1 && x.1 == Last)
      && behind == (if x.0 <= x.1 && next <= x.1 && x.1 < Last then Behind(x.1) else next)
    requires if isDone then rest == [] else forall c: char :: In(rest, c) <==> behind <= c && !In(ranges[i + 1..], c)
    ensures forall c: char :: In(here + rest, c) <==> next <= c && !In(ranges[i..], c)
  {
    var x := ranges[i];
    forall c: char ensures In(here + rest, c) <==> next <= c && !In(ranges[i..], c) {
      InBoth(here, rest, c);
      assert ranges[i..] == [x] + ranges[i + 1..];
      InBoth([x], ranges[i + 1..], c);
      InOne(x, c);
      if here != [] { InOne(here[0], c); }
      // Those behind begin at x.0 or later, so none is in the gap before it.
      if c < x.0 && In(ranges[i + 1..], c) {
        var r :| r in ranges[i + 1..] && r.0 <= c <= r.1;
        var j :| 0 <= j < |ranges| - i - 1 && ranges[i + 1..][j] == r;
        assert ByStart()(ranges[i], ranges[i + 1 + j]);
      }
    }
  }

  // Capital letters with their small ones: A to Z, and the accented ones of Western Europe.
  const Capitals: Ranges := [('A', 'Z'), ('\U{C0}', '\U{D6}'), ('\U{D8}', '\U{DE}')]

  function Cased(ranges: Ranges, flags: Flags): Ranges { if flags.ignoresCase then ranges + Others(ranges, Capitals) else ranges }

  function Others(ranges: Ranges, capitals: Ranges): Ranges {
    if capitals == [] then [] else OthersOf(ranges, capitals[0]) + Others(ranges, capitals[1..])
  }

  function OthersOf(ranges: Ranges, letters: (char, char)): Ranges {
    if ranges == [] then []
    else
      var (a, b) := (ranges[0].0 as int, ranges[0].1 as int);
      var (first, last) := (letters.0 as int, letters.1 as int);
      Common(a, b, first, last, 32) + Common(a, b, first + 32, last + 32, -32) + OthersOf(ranges[1..], letters)
  }

  // What is in both, moved.
  function Common(a: int, b: int, first: int, last: int, by_: int): Ranges {
    var low, high := if a < first then first else a, if b > last then last else b;
    if low <= high && 0 <= low + by_ && high + by_ < 0xD800 then [((low + by_) as char, (high + by_) as char)] else []
  }
}
