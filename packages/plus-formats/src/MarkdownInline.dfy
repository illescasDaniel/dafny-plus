// The words of a paragraph: *emphasis*, `code`, [links](url) and so on.
module Plus.MarkdownInline {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Marks = MarkdownText
  import Lines = MarkdownBlocks
  import opened Buffers
  import Plain = Text

  // Words in words, and brackets that are open. A deeper one is text.
  const MaxDepth: nat := 100

  // How long a [name]: may be to be used. Without a limit, a few long ones that are used many times fill the memory: so all of them together are about ten times the text.
  function MostOf(text: string): nat { (1_000_000 + 10 * |text|) / (1 + Plain.Count(text, ']')) }

  function Usable(references: References, most: nat): References {
    if |references| == 0 then references else map name | name in references && |references[name].0| + |references[name].1| <= most :: references[name]
  }

  function ReadAll(blocks: seq<RawBlock>, references: References, depth: nat := MaxNested): seq<Block>
    decreases depth
  {
    if depth == 0 then []
    else Each(blocks, (x: RawBlock) =>
      match x
      case Paragraph(text) => Paragraph(ReadInline(text, references))
      case Heading(level, text) => Heading(level, ReadInline(text, references))
      case CodeBlock(language, code) => CodeBlock(language, code)
      case Quote(inside) => Quote(ReadAll(inside, references, depth - 1))
      case Bullets(items, isTight) => Bullets(Each(items, (item: seq<RawBlock>) => ReadAll(item, references, depth - 1)), isTight)
      case Numbered(first, items, isTight) => Numbered(first, Each(items, (item: seq<RawBlock>) => ReadAll(item, references, depth - 1)), isTight)
      case Table(sides, head, rows) => Table(sides, Each(head, (cell: string) => ReadInline(cell, references)), Each(rows, (row: seq<string>) => Each(row, (cell: string) => ReadInline(cell, references))))
      case Rule => Rule)
  }

  // Something that is read, or * and _ that may begin or end emphasis. `size` is how many marks there were at first. `depth`: how many things are in each other in it.
  datatype Item =
    | Done(value: Inline, depth: nat)
    | Run(mark: char, size: nat, canOpen: bool, canClose: bool)

  // An open [ or ![, what is behind it, and the ones before it. `from` is behind the bracket.
  datatype Open =
    | Bottom(items: seq<Item>)
    | Bracket(items: seq<Item>, from: uint32, isImage: bool, hasBracket: bool, below: Open, height: nat)

  function Height(open: Open): nat { if open.Bottom? then 0 else open.height }

  function With(open: Open, more: seq<Item>): (r: Open)
    ensures Height(r) == Height(open)
  {
    match open
    case Bottom(items) => Bottom(items + more)
    case Bracket(items, from, isImage, hasBracket, below, height) => Bracket(items + more, from, isImage, hasBracket, below, height)
  }

  function WithText(open: Open, text: string): (r: Open)
    ensures Height(r) == Height(open)
  { if text == "" then open else With(open, [Done(Text(text), 0)]) }

  function ReadInline(text: string, references: References): seq<Inline> {
    var s := Lines.Fitting(text);
    if NextSpecial(s, 0) == |s| as uint32 then (if s == "" then [] else [Text(s)])
    else Emphases(Closed(Scan(s, 0, 0, Bottom([]), references, 0, None)))
  }

  ghost function Brackets(open: Open): nat { if open.Bottom? then 0 else 1 + Brackets(open.below) }

  // Brackets that nothing closed are text.
  function Closed(open: Open): seq<Item>
    decreases Brackets(open)
  { if open.Bottom? then open.items else Closed(Under(open, "")) }

  // The bracket was only text.
  function Under(open: Open, more: string): (r: Open)
    requires open.Bracket?
    ensures Brackets(r) < Brackets(open)
  {
    var items := [Done(Text(if open.isImage then "![" else "["), 0)] + open.items + (if more == "" then [] else [Done(Text(more), 0)]);
    match open.below
    case Bottom(before) => Bottom(before + items)
    case Bracket(before, from, isImage, hasBracket, below, height) => Bracket(before + items, from, isImage, hasBracket, below, height)
  }

  predicate IsSpecial(c: char) { c == '\\' || c == '`' || c == '*' || c == '_' || c == '~' || c == '[' || c == ']' || c == '!' || c == '<' || c == '&' || c == '\n' }

  function NextSpecial(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s| && (r as int < |s| ==> IsSpecial(s[r]))
    decreases |s| - i as int
  { if i < |s| as uint32 && !IsSpecial(s[i]) then NextSpecial(s, i + 1) else i }

  // For each number of ` next to each other, where the last ones are.
  function LastTicks(s: Source, i: uint32, found: map<uint32, uint32>): map<uint32, uint32>
    requires i as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then found
    else if s[i] != '`' then LastTicks(s, i + 1, found)
    else var to := RunEnd(s, i, |s| as uint32, '`'); LastTicks(s, to, found[to - i := i])
  }

  // s[start..i] is text. No link may be in the brackets that were open at `linked`, as links are not in links. `ticks`: LastTicks, once a ` was there.
  function Scan(s: Source, i: uint32, start: uint32, open: Open, references: References, linked: uint32, ticks: Option<map<uint32, uint32>>): (r: Open)
    requires start <= i && i as int <= |s|
    decreases |s| - i as int
  {
    var at := NextSpecial(s, i);
    var end := |s| as uint32;
    if at == end then WithText(open, s[start..at])
    else
      match s[at]
      case '\\' =>
        if at + 1 < end && IsAsciiPunctuation(s[at + 1]) then Scan(s, at + 2, at + 1, WithText(open, s[start..at]), references, linked, ticks)
        else if at + 1 < end && s[at + 1] == '\n' then var next := SkipSpaces(s, at + 2, end); Scan(s, next, next, With(WithText(open, s[start..at]), [Done(Break, 0)]), references, linked, ticks)
        else Scan(s, at + 1, start, open, references, linked, ticks)
      case '\n' =>
        var before := SpacesBefore(s, start, at);
        var isBreak := at - before >= 2;
        var next := SkipSpaces(s, at + 1, end);
        Scan(s, next, next, With(WithText(open, s[start..before]), [Done(if isBreak then Break else Text("\n"), 0)]), references, linked, ticks)
      case '`' =>
        var to := RunEnd(s, at, end, '`');
        var n := to - at;
        var last := match ticks case Some(all) => all case None => LastTicks(s, at, map[]);
        (match if n in last && last[n] >= to then TicksFrom(s, to, n) else None
         case Some(close) => Scan(s, close + n, close + n, With(WithText(open, s[start..at]), [Done(Code(CodeOf(s, to, close)), 0)]), references, linked, Some(last))
         case None => Scan(s, to, start, open, references, linked, Some(last)))
      case '&' =>
        (match EntityAt(s, at, end)
         case Some((c, next)) => Scan(s, next, next, WithText(open, s[start..at] + c), references, linked, ticks)
         case None => Scan(s, at + 1, start, open, references, linked, ticks))
      case '<' =>
        (match AddressAt(s, at)
         case Some((url, close)) => Scan(s, close + 1, close + 1, With(WithText(open, s[start..at]), [Done(Link(url, "", [Text(s[at + 1..close])]), 1)]), references, at, ticks)
         case None => Scan(s, at + 1, start, open, references, linked, ticks))
      case '!' =>
        if Is(s, at + 1, '[') && Height(open) < MaxDepth then Scan(s, at + 2, at + 2, Bracketed(WithText(open, s[start..at]), at + 2, true), references, linked, ticks)
        else Scan(s, at + 1, start, open, references, linked, ticks)
      case '[' =>
        if Height(open) < MaxDepth then Scan(s, at + 1, at + 1, Bracketed(WithText(open, s[start..at]), at + 1, false), references, linked, ticks)
        else Scan(s, at + 1, start, open, references, linked, ticks)
      case ']' =>
        if open.Bottom? then Scan(s, at + 1, start, open, references, linked, ticks)
        else
          var inside := WithText(open, s[start..at]);
          (match if open.from <= at && (open.isImage || open.from > linked) then TargetAt(s, at, open.from, open.hasBracket, references) else None
           case Some((url, title, next)) =>
             var words := Emphases(inside.items);
             var item := if open.isImage then Done(Image(url, title, Words(words)), 0) else Done(Link(url, title, words), 1 + Deepest(inside.items));
             Scan(s, next, next, With(open.below, [item]), references, if open.isImage then linked else at, ticks)
           case None => Scan(s, at + 1, at + 1, Under(inside, "]"), references, linked, ticks))
      case mark =>
        var to := RunEnd(s, at, end, mark);
        var size := to - at;
        var before := if at == 0 then ' ' else s[at - 1];
        var behind := if to == end then ' ' else s[to];
        var opens := !IsAnySpace(behind) && (!IsPunctuation(behind) || IsAnySpace(before) || IsPunctuation(before));
        var closes := !IsAnySpace(before) && (!IsPunctuation(before) || IsAnySpace(behind) || IsPunctuation(behind));
        var canOpen := opens && (mark != '_' || !closes || IsPunctuation(before)) && (mark != '~' || size == 2);
        var canClose := closes && (mark != '_' || !opens || IsPunctuation(behind)) && (mark != '~' || size == 2);
        if !canOpen && !canClose then Scan(s, to, start, open, references, linked, ticks)
        else Scan(s, to, to, With(WithText(open, s[start..at]), [Run(mark, size as nat, canOpen, canClose)]), references, linked, ticks)
  }

  function Bracketed(open: Open, from: uint32, isImage: bool): Open {
    var under := match open case Bottom(_) => open case Bracket(_, _, _, _, _, _) => open.(hasBracket := true);
    Bracket([], from, isImage, false, under, Height(open) + 1)
  }

  function SpacesBefore(s: Source, start: uint32, i: uint32): (r: uint32)
    requires start <= i && i as int <= |s|
    ensures start <= r <= i
    decreases i
  { if start < i && s[i - 1] == ' ' then SpacesBefore(s, start, i - 1) else i }

  // Where exactly n ` are.
  function TicksFrom(s: Source, i: uint32, n: uint32): (r: Option<uint32>)
    requires i as int <= |s| && n > 0
    ensures r.Some? ==> i <= r.value && r.value as int + n as int <= |s|
    decreases |s| - i as int
  {
    if i >= |s| as uint32 then None
    else if s[i] != '`' then TicksFrom(s, i + 1, n)
    else var to := RunEnd(s, i, |s| as uint32, '`'); if to - i == n then Some(i) else TicksFrom(s, to, n)
  }

  // Line ends are spaces, and one space at each side is left out, so that `` ` `` can be written.
  function CodeOf(s: Source, i: uint32, end: uint32): string
    requires i <= end && end as int <= |s|
  {
    var isWide := end - i >= 2 && (s[i] == ' ' || s[i] == '\n') && (s[end - 1] == ' ' || s[end - 1] == '\n') && SkipSpaces(s, i, end) < end;
    OneLine(s, if isWide then i + 1 else i, if isWide then end - 1 else end, if isWide then i + 1 else i, "")
  }

  function OneLine(s: Source, i: uint32, end: uint32, start: uint32, done: string): string
    requires start <= i <= end && end as int <= |s|
    decreases end - i
  { if i == end then done + s[start..end] else if s[i] == '\n' then OneLine(s, i + 1, end, i + 1, done + s[start..i] + " ") else OneLine(s, i + 1, end, start, done) }

  // <https://example.com> and <ana@example.com>: the address and the >.
  function AddressAt(s: Source, i: uint32): (r: Option<(string, uint32)>)
    requires Is(s, i, '<')
    ensures r.Some? ==> i < r.value.1 && Is(s, r.value.1, '>')
  {
    var close :- AngleEnd(s, i + 1);
    var name := SchemeEnd(s, i + 1, close);
    if 2 <= name - (i + 1) <= 32 && s[name] == ':' && IsLetter(s[i + 1]) then Some((s[i + 1..close], close))
    else if IsMail(s, i + 1, close) then Some(("mailto:" + s[i + 1..close], close))
    else None
  }

  function AngleEnd(s: Source, i: uint32): (r: Option<uint32>)
    requires i as int <= |s|
    ensures r.Some? ==> i <= r.value && Is(s, r.value, '>')
    decreases |s| - i as int
  { if i >= |s| as uint32 || s[i] <= ' ' || s[i] == '<' then None else if s[i] == '>' then Some(i) else AngleEnd(s, i + 1) }

  function SchemeEnd(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int < |s|
    ensures i <= r <= end
    decreases end - i
  { if i < end && (IsLetter(s[i]) || IsDigit(s[i]) || s[i] == '+' || s[i] == '-' || s[i] == '.') then SchemeEnd(s, i + 1, end) else i }

  predicate IsMail(s: Source, i: uint32, end: uint32)
    requires i <= end && end as int < |s|
  { var at := MailNameEnd(s, i, end); i < at < end && s[at] == '@' && IsHost(s, at + 1, end, at + 1) }

  function MailNameEnd(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int < |s|
    ensures i <= r <= end
    decreases end - i
  { if i < end && (IsLetter(s[i]) || IsDigit(s[i]) || s[i] in ".!#$%&'*+/=?^_`{|}~-") then MailNameEnd(s, i + 1, end) else i }

  predicate IsHost(s: Source, i: uint32, end: uint32, part: uint32)
    requires part <= i <= end && end as int < |s|
    decreases end - i
  {
    if i == end || s[i] == '.' then
      if !(0 < i - part <= 63) || s[part] == '-' || s[i - 1] == '-' then false else if i == end then true else IsHost(s, i + 1, end, i + 1)
    else if IsLetter(s[i]) || IsDigit(s[i]) || s[i] == '-' then IsHost(s, i + 1, end, part)
    else false
  }

  // Behind the ]: (url "title"), [name], [], or nothing when the words are the name.
  function TargetAt(s: Source, i: uint32, from: uint32, hasBracket: bool, references: References): (r: Option<(string, string, uint32)>)
    requires from <= i && Is(s, i, ']')
    ensures r.Some? ==> i < r.value.2 && r.value.2 as int <= |s|
  {
    var direct := if Is(s, i + 1, '(') then DirectAt(s, i + 2) else None;
    if direct.Some? then direct
    else
      var close := if Is(s, i + 1, '[') then LabelEnd(s, i + 2, i + 2) else None;
      if close.Some? && close.value > i + 2 then ReferenceTo(s, i + 2, close.value, close.value + 1, references)
      else if hasBracket then None
      else ReferenceTo(s, from, i, if close.Some? then close.value + 1 else i + 1, references)
  }

  function ReferenceTo(s: Source, i: uint32, end: uint32, next: uint32, references: References): (r: Option<(string, string, uint32)>)
    requires i <= end && end as int <= |s|
    ensures r.Some? ==> r.value.2 == next
  {
    if |references| == 0 || end - i > MaxLabel then None
    else var name := Label(s, i, end); if name != "" && name in references then Some((references[name].0, references[name].1, next)) else None
  }

  function DirectAt(s: Source, i: uint32): (r: Option<(string, string, uint32)>)
    requires i as int <= |s|
    ensures r.Some? ==> i < r.value.2 && r.value.2 as int <= |s|
  {
    var end := |s| as uint32;
    var from := SkipSpaces(s, i, end);
    if Is(s, from, ')') then Some(("", "", from + 1))
    else
      var (url, to) :- UrlAt(s, from);
      var next := SkipSpaces(s, to, end);
      if Is(s, next, ')') then Some((url, "", next + 1))
      else if next == to then None
      else
        var (title, last) :- TitleAt(s, next);
        var close := SkipSpaces(s, last, end);
        if Is(s, close, ')') then Some((url, title, close + 1)) else None
  }

  // ---------------------------------------------------------------- emphasis

  function Deepest(items: seq<Item>, i: nat := 0, done: nat := 0): nat
    requires i <= |items|
    decreases |items| - i
  { if i == |items| then done else Deepest(items, i + 1, if items[i].Done? && items[i].depth > done then items[i].depth else done) }

  // Marks that may open something, what is behind them, and the ones before. `left`: how many of the marks are not used yet. `at`: their place among the items.
  datatype Stack =
    | Ground(behind: seq<Inline>, depth: nat)
    | Marks(behind: seq<Inline>, depth: nat, mark: char, size: nat, left: nat, canClose: bool, at: nat, below: Stack)

  function Behind(stack: Stack, more: seq<Inline>, depth: nat): (r: Stack)
    ensures r.Ground? == stack.Ground? && (stack.Marks? ==> r.Marks? && r.left == stack.left && r.below == stack.below)
  {
    var deepest := if depth > stack.depth then depth else stack.depth;
    match stack
    case Ground(first, _) => Ground(first + more, deepest)
    case Marks(first, _, mark, size, left, canClose, at, below) => Marks(first + more, deepest, mark, size, left, canClose, at, below)
  }

  function Emphases(items: seq<Item>): seq<Inline> { if HasRun(items, 0) then WithEmphasis(items) else Joined(Each(items, ValueOf)) }

  predicate HasRun(items: seq<Item>, i: nat)
    decreases |items| - i
  { if i >= |items| then false else if items[i].Run? then true else HasRun(items, i + 1) }

  function ValueOf(item: Item): Inline { match item case Done(value, _) => value case Run(mark, size, _, _) => Text(Plain.Repeat(mark, size)) }

  function WithEmphasis(items: seq<Item>): seq<Inline> { Joined(Settled(EmphasesFrom(items, 0, Ground([], 0), map[]), [], 0).0) }

  // Marks that nothing closed are text.
  function Settled(stack: Stack, behind: seq<Inline>, depth: nat): (seq<Inline>, nat)
    decreases stack
  {
    var deepest := if depth > stack.depth then depth else stack.depth;
    match stack
    case Ground(first, _) => (first + behind, deepest)
    case Marks(first, _, mark, _, left, _, _, below) => Settled(below, [Text(Plain.Repeat(mark, left))] + first + behind, deepest)
  }

  // `none`: for a kind of closing marks, nothing before this place opens them.
  function EmphasesFrom(items: seq<Item>, i: nat, stack: Stack, none: map<(char, bool, nat), nat>): Stack
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then stack
    else
      match items[i]
      case Done(value, depth) => EmphasesFrom(items, i + 1, Behind(stack, [value], depth), none)
      case Run(mark, size, canOpen, canClose) =>
        var (closed, left, isNone) := if canClose then Close(stack, mark, size, size, canOpen, if (mark, canOpen, size % 3) in none then none[(mark, canOpen, size % 3)] else 0) else (stack, size, false);
        var next :=
          if left == 0 then closed
          else if canOpen then Marks([], 0, mark, size, left, canClose, i, closed)
          else Behind(closed, [Text(Plain.Repeat(mark, left))], 0);
        EmphasesFrom(items, i + 1, next, if isNone then none[(mark, canOpen, size % 3) := i] else none)
  }

  // Uses closing marks with those before them, as long as some fit. Also how many are left, and whether none fitted at last.
  function Close(stack: Stack, mark: char, size: nat, left: nat, canOpen: bool, from: nat): (r: (Stack, nat, bool))
    decreases left
  {
    if left == 0 then (stack, 0, false)
    else
      match Opening(stack, mark, size, canOpen, from, [], 0)
      case None => (stack, left, true)
      case Some((opening, inside, depth)) =>
        var n := if left >= 2 && opening.left >= 2 then 2 else 1;
        if depth >= MaxDepth then (stack, left, false)
        else
          var made := if mark == '~' then Struck(Joined(inside)) else if n == 2 then Strong(Joined(inside)) else Emphasis(Joined(inside));
          var rest := if opening.left > n then Marks([made], depth + 1, opening.mark, opening.size, opening.left - n, opening.canClose, opening.at, opening.below) else Behind(opening.below, [made], depth + 1);
          Close(rest, mark, size, left - n, canOpen, from)
  }

  // The last marks that these can close, and everything behind them.
  function Opening(stack: Stack, mark: char, size: nat, canOpen: bool, from: nat, behind: seq<Inline>, depth: nat): (r: Option<(Stack, seq<Inline>, nat)>)
    ensures r.Some? ==> r.value.0.Marks? && r.value.0.left > 0
    decreases stack
  {
    match stack
    case Ground(_, _) => None
    case Marks(first, own, other, otherSize, left, canClose, at, below) =>
      var deepest := if depth > own then depth else own;
      if at < from then None
      else if other == mark && left > 0 && !((canClose || canOpen) && (size + otherSize) % 3 == 0 && !(size % 3 == 0 && otherSize % 3 == 0)) && (mark != '~' || left >= 2) then Some((stack, first + behind, deepest))
      else Opening(below, mark, size, canOpen, from, [Text(Plain.Repeat(other, left))] + first + behind, deepest)
  }

  // Texts next to each other are one.
  function Joined(items: seq<Inline>, i: nat := 0, text: string := "", done: seq<Inline> := []): (r: seq<Inline>)
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Ended(text, done)
    else match items[i] case Text(more) => Joined(items, i + 1, text + more, done) case other => Joined(items, i + 1, "", Ended(text, done) + [other])
  } by method {
    if i == 0 && |items| == 1 && text == "" && done == [] {
      if !items[0].Text? { assert [] + [items[0]] == items; return items; }
      assert "" + items[0].text == items[0].text;
      return Ended(items[0].text, []);
    }
    var out := new Buffer<Inline>();
    out.PutAll(done);
    assert out.all == done;
    var collected := text;
    var k := i;
    while k < |items|
      invariant i <= k <= |items| && out.Valid() && fresh(out.Own())
      invariant Joined(items, i, text, done) == Joined(items, k, collected, out.all)
    {
      match items[k] {
        case Text(more) => if collected == "" { assert collected + more == more; collected := more; } else { collected := collected + more; }
        case other =>
          if collected != "" { out.Put(Text(collected)); }
          out.Put(other);
          collected := "";
      }
      k := k + 1;
    }
    if collected != "" { out.Put(Text(collected)); }
    r := out.Contents();
  }

  function Ended(text: string, done: seq<Inline>): seq<Inline> { if text == "" then done else done + [Text(text)] }
}
