// Which lines belong together: paragraphs, headings, lists, quotes, code and tables. The words in them are read afterwards.
module Plus.MarkdownBlocks {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Marks = MarkdownText
  import Plain = Text

  // Quotes and lists in each other. A deeper one is text.
  const MaxDepth: nat := 100

  // Cells that all tables get because their rows are too short.
  const MaxFilled: nat := 10_000

  datatype Kind = Root | InQuote | InList(mark: char, first: nat) | InItem(width: uint32)

  // Something that has blocks, and is still open. `items` are those of a list.
  datatype Frame = Frame(kind: Kind, blocks: seq<RawBlock> := [], items: seq<seq<RawBlock>> := [], isLoose: bool := false) {
    // Functions, as x.(blocks := ...) in a larger expression is several calls in C#.
    function With(block: RawBlock): Frame { Frame(kind, blocks + [block], items, isLoose) }
    function WithItem(item: seq<RawBlock>): Frame { Frame(kind, blocks, items + [item], isLoose) }
    function Loose(): Frame { Frame(kind, blocks, items, true) }
  }

  // The block that the last line belongs to, if the next one can go on with it.
  datatype Leaf =
    | Nothing
    | InParagraph(text: string)
    | InFence(mark: char, length: uint32, indent: uint32, language: string, code: string)
    | InIndented(code: string, blanks: string)
    | InTable(sides: seq<Side>, head: seq<string>, rows: seq<seq<string>>)

  // The line before was empty for the frames from `blankFrom` on. `filled`: cells that were not written, see MaxFilled.
  datatype State = State(frames: seq<Frame>, leaf: Leaf, references: References, blankFrom: nat, filled: nat) {
    function On(more: seq<Frame>, from: nat := blankFrom): State { State(more, leaf, references, from, filled) }
    function To(next: Leaf, from: nat := blankFrom): State { State(frames, next, references, from, filled) }
  }

  const NoBlank: nat := 1_000_000

  ghost predicate IsRight(st: State) { |st.frames| >= 1 }

  function Fitting(text: string): Source { if |text| < 0x7FFF_FFF0 then text else text[..0x7FFF_FFEF] }

  function Read(text: string): (seq<RawBlock>, References) {
    var st := CutTo(LinesFrom(Fitting(text), 0, State([Frame(Root)], Nothing, map[], NoBlank, 0)), 1);
    (st.frames[0].blocks, st.references)
  }

  function LineEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s| && (r as int < |s| ==> s[r] == '\n' || s[r] == '\r')
    decreases |s| - i as int
  { if i < |s| as uint32 && s[i] != '\n' && s[i] != '\r' then LineEnd(s, i + 1) else i }

  function LinesFrom(s: Source, i: uint32, st: State): (r: State)
    requires i as int <= |s| && IsRight(st)
    ensures IsRight(r)
    decreases |s| - i as int
  {
    if i == |s| as uint32 then st
    else
      var end := LineEnd(s, i);
      var next := Step(s, end, st, Cursor(i, 0, 0));
      if end == |s| as uint32 then next else LinesFrom(s, if s[end] == '\r' && Is(s, end + 1, '\n') then end + 2 else end + 1, next)
  }

  // ---------------------------------------------------------------- columns: a tab goes on to the next multiple of 4

  // The next character is at `at`, but `spaces` that are left of a tab come first. `column` is modulo 4.
  datatype Cursor = Cursor(at: uint32, column: uint32, spaces: uint32)

  // How many columns are empty, 1000 at most, and what comes behind them.
  datatype Gap = Gap(n: uint32, at: uint32, column: uint32)

  ghost predicate Fits(c: Cursor, end: uint32) { c.at <= end && c.column < 4 && c.spaces <= 4 }

  function GapAt(s: Source, end: uint32, c: Cursor): (r: Gap)
    requires end as int <= |s| && Fits(c, end)
    ensures c.at <= r.at <= end && r.column < 4 && r.n <= 1000 && (r.at < end ==> !IsBlank(s[r.at]))
  { GapFrom(s, c.at, end, (c.column + c.spaces) % 4, c.spaces) }

  function GapFrom(s: Source, i: uint32, end: uint32, column: uint32, n: uint32): (r: Gap)
    requires i <= end && end as int <= |s| && column < 4 && n <= 1000
    ensures i <= r.at <= end && r.column < 4 && n <= r.n <= 1000 && (r.at < end ==> !IsBlank(s[r.at]))
    decreases end - i
  {
    if i < end && s[i] == ' ' then GapFrom(s, i + 1, end, (column + 1) % 4, if n < 1000 then n + 1 else n)
    else if i < end && s[i] == '\t' then GapFrom(s, i + 1, end, 0, if n < 996 then n + (4 - column) else 1000)
    else Gap(n, i, column)
  }

  // n columns further, or as many as are empty.
  function Advance(s: Source, end: uint32, c: Cursor, n: uint32): (r: Cursor)
    requires end as int <= |s| && Fits(c, end)
    ensures Fits(r, end) && c.at <= r.at
    decreases n, 0
  {
    if n == 0 then c
    else if c.spaces > 0 then Advance(s, end, Cursor(c.at, (c.column + 1) % 4, c.spaces - 1), n - 1)
    else if c.at < end && s[c.at] == ' ' then Advance(s, end, Cursor(c.at + 1, (c.column + 1) % 4, 0), n - 1)
    else if c.at < end && s[c.at] == '\t' then Advance(s, end, Cursor(c.at + 1, (c.column + 1) % 4, 3 - c.column), n - 1)
    else c
  }

  function RestOf(s: Source, end: uint32, c: Cursor): string
    requires end as int <= |s| && Fits(c, end)
  { if c.spaces == 0 then s[c.at..end] else Plain.Repeat(' ', c.spaces as nat) + s[c.at..end] }

  // ---------------------------------------------------------------- opening and closing

  function Pop(st: State): (r: State)
    requires |st.frames| >= 2
    ensures |r.frames| == |st.frames| - 1 && r.leaf == st.leaf
  {
    var top := st.frames[|st.frames| - 1];
    var under := st.frames[|st.frames| - 2];
    var with := match top.kind
      case Root => under
      case InQuote => under.With(Quote(top.blocks))
      case InItem(_) => under.WithItem(top.blocks)
      case InList(mark, first) => under.With(if mark == '.' || mark == ')' then Numbered(first, top.items, !top.isLoose) else Bullets(top.items, !top.isLoose));
    st.On(st.frames[..|st.frames| - 2] + [with])
  }

  function PopTo(st: State, k: nat): (r: State)
    requires 1 <= k
    requires IsRight(st)
    ensures IsRight(r) && r.leaf == st.leaf && (k <= |st.frames| ==> |r.frames| == k)
    decreases |st.frames|
  { if |st.frames| <= k then st else PopTo(Pop(st), k) }

  // One more block in what is open.
  function Add(st: State, block: RawBlock): (r: State)
    requires IsRight(st)
    ensures |r.frames| == |st.frames| && r.leaf == st.leaf
  { var k := |st.frames| - 1; st.On(st.frames[..k] + [st.frames[k].With(block)]) }

  function CloseLeaf(st: State): (r: State)
    requires IsRight(st)
    ensures |r.frames| == |st.frames| && r.leaf == Nothing
  {
    match st.leaf
    case Nothing => st
    case InParagraph(text) =>
      var s := Fitting(text);
      var (references, i) := Definitions(s, 0, st.references);
      var end := TrimBack(s, i, |s| as uint32);
      var with := State(st.frames, Nothing, references, st.blankFrom, st.filled);
      if i == end then with else Add(with, Paragraph(s[i..end]))
    case InFence(_, _, _, language, code) => Add(st.To(Nothing), CodeBlock(language, code))
    case InIndented(code, _) => Add(st.To(Nothing), CodeBlock("", code))
    case InTable(sides, head, rows) => Add(st.To(Nothing), Table(sides, head, rows))
  }

  function CutTo(st: State, k: nat): (r: State)
    requires IsRight(st) && 1 <= k
    ensures IsRight(r) && r.leaf == Nothing && (k <= |st.frames| ==> |r.frames| == k)
  { PopTo(CloseLeaf(st), k) }

  // Ready for a new block: what the line does not belong to is closed, and so is a list if the block is not one of its items.
  // An empty line before it, in an item, gives the list its space.
  function Begin(st: State, matched: nat): (r: State)
    requires IsRight(st) && 1 <= matched <= |st.frames|
    ensures IsRight(r) && r.leaf == Nothing && |r.frames| <= matched
  {
    var cut := CutTo(st, matched);
    var here := if matched >= 2 && cut.frames[matched - 1].kind.InList? then Pop(cut) else cut;
    var k := |here.frames| - 1;
    if k >= 1 && here.frames[k].kind.InItem? && k >= here.blankFrom then
      here.On(here.frames[..k - 1] + [here.frames[k - 1].Loose(), here.frames[k]], NoBlank)
    else if here.blankFrom == NoBlank then here else here.On(here.frames, NoBlank)
  }

  function Push(st: State, frame: Frame): (r: State)
    ensures |r.frames| == |st.frames| + 1 && r.leaf == st.leaf
  { st.On(st.frames + [frame]) }

  // ---------------------------------------------------------------- one line

  // How many frames the line belongs to, and where its rest begins.
  function Match(s: Source, end: uint32, st: State, k: nat, c: Cursor): (r: (nat, Cursor))
    requires end as int <= |s| && Fits(c, end) && 1 <= k <= |st.frames|
    ensures k <= r.0 <= |st.frames| && Fits(r.1, end)
    decreases |st.frames| - k
  {
    if k == |st.frames| then (k, c)
    else
      match st.frames[k].kind
      case Root => Match(s, end, st, k + 1, c)
      case InList(_, _) => Match(s, end, st, k + 1, c)
      case InQuote =>
        var gap := GapAt(s, end, c);
        if gap.n <= 3 && gap.at < end && s[gap.at] == '>' then Match(s, end, st, k + 1, AfterQuote(s, end, gap)) else (k, c)
      case InItem(width) =>
        var gap := GapAt(s, end, c);
        if gap.at == end && st.frames[k].blocks == [] && k + 1 == |st.frames| && st.leaf.Nothing? then (k, c)
        else if gap.n >= width then Match(s, end, st, k + 1, Advance(s, end, c, width))
        else if gap.at == end then Match(s, end, st, k + 1, Cursor(end, gap.column, 0))
        else (k, c)
  }

  // One space behind the > belongs to it.
  function AfterQuote(s: Source, end: uint32, gap: Gap): (r: Cursor)
    requires end as int <= |s| && gap.at < end && gap.column < 4
    ensures Fits(r, end) && gap.at < r.at
  { Advance(s, end, Cursor(gap.at + 1, (gap.column + 1) % 4, 0), 1) }

  function Step(s: Source, end: uint32, st: State, start: Cursor): (r: State)
    requires end as int <= |s| && Fits(start, end) && IsRight(st)
    ensures IsRight(r)
  {
    var (matched, c) := Match(s, end, st, 1, start);
    var gap := GapAt(s, end, c);
    if matched < |st.frames| then Start(s, end, st, matched, c)
    else
      match st.leaf
      case InFence(mark, length, indent, language, code) =>
        if gap.n <= 3 && IsFenceEnd(s, gap.at, end, mark, length) then CloseLeaf(st)
        else st.To(InFence(mark, length, indent, language, code + RestOf(s, end, Advance(s, end, c, indent)) + "\n"))
      case InIndented(code, blanks) =>
        if gap.at == end then st.To(InIndented(code, blanks + RestOf(s, end, Advance(s, end, c, 4)) + "\n"), BlankFrom(st.frames, matched))
        else if gap.n >= 4 then st.To(InIndented(code + blanks + RestOf(s, end, Advance(s, end, c, 4)) + "\n", ""), NoBlank)
        else Start(s, end, st, matched, c)
      case _ => Start(s, end, st, matched, c)
  }

  predicate IsFenceEnd(s: Source, i: uint32, end: uint32, mark: char, length: uint32)
    requires i <= end && end as int <= |s|
  { var to := RunEnd(s, i, end, mark); to - i >= length && SkipBlanks(s, to, end) == end }

  // An empty line in a quote is not one of the list that the quote is in.
  function BlankFrom(frames: seq<Frame>, k: nat): nat
    requires k <= |frames|
  { if k == 0 then 0 else if frames[k - 1].kind.InQuote? then k else BlankFrom(frames, k - 1) }

  // The rest of a line, in what it belongs to: something begins here, or it goes on.
  function Start(s: Source, end: uint32, st: State, matched: nat, c: Cursor): (r: State)
    requires end as int <= |s| && Fits(c, end) && 1 <= matched <= |st.frames|
    ensures IsRight(r)
    decreases end - c.at
  {
    var gap := GapAt(s, end, c);
    var i := gap.at;
    // In a paragraph, also when the marks of its quote or its list are missing.
    var inParagraph := st.leaf.InParagraph?;
    var goesOn := inParagraph && matched == |st.frames|;
    if i == end then var cut := CutTo(st, matched); cut.On(cut.frames, BlankFrom(cut.frames, matched))
    else if gap.n >= 4 then
      if inParagraph then Words(s, i, end, st, matched) else Begin(st, matched).To(InIndented(RestOf(s, end, Advance(s, end, c, 4)) + "\n", ""))
    else
      var mark := s[i];
      if goesOn && (mark == '|' || mark == '-' || mark == ':') && TableHead(s, i, end, st.leaf.text).Some? then TableHead(s, i, end, st.leaf.text).value.Open(Begin(st.To(Nothing), matched))
      else if mark == '>' && matched < MaxDepth then
        var inQuote := Push(Begin(st, matched), Frame(InQuote));
        Start(s, end, inQuote, |inQuote.frames|, AfterQuote(s, end, gap))
      else if mark == '#' && HeadingLevel(s, i, end) > 0 then
        var level := HeadingLevel(s, i, end);
        var from := SkipBlanks(s, i + level, end);
        Add(Begin(st, matched), Heading(level as nat, s[from..HeadingEnd(s, from, end)]))
      else if (mark == '`' || mark == '~') && IsFence(s, i, end) then
        var to := RunEnd(s, i, end, mark);
        var from := SkipBlanks(s, to, end);
        var word := WordEnd(s, from, end);
        Begin(st, matched).To(InFence(mark, to - i, gap.n, FirstWord(Unescaped(s, from, word, from, "")), ""))
      else if goesOn && (mark == '=' || mark == '-') && SkipBlanks(s, RunEnd(s, i, end, mark), end) == end then
        var text := Fitting(st.leaf.text);
        var (references, from) := Definitions(text, 0, st.references);
        var to := TrimBack(text, from, |text| as uint32);
        var without := State(st.frames, Nothing, references, st.blankFrom, st.filled);
        if from == to then (if mark == '-' && IsRule(s, i, end, mark, 0) then Add(Begin(without, matched), Rule) else Words(s, i, end, without, matched)) else Add(without, Heading(if mark == '=' then 1 else 2, text[from..to]))
      else if (mark == '*' || mark == '-' || mark == '_') && IsRule(s, i, end, mark, 0) then Add(Begin(st, matched), Rule)
      else
        match (if matched < MaxDepth then ItemAt(s, end, gap, goesOn) else None)
        case Some(item) =>
          var cut := CutTo(st, matched);
          var top := cut.frames[matched - 1];
          var inList :=
            if top.kind.InList? && top.kind.mark == item.mark then
              if matched - 1 >= cut.blankFrom then cut.On(cut.frames[..matched - 1] + [top.Loose()], NoBlank) else cut.On(cut.frames, NoBlank)
            else Push(Begin(cut, matched), Frame(InList(item.mark, item.first)));
          var inItem := Push(inList, Frame(InItem(item.width)));
          if item.isEmpty then inItem else Start(s, end, inItem, |inItem.frames|, item.rest)
        case None => Words(s, i, end, st, matched)
  }

  // A line that is only words.
  function Words(s: Source, i: uint32, end: uint32, st: State, matched: nat): (r: State)
    requires i <= end && end as int <= |s| && 1 <= matched <= |st.frames|
    ensures IsRight(r)
  {
    match st.leaf
    case InParagraph(text) => st.To(InParagraph(text + "\n" + s[i..end]), NoBlank)
    case InTable(sides, head, rows) =>
      if matched == |st.frames| then
        var cells := Cells(s, i, end);
        if |cells| >= |head| then st.To(InTable(sides, head, rows + [cells[..|head|]]))
        else if st.filled < MaxFilled then State(st.frames, InTable(sides, head, rows + [cells + seq(|head| - |cells|, _ => "")]), st.references, st.blankFrom, st.filled + |head| - |cells|)
        else st.To(InTable(sides, head, rows + [cells]))
      else Begin(st, matched).To(InParagraph(s[i..end]))
    case _ => Begin(st, matched).To(InParagraph(s[i..end]))
  }

  // ---------------------------------------------------------------- what can begin

  // 0: no heading.
  function HeadingLevel(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures r <= 6 && r <= end - i
  { var to := RunEnd(s, i, end, '#'); if to - i <= 6 && (to == end || IsBlank(s[to])) then to - i else 0 }

  // Without the # at the end, when a space is before them.
  function HeadingEnd(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
  {
    var to := TrimBack(s, i, end);
    var before := RunStart(s, i, to, '#');
    if before == i then i else if before < to && IsBlank(s[before - 1]) then TrimBack(s, i, before) else to
  }

  function RunStart(s: Source, i: uint32, end: uint32, c: char): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
    decreases end
  { if i < end && s[end - 1] == c then RunStart(s, i, end - 1, c) else end }

  predicate IsFence(s: Source, i: uint32, end: uint32)
    requires i < end && end as int <= |s|
  { var to := RunEnd(s, i, end, s[i]); to - i >= 3 && (s[i] == '~' || !HasOne(s, to, end, '`')) }

  predicate HasOne(s: Source, i: uint32, end: uint32, c: char)
    requires i <= end && end as int <= |s|
    decreases end - i
  { if i == end then false else if s[i] == c then true else HasOne(s, i + 1, end, c) }

  function WordEnd(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
    decreases end - i
  { if i < end && !IsBlank(s[i]) then WordEnd(s, i + 1, end) else i }

  predicate IsRule(s: Source, i: uint32, end: uint32, mark: char, n: uint32)
    requires i <= end && end as int <= |s| && n <= 3
    decreases end - i
  { if i == end then n == 3 else if s[i] == mark then IsRule(s, i + 1, end, mark, if n < 3 then n + 1 else 3) else if IsBlank(s[i]) then IsRule(s, i + 1, end, mark, n) else false }

  // `width`: how far the next lines of the item are indented.
  datatype Item = Item(mark: char, first: nat, width: uint32, isEmpty: bool, rest: Cursor)

  function ItemAt(s: Source, end: uint32, gap: Gap, inParagraph: bool): (r: Option<Item>)
    requires end as int <= |s| && gap.at < end && gap.column < 4 && gap.n <= 3
    ensures r.Some? ==> Fits(r.value.rest, end) && gap.at < r.value.rest.at
  {
    var i := gap.at;
    var to := if s[i] == '-' || s[i] == '+' || s[i] == '*' then i else NumberEnd(s, i, end, i);
    if to == end || (to == i && IsDigit(s[i])) || (to > i && s[to] != '.' && s[to] != ')') || (to == i && s[i] != '-' && s[i] != '+' && s[i] != '*') then None
    else if to + 1 < end && !IsBlank(s[to + 1]) then None
    else
      var first := if to == i then 0 else NumberOf(s, i, to, 0);
      var size := to + 1 - i;
      var behind := Cursor(to + 1, (gap.column + size) % 4, 0);
      var space := GapAt(s, end, behind);
      if inParagraph && (space.at == end || (to > i && first != 1)) then None
      else if space.at == end then Some(Item(s[to], first, gap.n + size + 1, true, behind))
      else if space.n >= 5 then Some(Item(s[to], first, gap.n + size + 1, false, Advance(s, end, behind, 1)))
      else Some(Item(s[to], first, gap.n + size + space.n, false, Advance(s, end, behind, space.n)))
  }

  // Nine digits at most.
  function NumberEnd(s: Source, i: uint32, end: uint32, from: uint32): (r: uint32)
    requires from <= i <= end && end as int <= |s| && i - from <= 9
    ensures i <= r <= end && r - from <= 9
    decreases end - i
  { if i < end && i - from < 9 && IsDigit(s[i]) then NumberEnd(s, i + 1, end, from) else i }

  function NumberOf(s: Source, i: uint32, end: uint32, done: nat): nat
    requires i <= end && end as int <= |s|
    decreases end - i
  { if i == end then done else NumberOf(s, i + 1, end, done * 10 + (if IsDigit(s[i]) then s[i] as nat - '0' as nat else 0)) }

  // ---------------------------------------------------------------- [name]: url "title"

  // All of them at the beginning of a paragraph, and where it goes on. The first one with a name counts.
  function Definitions(s: Source, i: uint32, known: References): (r: (References, uint32))
    requires i as int <= |s|
    ensures i <= r.1 && r.1 as int <= |s|
    decreases |s| - i as int
  {
    if !Is(s, i, '[') then (known, i)
    else
      match DefinitionAt(s, i)
      case Some((name, url, title, next)) => Definitions(s, SkipSpaces(s, next, |s| as uint32), if name in known then known else known[name := (url, title)])
      case None => (known, i)
  }

  function DefinitionAt(s: Source, i: uint32): (r: Option<(string, string, string, uint32)>)
    requires Is(s, i, '[')
    ensures r.Some? ==> i < r.value.3 && r.value.3 as int <= |s|
  {
    var end := |s| as uint32;
    var close :- LabelEnd(s, i + 1, i + 1);
    if !Is(s, close + 1, ':') then None
    else
      var name := Label(s, i + 1, close);
      var from := SkipSpaces(s, close + 2, end);
      if name == "" || from == end then None
      else
        var (url, to) :- UrlAt(s, from);
        if to == from then None
        else
          var isAlone := EndsLine(s, to);
          var next := SkipSpaces(s, to, end);
          match (if next > to then TitleAt(s, next) else None)
          case Some((title, last)) => if EndsLine(s, last) then Some((name, url, title, last)) else if isAlone then Some((name, url, "", to)) else None
          case None => if isAlone then Some((name, url, "", to)) else None
  }

  predicate EndsLine(s: Source, i: uint32)
    requires i as int <= |s|
  { var to := SkipBlanks(s, i, |s| as uint32); to == |s| as uint32 || s[to] == '\n' }

  // ---------------------------------------------------------------- tables

  datatype Head = Head(before: string, sides: seq<Side>, cells: seq<string>) {
    function Open(st: State): (r: State)
      requires IsRight(st)
      ensures IsRight(r)
    { (if before == "" then st else Paragraph_(st, before)).To(InTable(sides, cells, [])) }
  }

  function Paragraph_(st: State, text: string): (r: State)
    requires IsRight(st)
    ensures IsRight(r)
  { CloseLeaf(st.To(InParagraph(text))) }

  // |---|:-:| under a line with as many cells: that line, the last of a paragraph, is the head of a table.
  function TableHead(s: Source, i: uint32, end: uint32, paragraph: string): Option<Head>
    requires i < end && end as int <= |s|
  {
    if (s[i] == '-' && (i + 1 == end || IsBlank(s[i + 1]))) || !IsRow(s, i, end) then None
    else
      var text := Fitting(paragraph);
      var from := LastLine(text, |text| as uint32);
      if !HasOne(text, from, |text| as uint32, '|') then None
      else
        var sides := Cells(s, i, end);
        var cells := Cells(text, from, |text| as uint32);
        if |sides| == 0 || |sides| != |cells| || !AreSides(sides) then None
        else Some(Head(if from == 0 then "" else text[..from - 1], Each(sides, SideOf), cells))
  }

  predicate IsRow(s: Source, i: uint32, end: uint32)
    requires i <= end && end as int <= |s|
    decreases end - i
  { if i == end then true else if s[i] == '|' || s[i] == '-' || s[i] == ':' || IsBlank(s[i]) then IsRow(s, i + 1, end) else false }

  function LastLine(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures r <= i
  { if i > 0 && s[i - 1] != '\n' then LastLine(s, i - 1) else i }

  // :--, --: or :-:
  predicate IsSide(cell: string) { |cell| > 0 && (cell[0] == '-' || |cell| > 1) && (cell[|cell| - 1] == '-' || |cell| > 1) && AreDashes(cell, 1) && (|cell| != 2 || cell != "::") }

  predicate AreDashes(cell: string, k: nat)
    decreases |cell| - k
  { if k + 1 >= |cell| then true else if cell[k] == '-' then AreDashes(cell, k + 1) else false }

  predicate AreSides(cells: seq<string>, k: nat := 0)
    decreases |cells| - k
  { if k >= |cells| then true else if IsSide(cells[k]) then AreSides(cells, k + 1) else false }

  function SideOf(cell: string): Side {
    var left := cell != "" && cell[0] == ':';
    var right := cell != "" && cell[|cell| - 1] == ':';
    if left && right then Center else if left then Left else if right then Right else Usual
  }

  // The parts between the |, without the spaces around them. \| is a | in a cell.
  function Cells(s: Source, i: uint32, end: uint32): seq<string>
    requires i <= end && end as int <= |s|
  {
    var from := SkipSpaces(s, i, end);
    var to := TrimBack(s, from, end);
    var first := if from < to && s[from] == '|' then from + 1 else from;
    CellsFrom(s, first, to, first, "", [])
  }

  function CellsFrom(s: Source, i: uint32, end: uint32, start: uint32, cell: string, done: seq<string>): seq<string>
    requires start <= i <= end && end as int <= |s|
    decreases end - i
  {
    if i == end then (if start == end && cell == "" then done else done + [Plain.Trim(cell + s[start..end])])
    else if s[i] == '\\' && i + 1 < end && s[i + 1] == '|' then CellsFrom(s, i + 2, end, i + 2, cell + s[start..i] + "|", done)
    else if s[i] == '|' then CellsFrom(s, i + 1, end, i + 1, "", done + [Plain.Trim(cell + s[start..i])])
    else CellsFrom(s, i + 1, end, start, cell, done)
  }
}
