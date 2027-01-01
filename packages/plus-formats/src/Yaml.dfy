// Plus.Yaml: YAML 1.2 (https://yaml.org), read into Json, so that a schema can make your own datatype of it, and written from it.
module Plus.Yaml {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Json
  import Format
  import Text
  import Toml
  import Parse_ = Parse
  import Schema

  type Source = Toml.Source
  type Problem = Toml.Problem

  // A place in the text, and where its line begins.
  datatype Place = Place(at: uint32, line: uint32) {
    function Column(): uint32 { if line <= at then at - line else 0 }
  }

  ghost predicate IsPlace(s: Source, p: Place) { p.line <= p.at && p.at as int <= |s| }

  // &name keeps a value for *name, and how many characters it stands for. `copied` counts what each * adds, as a few lines can stand for more than fits in any memory.
  datatype Env = Env(anchors: map<string, (Json, nat)>, copied: nat)

  // So many characters, and ten times the text.
  const MostCopied: nat := 1_000_000
  const MaxDepth: nat := 200

  ghost predicate IsRight(env: Env) { forall name <- env.anchors :: Toml.HasDistinctNames(env.anchors[name].0) }

  // A value, and the place after it.
  datatype Got = Got(value: Json, end: Place, env: Env)

  type Read = Result<Got, Problem>

  // What every reader promises: it goes on, not back.
  ghost predicate Fine(s: Source, i: uint32, r: Read) { r.Success? ==> IsPlace(s, r.value.end) && i <= r.value.end.at && IsRight(r.value.env) && Toml.HasDistinctNames(r.value.value) }

  function Wrong<T>(message: string, i: uint32): Result<T, Problem> { Failure(Toml.Problem(message, i)) }

  // ---------------------------------------------------------------- characters and lines

  predicate IsBlank(c: char) { c == ' ' || c == '\t' }
  predicate IsBreak(c: char) { c == '\n' || c == '\r' }
  predicate IsFlow(c: char) { c == ',' || c == '[' || c == ']' || c == '{' || c == '}' }

  // Also true at the end of the text.
  predicate IsSpaceAt(s: Source, i: uint32) { i >= |s| as uint32 || IsBlank(s[i]) || IsBreak(s[i]) }

  predicate Is(s: Source, i: uint32, c: char) { i < |s| as uint32 && s[i] == c }

  // "- ", "? " and ": ".
  predicate IsMark(s: Source, i: uint32, c: char) { i < |s| as uint32 && s[i] == c && IsSpaceAt(s, i + 1) }

  function AfterBreak(s: Source, i: uint32): (r: uint32)
    requires i as int < |s|
    ensures i < r && r as int <= |s|
  { if s[i] == '\r' && Is(s, i + 1, '\n') then i + 2 else i + 1 }

  function BreakFrom(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s| && (r as int < |s| ==> IsBreak(s[r]))
    decreases |s| - i as int
  { if i < |s| as uint32 && !IsBreak(s[i]) then BreakFrom(s, i + 1) else i }

  function Blanks(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s| && (r as int < |s| ==> !IsBlank(s[r]))
    decreases |s| - i as int
  { if i < |s| as uint32 && IsBlank(s[i]) then Blanks(s, i + 1) else i }

  // The next thing that is no blank, line end or comment.
  function Next(s: Source, i: uint32, line: uint32): (p: Place)
    requires line <= i && i as int <= |s|
    ensures IsPlace(s, p) && i <= p.at && line <= p.line
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Place(i, line)
    else if IsBlank(s[i]) then Next(s, i + 1, line)
    else if IsBreak(s[i]) then var next := AfterBreak(s, i); Next(s, next, next)
    else if s[i] == '#' && (i == line || IsBlank(s[i - 1])) then
      var end := BreakFrom(s, i);
      if end == |s| as uint32 then Place(end, line) else var next := AfterBreak(s, end); Next(s, next, next)
    else Place(i, line)
  }

  predicate OnlySpaces(s: Source, i: uint32, end: uint32)
    requires i <= end && end as int <= |s|
    decreases end - i
  { if i == end then true else if s[i] == ' ' then OnlySpaces(s, i + 1, end) else false }

  // The same outside of [ ] and { }, where the column says what belongs together. So a tab cannot be before a value.
  function NextBlock(s: Source, i: uint32, line: uint32): (r: Result<Place, Problem>)
    requires line <= i && i as int <= |s|
    ensures r.Success? ==> IsPlace(s, r.value) && i <= r.value.at && line <= r.value.line
  {
    var p := Next(s, i, line);
    if p.line != line && p.at < |s| as uint32 && !OnlySpaces(s, p.line, p.at) then Wrong("a line is indented with spaces, not with tabs", p.at) else Success(p)
  }

  // How many spaces are at the beginning of its line. Tabs may follow them, but do not count.
  function Spaces(s: Source, p: Place): uint32
    requires IsPlace(s, p)
  { SpacesEnd(s, p.line, p.at - p.line) - p.line }

  // --- and ... at the beginning of a line.
  predicate IsMarker(s: Source, i: uint32) { |s| as uint32 >= 3 && i <= |s| as uint32 - 3 && (s[i] == '-' || s[i] == '.') && s[i + 1] == s[i] && s[i + 2] == s[i] && IsSpaceAt(s, i + 3) }

  predicate IsEnd(s: Source, p: Place) { p.at >= |s| as uint32 || (p.at == p.line && IsMarker(s, p.at)) }

  // ---------------------------------------------------------------- texts

  function Lines(n: nat): string { Text.Repeat('\n', n) }

  // From a line end to the next line with something in it: how many empty lines there are, and where it goes on.
  function Fold(s: Source, i: uint32, empty: nat): (r: (nat, Place))
    requires i as int < |s| && IsBreak(s[i])
    ensures IsPlace(s, r.1) && i < r.1.at && i < r.1.line && (r.1.at as int < |s| ==> !IsBreak(s[r.1.at]) && !IsBlank(s[r.1.at]))
    decreases |s| - i as int
  {
    var line := AfterBreak(s, i);
    var j := Blanks(s, line);
    if j < |s| as uint32 && IsBreak(s[j]) then Fold(s, j, empty + 1) else (empty, Place(j, line))
  }

  // One line end is a space, and more are one less.
  function Folded(empty: nat): string { if empty == 0 then " " else Lines(empty) }

  // Where a text without quotes ends in its line, without the blanks behind it.
  function PlainEnd(s: Source, i: uint32, last: uint32, inFlow: bool): (r: uint32)
    requires last <= i && i as int <= |s|
    ensures last <= r && r as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 || IsBreak(s[i]) then last
    else if IsBlank(s[i]) then PlainEnd(s, i + 1, last, inFlow)
    else if s[i] == ':' && (IsSpaceAt(s, i + 1) || (inFlow && IsFlow(s[i + 1]))) then last
    else if s[i] == '#' && last < i then last
    else if inFlow && IsFlow(s[i]) then last
    else PlainEnd(s, i + 1, i + 1, inFlow)
  }

  predicate CanBegin(s: Source, i: uint32, inFlow: bool)
    requires i as int < |s|
  {
    if s[i] == '-' || s[i] == '?' || s[i] == ':' then !IsSpaceAt(s, i + 1) && !(inFlow && IsFlow(s[i + 1]))
    else !IsFlow(s[i]) && s[i] !in "#&*!|>'\"%@`"
  }

  // A text without quotes, also over several lines, which are indented at least to `floor`.
  function PlainAt(s: Source, i: uint32, line: uint32, floor: uint32, inFlow: bool, done: string): (r: Result<(string, Place), Problem>)
    requires line <= i && i as int < |s|
    ensures r.Success? ==> IsPlace(s, r.value.1) && i <= r.value.1.at && line <= r.value.1.line
    decreases |s| - i as int
  {
    var end := PlainEnd(s, i, i, inFlow);
    var text := done + s[i..end];
    var j := Blanks(s, end);
    if j < |s| as uint32 && IsBreak(s[j]) then
      var (empty, p) := Fold(s, j, 0);
      if !IsEnd(s, p) && Spaces(s, p) >= floor && s[p.at] != '#' && !(inFlow && (IsFlow(s[p.at]) || (s[p.at] == ':' && (IsSpaceAt(s, p.at + 1) || IsFlow(s[p.at + 1]))))) then
        PlainAt(s, p.at, p.line, floor, inFlow, text + Folded(empty))
      else Success((text, Place(end, line)))
    else Success((text, Place(end, line)))
  }

  // '...' from `start` on, where '' is one of them.
  function SingleAt(s: Source, i: uint32, line: uint32, floor: uint32, start: uint32, done: string): (r: Result<(string, Place), Problem>)
    requires line <= i && start <= i && i as int <= |s|
    ensures r.Success? ==> IsPlace(s, r.value.1) && i < r.value.1.at && line <= r.value.1.line
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Wrong("a text has no end", start)
    else if s[i] == '\'' then (if Is(s, i + 1, '\'') then SingleAt(s, i + 2, line, floor, i + 2, done + s[start..i + 1]) else Success((done + s[start..i], Place(i + 1, line))))
    else if IsBreak(s[i]) then
      var (empty, p) := Fold(s, i, 0);
      if IsEnd(s, p) || Spaces(s, p) < floor then Wrong("a text goes on in a line that is not indented", p.at)
      else SingleAt(s, p.at, p.line, floor, p.at, done + Trimmed(s, start, i) + Folded(empty))
    else SingleAt(s, i + 1, line, floor, start, done)
  }

  // s[start..end] without the blanks at its end.
  function Trimmed(s: Source, start: uint32, end: uint32): string
    requires start <= end && end as int <= |s|
    decreases end - start
  { if start < end && IsBlank(s[end - 1]) then Trimmed(s, start, end - 1) else s[start..end] }

  function DoubleAt(s: Source, i: uint32, line: uint32, floor: uint32, start: uint32, done: string): (r: Result<(string, Place), Problem>)
    requires line <= i && start <= i && i as int <= |s|
    ensures r.Success? ==> IsPlace(s, r.value.1) && i < r.value.1.at && line <= r.value.1.line
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Wrong("a text has no end", start)
    else if s[i] == '"' then Success((done + s[start..i], Place(i + 1, line)))
    else if s[i] == '\\' then
      if i + 1 < |s| as uint32 && IsBreak(s[i + 1]) then
        var (empty, p) := Fold(s, i + 1, 0);    // the line goes on, without a space
        if IsEnd(s, p) || Spaces(s, p) < floor then Wrong("a text goes on in a line that is not indented", p.at)
        else DoubleAt(s, p.at, p.line, floor, p.at, done + s[start..i] + Lines(empty))
      else
        var (c, next) :- EscapeAt(s, i);
        DoubleAt(s, next, line, floor, next, done + s[start..i] + [c])
    else if IsBreak(s[i]) then
      var (empty, p) := Fold(s, i, 0);
      if IsEnd(s, p) || Spaces(s, p) < floor then Wrong("a text goes on in a line that is not indented", p.at)
      else DoubleAt(s, p.at, p.line, floor, p.at, done + Trimmed(s, start, i) + Folded(empty))
    else DoubleAt(s, i + 1, line, floor, start, done)
  }

  function EscapeAt(s: Source, i: uint32): (r: Result<(char, uint32), Problem>)
    requires i as int < |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    if i + 1 == |s| as uint32 then Wrong("a \\ stands alone", i)
    else
      match s[i + 1]
      case '0' => Success(('\0', i + 2))
      case 'a' => Success(('\U{7}', i + 2))
      case 'v' => Success(('\U{B}', i + 2))
      case ' ' => Success((' ', i + 2))
      case '\t' => Success(('\t', i + 2))
      case '/' => Success(('/', i + 2))
      case 'N' => Success(('\U{85}', i + 2))
      case '_' => Success(('\U{A0}', i + 2))
      case 'L' => Success(('\U{2028}', i + 2))
      case 'P' => Success(('\U{2029}', i + 2))
      case 'u' => (match PairAt(s, i) case Some(c) => Success((c, i + 12)) case None => Toml.EscapeAt(s, i))
      case _ => Toml.EscapeAt(s, i)
  }

  // \ud83d\ude00 is one character, as in JSON.
  function PairAt(s: Source, i: uint32): (r: Option<char>)
    requires i as int < |s|
    ensures r.Some? ==> i as int + 12 <= |s|
  {
    match UnitAt(s, i)
    case Some(high) =>
      if !(0xD800 <= high < 0xDC00) then None
      else (match UnitAt(s, i + 6) case Some(low) => if 0xDC00 <= low < 0xE000 then Some((0x1_0000 + (high - 0xD800) * 0x400 + (low - 0xDC00)) as char) else None case None => None)
    case None => None
  }

  function UnitAt(s: Source, i: uint32): (r: Option<uint32>)
    requires i as int <= |s|
    ensures r.Some? ==> i as int + 6 <= |s| && r.value < 0x1_0000
  {
    if |s| as uint32 - i < 6 || s[i] != '\\' || s[i + 1] != 'u' then None
    else
      match (Toml.HexDigit(s[i + 2]), Toml.HexDigit(s[i + 3]), Toml.HexDigit(s[i + 4]), Toml.HexDigit(s[i + 5]))
      case (Some(a), Some(b), Some(c), Some(d)) => Some(a * 0x1000 + b * 0x100 + c * 0x10 + d)
      case _ => None
  }

  // ---- | and >

  // The lines of a text that is indented by `indent`, without that. A line with only spaces is "".
  function TextLines(s: Source, i: uint32, indent: uint32, done: seq<string>): (r: (seq<string>, uint32))
    requires i as int <= |s|
    ensures i <= r.1 && r.1 as int <= |s|
    decreases |s| - i as int
  {
    var j := SpacesEnd(s, i, indent);
    if i == |s| as uint32 then (done, i)
    else if j < |s| as uint32 && !IsBreak(s[j]) && (j - i < indent || IsMarker(s, i)) then (done, i)
    else
      var end := BreakFrom(s, j);
      var more := done + [s[j..end]];
      if end == |s| as uint32 then (more, end) else TextLines(s, AfterBreak(s, end), indent, more)
  }

  // Up to `most` spaces.
  function SpacesEnd(s: Source, i: uint32, most: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s| && r - i <= most
    decreases most
  { if most > 0 && Is(s, i, ' ') then SpacesEnd(s, i + 1, most - 1) else i }

  // How far the first line with something in it is indented; a line before it may not have more spaces. None: there is no line that is indented to `floor`.
  function IndentFrom(s: Source, i: uint32, floor: uint32, most: uint32): (r: Result<Option<uint32>, Problem>)
    requires i as int <= |s|
    decreases |s| - i as int
  {
    var j := SpacesEnd(s, i, 0xFFFF_FFFF);
    var here := j - i;
    if j == |s| as uint32 then Success(if here >= floor && here > 0 then Some(if here > most then here else most) else if most > 0 then Some(most) else None)
    else if IsBreak(s[j]) then IndentFrom(s, AfterBreak(s, j), floor, if here > most then here else most)
    else if here < floor || (here == 0 && IsMarker(s, i)) then Success(if most > 0 then Some(most) else None)
    else if here < most then Wrong("a line without a text is indented further than the text", i)
    else Success(Some(here))
  }

  datatype Style = Style(isFolded: bool, keeps: char, indent: uint32)

  // |2- and the like, up to the end of the line.
  function StyleAt(s: Source, i: uint32, style: Style): (r: Result<(Style, uint32), Problem>)
    requires i as int <= |s|
    ensures r.Success? ==> i <= r.value.1 && r.value.1 as int <= |s| && r.value.0.indent <= 9
    decreases |s| - i as int
  {
    if style.indent > 9 then Wrong("this is not known after | or >", i)
    else if i < |s| as uint32 && (s[i] == '-' || s[i] == '+') && style.keeps == ' ' then StyleAt(s, i + 1, style.(keeps := s[i]))
    else if i < |s| as uint32 && '1' <= s[i] <= '9' && style.indent == 0 then StyleAt(s, i + 1, style.(indent := s[i] as uint32 - '0' as uint32))
    else
      var j := Blanks(s, i);
      var end := if Is(s, j, '#') && j > i then BreakFrom(s, j) else j;
      if end == |s| as uint32 then Success((style, end)) else if IsBreak(s[end]) then Success((style, AfterBreak(s, end))) else Wrong("this is not known after | or >", i)
  }

  function CountEmpty(lines: seq<string>, end: nat): (n: nat)
    requires end <= |lines|
    ensures n <= end
  { if end > 0 && lines[end - 1] == "" then CountEmpty(lines, end - 1) + 1 else 0 }

  function BlockTextAt(s: Source, i: uint32, floor: uint32): (r: Result<(string, uint32), Problem>)
    requires i as int < |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    var (style, start) :- StyleAt(s, i + 1, Style(s[i] == '>', ' ', 0));
    var found :- if style.indent > 0 then Success(None) else IndentFrom(s, start, floor, 0);
    var indent := if style.indent > 0 then (if 0 < floor < 0x7FFF_FFFF then floor - 1 + style.indent else style.indent) else match found case Some(n) => if n < floor then floor else n case None => floor;
    var (lines, end) := TextLines(s, start, indent, []);
    var _ :- if Is(s, end, '\t') then Wrong("a line is indented with spaces, not with tabs", end) else Success(true);
    var empty := CountEmpty(lines, |lines|);
    var full := |lines| - empty;
    var text := if style.isFolded then Text.Join(FoldLines(lines[..full], 0, false, false, []), "") else Text.Join(lines[..full], "\n");
    var tail := if style.keeps == '-' then "" else if style.keeps == '+' then Lines(if full == 0 then empty else empty + 1) else if full == 0 then "" else "\n";
    Success((text + tail, end))
  }

  predicate IsIndented(line: string) { line != "" && IsBlank(line[0]) }

  // Lines are joined with spaces, but not those that are indented further. `isAfter`: there was a line with something in it, and `wasIndented` says whether the last one was.
  function FoldLines(lines: seq<string>, i: nat, isAfter: bool, wasIndented: bool, done: seq<string>): seq<string>
    requires i <= |lines| && (isAfter ==> i > 0)
    decreases |lines| - i
  {
    if i == |lines| then done
    else if lines[i] == "" then FoldLines(lines, i + 1, isAfter, wasIndented, done + ["\n"])
    else
      var isIndented := IsIndented(lines[i]);
      var between := if !isAfter then "" else if isIndented || wasIndented then "\n" else if lines[i - 1] == "" then "" else " ";
      FoldLines(lines, i + 1, true, isIndented, done + [between, lines[i]])
  }

  // ---------------------------------------------------------------- what a text without quotes is

  // null, true and numbers, as the core schema of 1.2 has them: no and on are texts.
  function Meaning(w: string): (r: Result<Json, string>)
    ensures r.Success? ==> !r.value.Array? && !r.value.Object?
  {
    if w == "" || w == "~" || w == "null" || w == "Null" || w == "NULL" then Success(Null)
    else if w[0] !in "tTfF+-.0123456789" then Success(String(w))
    else if w == "true" || w == "True" || w == "TRUE" then Success(Bool(true))
    else if w == "false" || w == "False" || w == "FALSE" then Success(Bool(false))
    else if w[0] in "tTfF" then Success(String(w))
    else NumberOf(w)
  }

  function NumberOf(w: string): (r: Result<Json, string>)
    requires w != ""
    ensures r.Success? ==> !r.value.Array? && !r.value.Object?
  {
    var isSigned := w[0] == '-' || w[0] == '+';
    var size := if isSigned then w[1..] else w;
    if size in [".inf", ".Inf", ".INF"] || w in [".nan", ".NaN", ".NAN"] then Failure(w + " is no exact number, and those are the only ones here")
    else
      var base := if isSigned || |w| < 3 || w[0] != '0' then 10 else if w[1] == 'x' then 16 else if w[1] == 'o' then 8 else 10;
      if base != 10 then
        if |w| > MaxDigits || !forall c <- w[2..] :: Parse_.IsDigitIn(c, base) then Success(String(w)) else (match Parse_.NatIn(w[2..], base) case Success(n) => Success(Number(n, 0)) case Failure(_) => Success(String(w)))
      else
        var whole := Digits(size, 0);
        var fraction := if whole < |size| && size[whole] == '.' then Digits(size, whole + 1) else whole;
        var places := if fraction > whole then fraction - whole - 1 else 0;
        if whole + places == 0 then Success(String(w))
        else
          var power := if fraction == |size| then Some(0) else if size[fraction] == 'e' || size[fraction] == 'E' then PowerOf(size[fraction + 1..]) else None;
          if power.None? then Success(String(w))
          else if |w| > MaxDigits then Failure("a number has more than 1000 digits")
          else
            match Parse_.Nat(size[..whole] + (if places > 0 then size[whole + 1..fraction] else ""))
            case Success(n) => Success(Number(if w[0] == '-' then -(n as int) else n, power.value - places))
            case Failure(_) => Success(String(w))
  }

  function Digits(w: string, i: nat): (end: nat)
    requires i <= |w|
    ensures i <= end <= |w|
    decreases |w| - i
  { if i < |w| && '0' <= w[i] <= '9' then Digits(w, i + 1) else i }

  function PowerOf(w: string): Option<int> {
    var digits := if w != "" && (w[0] == '-' || w[0] == '+') then w[1..] else w;
    if |digits| > MaxDigits then None else match Parse_.Nat(digits) case Success(n) => Some(if w[0] == '-' then -(n as int) else n) case Failure(_) => None
  }

  // ---------------------------------------------------------------- tags and names

  // LooseTag: a single !, which makes a text of a word, and leaves lists and tables as they are.
  datatype Tag = NoTag | TextTag | LooseTag | KindTag(name: string) {
    predicate IsText() { TextTag? || LooseTag? }
  }

  datatype Props = Props(anchor: string, tag: Tag)

  function NameEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if IsSpaceAt(s, i) || IsFlow(s[i]) then i else NameEnd(s, i + 1) }

  // !<...>
  function TagEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if IsSpaceAt(s, i) then i else if s[i] == '>' then i + 1 else TagEnd(s, i + 1) }

  // !<tag:yaml.org,2002:str> is !!str.
  function ShortTag(tag: string): string {
    var long := "!<tag:yaml.org,2002:";
    if long < tag && tag[|tag| - 1] == '>' then "!!" + tag[|long|..|tag| - 1] else tag
  }

  // &name and !!tag, in one line; at least one of them.
  function PropsAt(s: Source, i: uint32, props: Props): (r: Result<(Props, uint32), Problem>)
    requires i as int < |s| && (s[i] == '&' || s[i] == '!')
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
    decreases |s| - i as int
  {
    var end := if Is(s, i + 1, '<') then TagEnd(s, i + 1) else NameEnd(s, i + 1);
    var next := Blanks(s, end);
    var more :-
      if s[i] == '&' then
        if end == i + 1 then Wrong("a & needs a name", i) else if props.anchor != "" then Wrong("a value has two names", i) else Success(props.(anchor := s[i + 1..end]))
      else if !props.tag.NoTag? then Wrong("a value has two tags", i)
      else if end < |s| as uint32 && IsFlow(s[end]) && !IsFlowEnd(s[end]) then Wrong("this tag is not known", i)
      else
        match ShortTag(s[i..end])
        case "!!str" => Success(props.(tag := TextTag))
        case "!" => Success(props.(tag := LooseTag))
        case name =>
          if name in ["!!int", "!!float", "!!bool", "!!null", "!!map", "!!seq"] then Success(props.(tag := KindTag(name[2..])))
          else Wrong("the tag " + Text.Printable(name) + " is not known", i);
    if next < |s| as uint32 && next > end && (s[next] == '&' || s[next] == '!') then PropsAt(s, next, more) else Success((more, next))
  }

  // What reads the values in a list or a table: a place, whether it is a text, and what is known. Lists and tables get it as a function, so they are read by a loop,
  // and only what is in each other needs the stack.
  type FlowReader = (Place, bool, Env) --> Read

  ghost predicate ReadsFlow(s: Source, read: FlowReader) {
    forall p: Place, isText: bool, env: Env | IsPlace(s, p) && p.at as int < |s| && IsRight(env) ::
      read.requires(p, isText, env) && Fine(s, p.at, read(p, isText, env)) && (read(p, isText, env).Success? ==> p.at < read(p, isText, env).value.end.at)
  }

  // The same for lines: a place, where the blanks before it begin, whether it is behind its key, whether it belongs to a key.
  type NodeReader = (Place, uint32, bool, bool, Env) --> Read

  ghost predicate ReadsNode(s: Source, read: NodeReader) {
    forall p: Place, from: uint32, isInline: bool, isValue: bool, env: Env | IsPlace(s, p) && p.at as int < |s| && from <= p.at && IsRight(env) ::
      read.requires(p, from, isInline, isValue, env) && Fine(s, p.at, read(p, from, isInline, isValue, env))
  }

  ghost predicate AreNames(names: set<string>, fields: seq<(string, Json)>) { forall name :: name in names <==> exists k | 0 <= k < |fields| :: fields[k].0 == name }

  lemma OneMore(names: set<string>, fields: seq<(string, Json)>, name: string, value: Json)
    requires AreNames(names, fields)
    ensures AreNames(names + {name}, fields + [(name, value)])
  {
    var more := fields + [(name, value)];
    forall each ensures each in names + {name} <==> exists k | 0 <= k < |more| :: more[k].0 == each {
      if each == name { assert more[|fields|].0 == each; }
      else if each in names { var k :| 0 <= k < |fields| && fields[k].0 == each; assert more[k].0 == each; }
      else if k :| 0 <= k < |more| && more[k].0 == each { assert fields[k].0 == each; }
    }
  }

  predicate IsFlowEnd(c: char) { c == ',' || c == ']' || c == '}' }

  // `before`: what was copied when the value began, at i.
  function Tagged(props: Props, i: uint32, before: nat, read: Got): (r: Read)
    requires Toml.HasDistinctNames(read.value) && IsRight(read.env)
    ensures r.Success? ==> Toml.HasDistinctNames(r.value.value) && r.value.end == read.end && IsRight(r.value.env)
  {
    // !!int "12" is a number.
    var got := if props.tag.KindTag? && read.value.String? then (match Meaning(read.value.text) case Success(value) => read.(value := value) case Failure(_) => read) else read;
    if props.tag.KindTag? && !IsKind(props.tag.name, got.value) then Wrong("this is not what its tag says, !!" + props.tag.name, i)
    else if props.tag.TextTag? && !got.value.String? then Wrong("this is not a text, as its tag says", i)
    else if props.anchor == "" then Success(got)
    else Success(got.(env := got.env.(anchors := got.env.anchors[props.anchor := (got.value, (if got.end.at >= i then (got.end.at - i) as nat else 0) + if got.env.copied >= before then got.env.copied - before else 0)])))
  }

  predicate IsKind(name: string, json: Json) {
    match json
    case Null => name == "null"
    case Bool(_) => name == "bool"
    case Number(_, exponent) => name == "float" || (name == "int" && exponent >= 0)
    case String(_) => false
    case Array(_) => name == "seq"
    case Object(_) => name == "map"
  }

  // ---------------------------------------------------------------- [ ] and { }, and texts

  function Scalar(s: Source, i: uint32, text: string, end: Place, env: Env): (r: Read)
    requires IsPlace(s, end) && i <= end.at && IsRight(env)
    ensures Fine(s, i, r) && (r.Success? ==> r.value.end == end)
  { Success(Got(String(text), end, env)) }

  // A value that says by itself where it ends; the end is right behind it.
  function FlowAt(s: Source, p: Place, floor: uint32, inFlow: bool, isText: bool, env: Env, depth: nat): (r: Read)
    requires IsPlace(s, p) && p.at as int < |s| && IsRight(env)
    ensures Fine(s, p.at, r) && (r.Success? && inFlow ==> p.at < r.value.end.at)
    decreases depth, |s| - p.at as int, 3
  {
    var i := p.at;
    if depth == 0 then Wrong("lists and tables are in each other too often", i)
    else
      var read := (q: Place, isText: bool, env: Env) requires IsPlace(s, q) && q.at as int < |s| && IsRight(env) => FlowAt(s, q, floor, true, isText, env, depth - 1);
      match s[i]
      case '"' => var (text, end) :- DoubleAt(s, i + 1, p.line, floor, i + 1, ""); Scalar(s, i, text, end, env)
      case '\'' => var (text, end) :- SingleAt(s, i + 1, p.line, floor, i + 1, ""); Scalar(s, i, text, end, env)
      case '[' => ItemsAt(s, i + 1, p.line, floor, read, env, [])
      case '{' => FieldsAt(s, i + 1, p.line, floor, read, env, [], {}, [])
      case '*' => AliasAt(s, p, env)
      case _ =>
        if inFlow && (s[i] == '&' || s[i] == '!') then
          var (props, end) :- PropsAt(s, i, Props("", NoTag));
          var next := Next(s, end, p.line);
          var got :-
            if IsEnd(s, next) || IsFlowEnd(s[next.at]) || (s[next.at] == ':' && !CanBegin(s, next.at, true)) then Success(Got(if props.tag.IsText() then String("") else Null, Place(end, p.line), env))
            else FlowAt(s, next, floor, true, props.tag.IsText(), env, depth);
          Tagged(props, i, env.copied, got)
        else if !CanBegin(s, i, inFlow) then Wrong(if s[i] == '%' || s[i] == '@' || s[i] == '`' then "a text that begins with " + [s[i]] + " needs quotes" else "expected a value", i)
        else
          var (text, end) :- PlainAt(s, i, p.line, floor, inFlow, "");
          if end.at == i then Wrong("expected a value", i)
          else if isText then Scalar(s, i, text, end, env)
          else
            match Meaning(text)
            case Success(json) => Success(Got(json, end, env))
            case Failure(message) => Wrong(message, i)
  }

  function AliasAt(s: Source, p: Place, env: Env): (r: Read)
    requires IsPlace(s, p) && Is(s, p.at, '*') && IsRight(env)
    ensures Fine(s, p.at, r) && (r.Success? ==> p.at < r.value.end.at && r.value.end.line == p.line)
  {
    var end := NameEnd(s, p.at + 1);
    var name := s[p.at + 1..end];
    if name !in env.anchors then Wrong("there is no &" + Text.Printable(name) + " before this", p.at)
    else
      var (json, size) := env.anchors[name];
      if env.copied + size > MostCopied + 10 * |s| then Wrong("the names with * stand for too much", p.at)
      else Success(Got(json, Place(end, p.line), env.(copied := env.copied + size)))
  }

  // The value after a ":" in [ ] or { }, which may be missing.
  function FlowValue(s: Source, i: uint32, line: uint32, read: FlowReader, env: Env): (r: Read)
    requires line <= i && i as int <= |s| && IsRight(env) && ReadsFlow(s, read)
    ensures Fine(s, i, r)
  {
    var p := Next(s, i, line);
    if IsEnd(s, p) || IsFlowEnd(s[p.at]) then Success(Got(Null, p, env))
    else read(p, false, env)
  }

  // Whether the ":" here ends a key: after "a" it may stand right before the value.
  predicate IsColon(s: Source, q: Place, isQuoted: bool) { Is(s, q.at, ':') && (isQuoted || IsSpaceAt(s, q.at + 1) || IsFlow(s[q.at + 1])) }

  // After "[" or a comma.
  function ItemsAt(s: Source, i: uint32, line: uint32, floor: uint32, read: FlowReader, env: Env, items: seq<Json>): (r: Read)
    requires line <= i && i as int <= |s| && IsRight(env) && ReadsFlow(s, read) && forall k | 0 <= k < |items| :: Toml.HasDistinctNames(items[k])
    ensures Fine(s, i, r) && (r.Success? ==> i < r.value.end.at)
    decreases |s| - i as int
  {
    var p := Next(s, i, line);
    if IsEnd(s, p) then Wrong("a [ has no ]", i)
    else if p.line != line && Spaces(s, p) < floor && s[p.at] != ']' then Wrong("what is in [ ] is indented like the rest", p.at)
    else if s[p.at] == ']' then Success(Got(Array(items), Place(p.at + 1, p.line), env))
    else
      var isKey := IsMark(s, p.at, '?');
      var start := if isKey then Next(s, p.at + 1, p.line) else p;
      if IsEnd(s, start) then Wrong("a [ has no ]", i)
      else
        var first :- if IsColon(s, start, false) || (isKey && IsFlowEnd(s[start.at])) then Success(Got(Null, start, env)) else read(start, false, env);
        var q := Next(s, first.end.at, first.end.line);
        var item :-
          if IsColon(s, q, s[start.at] in "\"'[{") && (isKey || q.line == p.line) then
            var name :- NameAt(s, start.at, first.end.at, first.value, true);
            var value :- FlowValue(s, q.at + 1, q.line, read, first.env);
            Success(value.(value := Object([(name, value.value)])))
          else if isKey then var name :- NameAt(s, start.at, first.end.at, first.value, true); Success(first.(value := Object([(name, Null)])))
          else Success(first);
        var next := Next(s, item.end.at, item.end.line);
        if IsEnd(s, next) || (s[next.at] != ',' && s[next.at] != ']') then Wrong("expected , or ]", next.at)
        else if s[next.at] == ',' then ItemsAt(s, next.at + 1, next.line, floor, read, item.env, items + [item.value])
        else Success(Got(Array(items + [item.value]), Place(next.at + 1, next.line), item.env))
  }

  // After "{" or a comma. `merged`: what << brings, as in TableAt.
  function FieldsAt(s: Source, i: uint32, line: uint32, floor: uint32, read: FlowReader, env: Env, fields: seq<(string, Json)>, names: set<string>, merged: seq<(string, Json)>): (r: Read)
    requires line <= i && i as int <= |s| && IsRight(env) && ReadsFlow(s, read) && Toml.HasDistinctNames(Object(fields)) && AreNames(names, fields) && forall k | 0 <= k < |merged| :: Toml.HasDistinctNames(merged[k].1)
    ensures Fine(s, i, r) && (r.Success? ==> i < r.value.end.at)
    decreases |s| - i as int
  {
    var p := Next(s, i, line);
    if IsEnd(s, p) then Wrong("a { has no }", i)
    else if p.line != line && Spaces(s, p) < floor && s[p.at] != '}' then Wrong("what is in { } is indented like the rest", p.at)
    else if s[p.at] == '}' then Success(Got(Object(WithMissing(fields, names, merged)), Place(p.at + 1, p.line), env))
    else
      var start := if IsMark(s, p.at, '?') then Next(s, p.at + 1, p.line) else p;
      if IsEnd(s, start) then Wrong("a { has no }", i)
      else
        var first :- if IsColon(s, start, false) || (start.at > p.at && IsFlowEnd(s[start.at])) then Success(Got(Null, start, env)) else read(start, true, env);
        var name :- NameOf(first.value, start.at);
        var q := Next(s, first.end.at, first.end.line);
        var value :- if IsColon(s, q, s[start.at] in "\"'[{") then FlowValue(s, q.at + 1, q.line, read, first.env) else Success(first.(value := Null));
        var next := Next(s, value.end.at, value.end.line);
        if IsEnd(s, next) || (s[next.at] != ',' && s[next.at] != '}') then Wrong("expected , or }", next.at)
        else
          var isMerge := s[start.at] == '<' && name == "<<";
          OneMore(names, fields, name, value.value);
          var (more, all, others) :-
            if isMerge then (match MergedFrom(value.value) case Some(others) => Success((fields, names, merged + others)) case None => Wrong("<< needs a table, or a list of them", start.at))
            else if name in names then Wrong(Toml.WriteKey(name) + " is there twice", start.at)
            else Success((fields + [(name, value.value)], names + {name}, merged));
          if s[next.at] == ',' then FieldsAt(s, next.at + 1, next.line, floor, read, value.env, more, all, others)
          else Success(Got(Object(WithMissing(more, all, others)), Place(next.at + 1, next.line), value.env))
  }

  // The name of a key that begins at i, which Json needs as a text: 0x10 and 1.0 are names as they are written.
  function NameAt(s: Source, i: uint32, end: uint32, json: Json, inFlow: bool): Result<string, Problem>
    requires i as int <= |s|
  { if (json.Null? || json.Bool? || json.Number?) && i < end && i as int < |s| && CanBegin(s, i, inFlow) then Success(s[i..PlainEnd(s, i, i, inFlow)]) else NameOf(json, i) }

  function NameOf(json: Json, i: uint32): Result<string, Problem> {
    match json
    case Null => Success("")
    case Bool(value) => Success(if value then "true" else "false")
    case Number(m, e) => Success(WriteNumber(m, e))
    case String(text) => Success(text)
    case _ => Wrong(ListAsKey, i)
  }

  const ListAsKey := "a key is a list or a table, and here it has to be a text"

  predicate IsScalar(json: Json) { !json.Array? && !json.Object? }

  // ---------------------------------------------------------------- lists and tables by indentation

  datatype TableKey = TableKey(name: string, isMerge: bool, end: uint32, env: Env)

  // key: in one line, with the place after the colon. None: there is no key here.
  function KeyAt(s: Source, p: Place, env: Env): (r: Option<TableKey>)
    requires IsPlace(s, p) && p.at as int < |s| && IsRight(env)
    ensures r.Some? ==> p.at < r.value.end && r.value.end as int <= |s| && IsRight(r.value.env)
  {
    var i := p.at;
    if IsMark(s, i, ':') then Some(TableKey("", false, i + 1, env))
    else if s[i] == '&' || s[i] == '!' then
      match PropsAt(s, i, Props("", NoTag))
      case Failure(_) => None
      case Success((props, start)) =>
        if start == |s| as uint32 || s[start] == '&' || s[start] == '!' || s[start] == '*' || IsBreak(s[start]) || start == i then None
        else
          match PlainKeyAt(s, Place(start, p.line), env)
          case None => None
          case Some(key) => Some(if props.anchor == "" then key else key.(env := key.env.(anchors := key.env.anchors[props.anchor := (KeyValue(key.name, s[start] == '"' || s[start] == '\'' || props.tag.IsText()), |key.name|)])))
    else PlainKeyAt(s, p, env)
  }

  // What a name for a key stands for: with 8080 as the key a number.
  function KeyValue(name: string, isText: bool): (r: Json)
    ensures Toml.HasDistinctNames(r)
  { if isText then String(name) else match Meaning(name) case Success(value) => value case Failure(_) => String(name) }

  function PlainKeyAt(s: Source, p: Place, env: Env): (r: Option<TableKey>)
    requires IsPlace(s, p) && p.at as int < |s| && IsRight(env)
    ensures r.Some? ==> p.at < r.value.end && r.value.end as int <= |s| && IsRight(r.value.env)
  {
    var i := p.at;
    var found: Option<(string, uint32, Env)> :=
      if IsMark(s, i, ':') then Some(("", i, env))
      else if s[i] == '"' then InLine(p, DoubleAt(s, i + 1, p.line, 0, i + 1, ""), env)
      else if s[i] == '\'' then InLine(p, SingleAt(s, i + 1, p.line, 0, i + 1, ""), env)
      else if s[i] == '*' then (match AliasAt(s, p, env) case Success(got) => (match NameOf(got.value, i) case Success(name) => Some((name, got.end.at, got.env)) case Failure(_) => None) case Failure(_) => None)
      else if !CanBegin(s, i, false) then None
      else var end := PlainEnd(s, i, i, false); Some((s[i..end], end, env));
    match found
    case None => None
    case Some((name, end, after)) =>
      if i <= end && end as int <= |s| then
        var colon := Blanks(s, end);
        if IsMark(s, colon, ':') then Some(TableKey(name, name == "<<" && s[i] == '<', colon + 1, after)) else None
      else None
  }

  function InLine(p: Place, r: Result<(string, Place), Problem>, env: Env): Option<(string, uint32, Env)> {
    match r case Success((text, end)) => if end.line == p.line then Some((text, end.at, env)) else None case Failure(_) => None
  }

  // Whether a second & or ! follows in the next line, and not before a key.
  predicate HasSame(s: Source, q: Place, props: Props, env: Env)
    requires IsPlace(s, q) && q.at as int < |s| && IsRight(env)
  {
    (s[q.at] == '&' || s[q.at] == '!') && KeyAt(s, q, env).None?
    && match PropsAt(s, q.at, Props("", NoTag)) case Success((more, _)) => (props.anchor != "" && more.anchor != "") || (!props.tag.NoTag? && !more.tag.NoTag?) case Failure(_) => false
  }

  // A value that begins here, with the next thing after it as its end. `isInline`: it is behind its key, so no list or table begins in this line.
  // `isValue`: of a key, and then "- " may stand right below that.
  // `from`: where the blanks before it begin. Tabs in them say nothing about a column, so no list or table can follow them.
  function NodeAt(s: Source, p: Place, from: uint32, floor: uint32, isInline: bool, isValue: bool, isText: bool, env: Env, depth: nat): (r: Read)
    requires IsPlace(s, p) && p.at as int < |s| && IsRight(env) && from <= p.at
    ensures Fine(s, p.at, r)
    decreases depth, |s| - p.at as int, 6
  {
    var isTogether := !isInline && (IsMark(s, p.at, '-') || IsMark(s, p.at, '?') || KeyAt(s, p, env).Some?);
    if depth == 0 then Wrong("lists and tables are in each other too often", p.at)
    else if (isTogether && !OnlySpaces(s, from, p.at)) || (from == p.line && Spaces(s, p) < floor && !isTogether) then Wrong("a line is indented with spaces, not with tabs", p.at)
    else if isTogether then
      var read := (q: Place, from: uint32, isInline: bool, isValue: bool, env: Env) requires IsPlace(s, q) && q.at as int < |s| && from <= q.at && IsRight(env) => NodeAt(s, q, from, p.Column() + 1, isInline, isValue, false, env, depth - 1);
      if IsMark(s, p.at, '-') then ListAt(s, p, p.Column(), read, env, []) else TableAt(s, p, p.Column(), read, env, [], {}, [])
    else if s[p.at] == '&' || s[p.at] == '!' then
      var (props, end) :- PropsAt(s, p.at, Props("", NoTag));
      var q := Next(s, end, p.line);
      var got :-
        if IsEnd(s, q) || (q.line != p.line && q.Column() < floor && !(isValue && IsMark(s, q.at, '-') && q.Column() as int + 1 == floor as int)) then
          Success(Got(if props.tag.IsText() then String("") else Null, q, env))
        else if q.line == p.line && IsMark(s, q.at, '-') then Wrong("a list begins in a line of its own", q.at)
        else if ((s[q.at] == '*' && KeyAt(s, q, env).None?) || HasSame(s, q, props, env)) then Wrong("a value has two names or tags", q.at)
        else NodeAt(s, q, if q.line == p.line then end else q.line, floor, q.line == p.line, isValue, isText || props.tag.IsText(), env, depth);
      Tagged(props, p.at, env.copied, got)
    else if s[p.at] == '|' || s[p.at] == '>' then
      var (text, end) :- BlockTextAt(s, p.at, floor);
      var q :- NextBlock(s, end, end);
      Scalar(s, p.at, text, q, env)
    else
      var got :- FlowAt(s, p, floor, false, isText, env, depth);
      var q :- NextBlock(s, got.end.at, got.end.line);
      if q.line == got.end.line && q.at < |s| as uint32 then Wrong(if s[q.at] == ':' && !IsScalar(got.value) then ListAsKey else if s[q.at] == ':' then "a table begins in a line of its own; a text with a : needs quotes" else "expected the end of the line", q.at)
      else Success(got.(end := q))
  }

  // What is behind "key:" or below it.
  function ValueAt(s: Source, i: uint32, line: uint32, column: uint32, read: NodeReader, env: Env): (r: Read)
    requires line <= i && i as int <= |s| && IsRight(env) && ReadsNode(s, read)
    ensures Fine(s, i, r)
  {
    var p := Next(s, i, line);
    if IsEnd(s, p) then Success(Got(Null, p, env))
    else if p.line == line then (if IsMark(s, p.at, '-') then Wrong("a list begins in a line of its own", p.at) else read(p, i, true, true, env))
    else if p.Column() < column || (p.Column() == column && !IsMark(s, p.at, '-')) then Success(Got(Null, p, env))
    else read(p, p.line, false, true, env)
  }

  function ListAt(s: Source, p: Place, column: uint32, read: NodeReader, env: Env, items: seq<Json>): (r: Read)
    requires IsPlace(s, p) && IsRight(env) && ReadsNode(s, read) && forall k | 0 <= k < |items| :: Toml.HasDistinctNames(items[k])
    ensures Fine(s, p.at, r)
    decreases |s| - p.at as int
  {
    if !IsEnd(s, p) && p.Column() > column then Wrong("this line is indented too far", p.at)
    else if IsEnd(s, p) || p.Column() < column || !IsMark(s, p.at, '-') then Success(Got(Array(items), p, env))
    else
      var item :- ItemAt(s, p.at + 1, p.line, column, read, env);
      ListAt(s, item.end, column, read, item.env, items + [item.value])
  }

  // What is behind "- " or "? ", where a table or another list can begin in the same line.
  function ItemAt(s: Source, i: uint32, line: uint32, column: uint32, read: NodeReader, env: Env): (r: Read)
    requires line <= i && i as int <= |s| && IsRight(env) && ReadsNode(s, read)
    ensures Fine(s, i, r)
  {
    var q := Next(s, i, line);
    if IsEnd(s, q) || (q.line != line && q.Column() <= column) then Success(Got(Null, q, env))
    else read(q, if q.line == line then i else q.line, false, false, env)
  }

  // `merged`: the fields that << brings, for those that the table does not have itself.
  function TableAt(s: Source, p: Place, column: uint32, read: NodeReader, env: Env, fields: seq<(string, Json)>, names: set<string>, merged: seq<(string, Json)>): (r: Read)
    requires IsPlace(s, p) && IsRight(env) && ReadsNode(s, read) && Toml.HasDistinctNames(Object(fields)) && AreNames(names, fields) && forall k | 0 <= k < |merged| :: Toml.HasDistinctNames(merged[k].1)
    ensures Fine(s, p.at, r)
    decreases |s| - p.at as int
  {
    if IsEnd(s, p) || p.Column() < column then Success(Got(Object(WithMissing(fields, names, merged)), p, env))
    else if p.Column() > column then Wrong("this line is indented too far", p.at)
    else if IsMark(s, p.at, '?') then
      var key :- ItemAt(s, p.at + 1, p.line, column, read, env);
      var name :- NameAt(s, Next(s, p.at + 1, p.line).at, key.end.at, key.value, false);
      var value :- if !IsEnd(s, key.end) && key.end.Column() == column && IsMark(s, key.end.at, ':') then ItemAt(s, key.end.at + 1, key.end.line, column, read, key.env) else Success(key.(value := Null));
      if name in names then Wrong(Toml.WriteKey(name) + " is there twice", p.at)
      else OneMore(names, fields, name, value.value); TableAt(s, value.end, column, read, value.env, fields + [(name, value.value)], names + {name}, merged)
    else
      match KeyAt(s, p, env)
      case None => Wrong(if s[p.at] == '[' || s[p.at] == '{' then ListAsKey else "expected key: value", p.at)
      case Some(key) =>
        var value :- ValueAt(s, key.end, p.line, column, read, key.env);
        if key.isMerge then
          (match MergedFrom(value.value)
           case Some(more) => TableAt(s, value.end, column, read, value.env, fields, names, merged + more)
           case None => Wrong("<< needs a table, or a list of them", p.at))
        else if key.name in names then Wrong(Toml.WriteKey(key.name) + " is there twice", p.at)
        else OneMore(names, fields, key.name, value.value); TableAt(s, value.end, column, read, value.env, fields + [(key.name, value.value)], names + {key.name}, merged)
  }

  function MergedFrom(json: Json): (r: Option<seq<(string, Json)>>)
    ensures r.Some? && Toml.HasDistinctNames(json) ==> forall k | 0 <= k < |r.value| :: Toml.HasDistinctNames(r.value[k].1)
  { match json case Object(fields) => Some(fields) case Array(items) => MergedItems(items, []) case _ => None }

  function MergedItems(items: seq<Json>, done: seq<(string, Json)>, i: nat := 0): (r: Option<seq<(string, Json)>>)
    requires i <= |items|
    ensures r.Some? && (forall k | 0 <= k < |items| :: Toml.HasDistinctNames(items[k])) && (forall k | 0 <= k < |done| :: Toml.HasDistinctNames(done[k].1)) ==> forall k | 0 <= k < |r.value| :: Toml.HasDistinctNames(r.value[k].1)
    decreases |items| - i
  {
    if i == |items| then Some(done)
    else if !items[i].Object? then None
    else
      assert Toml.HasDistinctNames(items[i]) ==> forall k | 0 <= k < |items[i].fields| :: Toml.HasDistinctNames(items[i].fields[k].1);
      MergedItems(items, done + items[i].fields, i + 1)
  }

  function WithMissing(fields: seq<(string, Json)>, names: set<string>, more: seq<(string, Json)>, i: nat := 0): (r: seq<(string, Json)>)
    requires i <= |more| && Toml.HasDistinctNames(Object(fields)) && AreNames(names, fields) && forall k | 0 <= k < |more| :: Toml.HasDistinctNames(more[k].1)
    ensures Toml.HasDistinctNames(Object(r))
    decreases |more| - i
  {
    if i == |more| then fields
    else if more[i].0 in names then WithMissing(fields, names, more, i + 1)
    else OneMore(names, fields, more[i].0, more[i].1); WithMissing(fields + [more[i]], names + {more[i].0}, more, i + 1)
  }

  // ---------------------------------------------------------------- documents

  // Up to the next document: lines with %, and ---. The place behind that, and whether it was there.
  function StartOf(s: Source, p: Place, hasDirective: bool, hasVersion: bool): (r: Result<(Place, bool), Problem>)
    requires IsPlace(s, p)
    ensures r.Success? ==> IsPlace(s, r.value.0) && p.at <= r.value.0.at
    decreases |s| - p.at as int
  {
    if p.at == |s| as uint32 then (if hasDirective then Wrong("expected --- after a line with %", p.at) else Success((p, false)))
    else if p.at == p.line && s[p.at] == '%' then
      var end := BreakFrom(s, p.at);
      var words := Text.Words(Trimmed(s, p.at, CommentStart(s, p.at, end)));
      var isVersion := words != [] && words[0] == "%YAML";
      if end == |s| as uint32 then Wrong("expected --- after a line with %", p.at)
      else if isVersion && (hasVersion || |words| != 2 || |words[1]| != 3 || words[1][..2] != "1." || words[1][2] !in "0123456789") then Wrong("expected %YAML 1.2, once", p.at)
      else var next := AfterBreak(s, end); StartOf(s, Next(s, next, next), true, hasVersion || isVersion)
    else if p.at == p.line && IsMarker(s, p.at) && s[p.at] == '-' then Success((Place(p.at + 3, p.line), true))
    else if hasDirective then Wrong("expected --- after a line with %", p.at)
    else Success((p, false))
  }

  function CommentStart(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
    decreases end - i
  { if i == end || (s[i] == '#' && i > 0 && IsBlank(s[i - 1])) then i else CommentStart(s, i + 1, end) }

  function Documents(s: Source, p: Place, done: seq<Json>): (r: Result<seq<Json>, Problem>)
    requires IsPlace(s, p) && forall k | 0 <= k < |done| :: Toml.HasDistinctNames(done[k])
    ensures r.Success? ==> forall k | 0 <= k < |r.value| :: Toml.HasDistinctNames(r.value[k])
    decreases |s| - p.at as int
  {
    var (start, isMarked) :- StartOf(s, p, false, false);
    if start.at == |s| as uint32 && !isMarked then Success(done)
    else
      var q := if isMarked then Next(s, start.at, start.line) else start;
      var env := Env(map[], 0);
      var got :- if IsEnd(s, q) then Success(Got(Null, q, env)) else NodeAt(s, q, if isMarked && q.line == start.line then start.at else q.line, 0, isMarked && q.line == start.line, false, false, env, MaxDepth);
      if !IsEnd(s, got.end) then Wrong("expected the end, or a line that is indented like the first one", got.end.at)
      else if got.end.at == |s| as uint32 then Success(done + [got.value])
      else if s[got.end.at] == '.' then
        var next := Next(s, got.end.at + 3, got.end.line);
        if next.line == got.end.line && next.at < |s| as uint32 then Wrong("expected the end of the line", next.at)
        else if got.value.Null? && !isMarked then Documents(s, SkipEnds(s, next), done) else Documents(s, SkipEnds(s, next), done + [got.value])
      else if got.end.at == p.at then Wrong("expected a value", p.at)
      else Documents(s, got.end, done + [got.value])
  }

  function SkipEnds(s: Source, p: Place): (r: Place)
    requires IsPlace(s, p)
    ensures IsPlace(s, r) && p.at <= r.at
    decreases |s| - p.at as int
  { if p.at == p.line && IsMarker(s, p.at) && s[p.at] == '.' then SkipEnds(s, Next(s, p.at + 3, p.line)) else p }

  // All documents of the text, which --- divides.
  function ParseAll(s: string): (r: Result<seq<Json>, string>)
    ensures r.Success? ==> forall k | 0 <= k < |r.value| :: Toml.HasDistinctNames(r.value[k])
  {
    if |s| >= 0x7FFF_FFF0 then Failure("the text is too long")
    else
      var start := if s != "" && s[0] == '\U{FEFF}' then 1 else 0;
      match Documents(s, Next(s, start, start), [])
      case Success(all) => Success(all)
      case Failure(problem) => Failure(Toml.LineAt(s, problem.at as nat) + problem.message)
  }

  // The one document of the text; an empty text is Null. Failure("line 3: expected key: value").
  function Parse(s: string): (r: Result<Json, string>)
    ensures r.Success? ==> Toml.HasDistinctNames(r.value)
  {
    var all :- ParseAll(s);
    if all == [] then Success(Null) else if |all| == 1 then Success(all[0]) else Failure("there are " + Format.Nat(|all|) + " documents, and only one was expected")
  }

  // ---------------------------------------------------------------- writing

  // Words that are something else than a text to a reader of YAML 1.1, as many still are.
  predicate IsOldWord(w: string) { Text.ToLowerAscii(w) in ["yes", "no", "on", "off", "y", "n"] }

  predicate IsUsual(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in " _-./@+()" || '\U{A1}' <= c <= '\U{1FFF}' }

  predicate IsPlainText(w: string) {
    w != "" && ('a' <= w[0] <= 'z' || 'A' <= w[0] <= 'Z' || w[0] == '_' || w[0] == '/') && w[|w| - 1] != ' ' && (forall k | 0 <= k < |w| :: IsUsual(w[k])) && !IsOldWord(w) && Meaning(w) == Success(String(w))
  }

  // Characters that a reader has to take: the others are written as \u....
  predicate IsShown(c: char) { ' ' <= c < '\U{7F}' || '\U{A0}' <= c < '\U{2028}' || ('\U{2029}' < c < '\U{FEFF}') || '\U{FEFF}' < c < '\U{FFFE}' || '\U{FFFF}' < c }

  function Quoted(text: string, i: nat, start: nat, done: seq<string>): seq<string>
    requires start <= i <= |text|
    decreases |text| - i
  {
    if i == |text| then done + [text[start..], "\""]
    else if IsShown(text[i]) && text[i] != '"' && text[i] != '\\' then Quoted(text, i + 1, start, done)
    else Quoted(text, i + 1, i + 1, done + [text[start..i], if IsPlain(text[i]) then "\\u" + Format.FixedIn(text[i] as nat % 0x10000, 4, 16) else EscapeChar(text[i])])
  }

  function WriteText(text: string): string { if IsPlainText(text) then text else Text.Join(Quoted(text, 0, 0, ["\""]), "") }

  // Whether | can show it: lines without a control character, of which the first one says how far the text is indented.
  predicate HasLines(text: string) {
    |text| > 1 && (exists k | 0 <= k < |text| - 1 :: text[k] == '\n') && text[0] != ' ' && text[0] != '\n' && text[0] != '\t' && forall k | 0 <= k < |text| :: IsShown(text[k]) || text[k] == '\n' || text[k] == '\t'
  }

  function LineEnds(text: string, end: nat): (n: nat)
    requires end <= |text|
    ensures n <= end
  { if end > 0 && text[end - 1] == '\n' then 1 + LineEnds(text, end - 1) else 0 }

  // |- and the lines, with a line end before each and none at the end.
  function WriteLines(text: string, margin: string): string {
    var ends := LineEnds(text, |text|);
    var full := text[..|text| - ends];
    "|" + (if ends == 0 then "-" else if ends == 1 then "" else "+") + Text.Join(Each(Text.Split(full, '\n'), line => if line == "" then "\n" else "\n" + margin + line), "") + (if ends > 1 then Lines(ends - 1) else "")
  }

  // The text of a value. Fields and items stand in lines of their own.
  function Write(json: Json): string { var text := Written(json, "", false); (if text != "" && text[0] == '\n' then text[1..] else text) + "\n" }

  // What stands behind "key: ", or below it with a line end first. `margin`: that of the lines around it.
  function Written(json: Json, margin: string, isInside: bool): string
    decreases json, 1
  {
    match json
    case Null => "null"
    case Bool(value) => if value then "true" else "false"
    case Number(m, e) => WriteNumber(m, e)
    case String(text) => if HasLines(text) then WriteLines(text, margin + "  ") else WriteText(text)
    case Array(items) => if items == [] then "[]" else var inner := if isInside then margin + "  " else margin; Text.Join(Each(items, (item: Json) requires item in items => WriteItem(item, inner)), "")
    case Object(fields) => if fields == [] then "{}" else var inner := if isInside then margin + "  " else margin; Text.Join(Each(fields, (field: (string, Json)) requires field in fields => WriteField(field, inner)), "")
  }

  function Each<T>(items: seq<T>, write: T --> string, i: nat := 0, done: seq<string> := []): seq<string>
    requires i <= |items| && forall item | item in items :: write.requires(item)
    decreases |items| - i
  { if i == |items| then done else Each(items, write, i + 1, done + [write(items[i])]) }

  // An object in a list begins behind the "- ".
  function WriteItem(item: Json, margin: string): string
    decreases item, 2
  { var text := Written(item, margin, true); "\n" + margin + "-" + (if text != "" && text[0] == '\n' && |margin| + 3 <= |text| then " " + text[|margin| + 3..] else " " + text) }

  function WriteField(field: (string, Json), margin: string): string
    decreases field, 2
  { var text := Written(field.1, margin, true); "\n" + margin + WriteText(field.0) + (if text != "" && text[0] == '\n' then ":" else ": ") + text }

  // ---------------------------------------------------------------- your own datatypes

  // A value of your datatype, or what is wrong: "server.port must be at most 65535".
  function OfText<T>(schema: Schema.Schema<T>, text: string): Result<T, string> {
    var json :- Parse(text);
    schema.read(json).MapFailure(problems => Schema.DescribeReadError(Schema.Invalid(problems)))
  }

  function ToText<T>(schema: Schema.Schema<T>, x: T): string { Write(schema.write(x)) }
}
