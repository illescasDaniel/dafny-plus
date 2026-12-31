// The second half of reading HTML, as the standard says (https://html.spec.whatwg.org/#tree-construction): from tags and texts to elements in elements, whatever is missing or wrong.
// The names of the modes and most steps are those of the standard. Comments are read and left out.
//
// An element is open while it is on the stack, and becomes a value once it is closed. The standard moves elements that are closed already; here nothing has to be moved:
// what it puts before a table is kept with the open table, and what it takes from the middle of the stack stays there until all in it is closed (`isOut`).
//
// All of it are functions: each step makes the next State from the one before. So a page can be read in a function of yours, and in a proof.
module Plus.HtmlTree {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened HtmlTokens
  import opened N = HtmlNames
  import X = Xml
  import Toml
  import Sort
  import Plain = Text

  type Xml = X.Xml
  type Attributes_ = seq<(string, string)>

  // Elements in each other. What would be deeper is put next to the last one instead, as browsers do, with 512.
  const MaxDepth: uint32 := 500

  // So many of <b> and the like are remembered at once, for the next paragraph, and so many of them and of markers.
  const MostFormats: uint32 := 100
  const MostListed: uint32 := 1200

  datatype Space = OfHtml | OfSvg | OfMath

  // Where an element belongs: into the one below it, before or after the one with this number on the stack, or into the head that was closed already.
  datatype Place = Inside | Before(number: uint32) | After(number: uint32) | Late

  datatype Open = Open(id: uint32, tag: Tag, space: Space, name: string, attributes: Attributes_, place: Place := Inside, isOut: bool := false, before: seq<Xml> := [], after: seq<Xml> := [])

  // What is closed in an element, the last one first.
  datatype Items = NoItems | More(x: Xml, before: Items)

  // The elements that are open, the last one first. `number`: 1 for the lowest one, which is <html>.
  datatype Stack = Bottom | On(e: Open, items: Items, below: Stack, number: uint32)

  // <b>, <a> and the like, which are opened again in the next paragraph. A Marker is where a cell or the like began: what is before it is not for what is in it.
  // `key`: the attributes in order.
  datatype Formatting = Marker | Format(id: uint32, tag: Tag, name: string, attributes: Attributes_, key: Attributes_)

  datatype Mode =
    | Initial | BeforeHtml | BeforeHead | InHead | AfterHead | InBody | InRaw | InTable | InTableText | InCaption | InColumnGroup | InTableBody | InRow | InCell
    | InSelect | InSelectInTable | InTemplate | AfterBody | InFrameset | AfterFrameset | AfterAfterBody | AfterAfterFrameset

  // How the text of an element is read in which nothing is a tag.
  datatype Raw = NoRaw | RawText(name: string) | WordsOnly(name: string) | ScriptText | PlainText

  // ---------------------------------------------------------------- kinds of elements

  predicate IsHeading(t: Tag) { t == H1 || t == H2 || t == H3 || t == H4 || t == H5 || t == H6 }

  predicate IsFormatting(t: Tag) {
    t == A || t == B || t == I || t == Strong || t == Em || t == Code || t == Font || t == U || t == S || t == Small || t == Big || t == Tt || t == Strike || t == Nobr
  }

  // <div>, <ul> and the like, and those that end as they do.
  predicate IsBlock(t: Tag) {
    || t == Div || t == Ul || t == Ol || t == Section || t == Article || t == Header || t == Footer || t == Nav || t == Main || t == Aside || t == Figure || t == Figcaption
    || t == Blockquote || t == Dl || t == Details || t == Summary || t == Fieldset || t == Address || t == Center || t == Dialog || t == Dir || t == Hgroup || t == Menu || t == Search
  }

  predicate IsTableTag(t: Tag) { t == Table || t == Tbody || t == Tr || t == Thead || t == Tfoot }

  // A <dialog> is none of them, as the standard has it.
  predicate IsSpecial(t: Tag) {
    || (IsBlock(t) && t != Dialog) || t == P || t == Li || t == Td || IsTableTag(t) || t == Th || IsHeading(t) || t == Body || t == Html || t == Head || t == Applet || t == Area || t == Base || t == Basefont || t == Bgsound || t == Br || t == Button
    || t == Caption || t == Col || t == Colgroup || t == Dd || t == Dt || t == Embed || t == Form || t == Frame || t == Frameset || t == Hr || t == Iframe || t == Img || t == Input || t == Keygen || t == Link || t == Listing
    || t == Marquee || t == Meta || t == Noembed || t == Noframes || t == Noscript || t == Object || t == Param || t == Plaintext || t == Pre || t == Script || t == Select || t == SourceTag || t == Style || t == Template
    || t == Textarea || t == Title || t == Track || t == Wbr || t == Xmp
  }

  // A tag below one of these is not seen from above.
  predicate IsEdge(t: Tag) { t == Td || t == Th || t == Table || t == Html || t == Caption || t == Applet || t == Marquee || t == Object || t == Template }

  // Elements that end by themselves before others.
  predicate IsImplied(t: Tag) { t == P || t == Li || t == Dd || t == Dt || t == OptionTag || t == Optgroup || t == Rb || t == Rp || t == Rt || t == Rtc }

  // Of SVG and MathML, those that hold HTML or a text.
  predicate IsForeignEdge(e: Open) {
    match e.space
    case OfHtml => false
    case OfSvg => e.name == "foreignObject" || e.name == "desc" || e.name == "title"
    case OfMath => IsMathText(e) || e.name == "annotation-xml"
  }

  predicate IsMathText(e: Open) { e.space == OfMath && (e.name == "mi" || e.name == "mo" || e.name == "mn" || e.name == "ms" || e.name == "mtext") }

  predicate IsHtmlPoint(e: Open) {
    || (e.space == OfSvg && IsForeignEdge(e))
    || (e.space == OfMath && e.name == "annotation-xml" && (match Toml.PlaceOf(e.attributes, "encoding") case Some(i) => Plain.ToLowerAscii(e.attributes[i].1) in ["text/html", "application/xhtml+xml"] case None => false))
  }

  // In HTML these letters are spaces only when nothing else is in the text.
  predicate IsBlank(text: string) { forall c <- text :: IsSpace(c) }
  by method {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: IsSpace(text[k])
    { if !IsSpace(text[i]) { return false; } }
    return true;
  }

  // How many of them are at the start.
  function Blanks(text: Source, i: uint32 := 0): (r: uint32)
    requires i as int <= |text|
    ensures r as int <= |text|
    decreases |text| - i as int
  { if i < |text| as uint32 && IsSpace(text[i]) then Blanks(text, i + 1) else i }

  function Without(text: string, isWanted: char -> bool, i: nat := 0, done: string := ""): string
    requires i <= |text|
    decreases |text| - i
  { if i == |text| then done else Without(text, isWanted, i + 1, if isWanted(text[i]) then done + [text[i]] else done) }

  function WithoutZeros(text: string): string { Without(text, c => c != '\0') }
  by method {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: text[k] != '\0'
    { if text[i] == '\0' { return Without(text, c => c != '\0'); } }
    AllStay(text, 0, "");
    return text;
  }

  lemma AllStay(text: string, i: nat, done: string)
    requires i <= |text| && forall k | i <= k < |text| :: text[k] != '\0'
    ensures Without(text, c => c != '\0', i, done) == done + text[i..]
    decreases |text| - i
  { if i < |text| { AllStay(text, i + 1, done + [text[i]]); } }

  // By their names, so that two that say the same in another order are equal.
  function InOrder(attributes: Attributes_): Attributes_ {
    if |attributes| < 2 then attributes else Sort.Sorted(attributes, (a: (string, string), b: (string, string)) => Sort.TextLessOrEqual(a.0, b.0, 0))
  }

  // How much a copy of an element adds to a page, in characters.
  function Cost(attributes: Attributes_, i: nat := 0, sum: uint32 := 32): (r: uint32)
    requires i <= |attributes|
    decreases |attributes| - i
  {
    if i == |attributes| then sum
    else
      var n := |attributes[i].0| + |attributes[i].1|;
      if n >= 0x1000_0000 || sum >= 0x1000_0000 then 0xFFFF_FFFF else Cost(attributes, i + 1, sum + n as uint32 + 8)
  }

  function Added(to: Attributes_, more: Attributes_, i: nat := 0): Attributes_
    requires i <= |more|
    decreases |more| - i
  { if i == |more| then to else Added(if |to| >= MaxAttributes as int || Toml.PlaceOf(to, more[i].0).Some? then to else to + [more[i]], more, i + 1) }

  function Renamed(attributes: Attributes_, names: map<string, string>): (r: Attributes_)
  { seq(|attributes|, k requires 0 <= k < |attributes| => (if attributes[k].0 in names then names[attributes[k].0] else attributes[k].0, attributes[k].1)) }

  function LineEnds(s: Source, i: uint32 := 0, start: uint32 := 0, done: string := ""): (r: string)
    requires start <= i && i as int <= |s|
    ensures |r| <= |done| + |s| - start as int
    decreases |s| - i as int
  {
    if i == |s| as uint32 then done + s[start..]
    else if s[i] != '\r' then LineEnds(s, i + 1, start, done)
    else LineEnds(s, i + 1, i + 1, done + s[start..i] + (if i + 1 < |s| as uint32 && s[i + 1] == '\n' then "" else "\n"))
  }

  predicate IsForHead(tag: Tag) { tag == Base || tag == Basefont || tag == Bgsound || tag == Link || tag == Meta || tag == Noframes || tag == Script || tag == Style || tag == Template || tag == Title }

  // The parts of a table, as the first tag of the next part.
  predicate IsPart(t: Tag) { t == Caption || t == Col || t == Colgroup || t == Tbody || t == Tfoot || t == Thead }

  predicate IsCell(t: Tag) { t == Td || t == Th }

  // Tags that no picture and no formula has: it was not closed.
  predicate IsOnlyHtml(tag: Tag, attributes: Attributes_) {
    || IsHeading(tag) || tag == B || tag == Big || tag == Blockquote || tag == Body || tag == Br || tag == Center || tag == Code || tag == Dd || tag == Div || tag == Dl || tag == Dt || tag == Em || tag == Embed
    || tag == Head || tag == Hr || tag == I || tag == Img || tag == Li || tag == Listing || tag == Menu || tag == Meta || tag == Nobr || tag == Ol || tag == P || tag == Pre || tag == Ruby || tag == S || tag == Small || tag == Span
    || tag == Strong || tag == Strike || tag == Sub || tag == Sup || tag == Table || tag == Tt || tag == U || tag == Ul || tag == Var
    || (tag == Font && exists a <- attributes :: a.0 == "color" || a.0 == "face" || a.0 == "size")
  }

  // An <input> that nobody sees.
  predicate IsHiddenInput(attributes: Attributes_) { match Toml.PlaceOf(attributes, "type") case Some(k) => Plain.ToLowerAscii(attributes[k].1) == "hidden" case None => false }

  // ---------------------------------------------------------------- what is closed

  ghost function Count(items: Items): nat { if items.NoItems? then 0 else Count(items.before) + 1 }

  function Sequence(items: Items): (r: seq<Xml>)
    ensures |r| == Count(items)
  { if items.NoItems? then [] else Sequence(items.before) + [items.x] }
  by method {
    if items.NoItems? { return []; }
    if items.before.NoItems? { return [items.x]; }
    var n: uint32, rest := 0, items;
    while rest.More?
      invariant n <= 0x7FFF_FFF0 && n as int + Count(rest) == Count(items)
      decreases rest
    {
      if n == 0x7FFF_FFF0 { var all := Slowly(items); return all; }
      n, rest := n + 1, rest.before;
    }
    var all := new Xml[n];
    var i := n;
    rest := items;
    while i > 0
      invariant i <= n && Count(rest) == i as int && Sequence(rest) + all[i..] == Sequence(items)
    {
      i := i - 1;
      all[i] := rest.x;
      assert all[i..] == [rest.x] + all[i + 1..];
      rest := rest.before;
    }
    assert all[0..] == all[..];
    return all[..];
  }

  // For more than an array can have.
  method Slowly(items: Items) returns (r: seq<Xml>)
    ensures r == Sequence(items)
  {
    r := [];
    var rest := items;
    while rest.More?
      invariant Sequence(rest) + r == Sequence(items)
      decreases rest
    { r := [rest.x] + r; rest := rest.before; }
  }

  // Texts next to each other are one.
  function WithLast(items: Items, x: Xml): Items {
    if x.Text? && items.More? && items.x.Text? then More(X.Text(items.x.text + x.text), items.before) else More(x, items)
  }

  // ---------------------------------------------------------------- the stack

  const NoOpen := Open(0, 0, OfHtml, "", [])

  ghost function Height(st: Stack): nat { if st.Bottom? then 0 else Height(st.below) + 1 }

  function Next_(number: uint32): uint32 { if number < 0xFFFF_FFFF then number + 1 else number }

  function Sum(a: uint32, b: uint32): uint32 { if a < 0x8000_0000 && b < 0x8000_0000 then a + b else a }

  function NumberOf(st: Stack): uint32 { if st.Bottom? then 0 else st.number }

  // The stack up to the one with this number.
  function Down(st: Stack, number: uint32): Stack { if st.Bottom? || st.number <= number then st else Down(st.below, number) }

  function Changed(st: Stack, number: uint32, change: Open -> Open): (r: Stack)
    ensures Height(r) == Height(st)
  {
    if st.Bottom? then st
    else if st.number == number then On(change(st.e), st.items, st.below, st.number)
    else On(st.e, st.items, Changed(st.below, number, change), st.number)
  }

  datatype Scope = Seen | OfButton | OfList | OfTable | OfSelect

  // Its number, or 0: it is not there, or not to be seen from the top.
  function Locate(st: Stack, tag: Tag, scope: Scope, id: uint32): uint32 {
    if st.Bottom? then 0
    else if st.e.isOut then Locate(st.below, tag, scope, id)
    else if (if id != 0 then st.e.id == id else st.e.tag == tag) then st.number
    else if IsEnd(st.e, scope) then 0
    else Locate(st.below, tag, scope, id)
  }

  // What is below it is not seen.
  predicate IsEnd(e: Open, scope: Scope) {
    match scope
    case OfTable => e.tag == Table || e.tag == Template || e.tag == Html
    case OfSelect => e.tag != OptionTag && e.tag != Optgroup
    case _ => IsEdge(e.tag) || IsForeignEdge(e) || (scope == OfButton && e.tag == Button) || (scope == OfList && (e.tag == Ol || e.tag == Ul))
  }

  predicate IsThere(st: Stack, tag: Tag) { st.On? && ((st.e.tag == tag && !st.e.isOut) || IsThere(st.below, tag)) }

  // The number of the one with this id, also when it was taken out.
  function WithId(st: Stack, id: uint32): uint32 { if st.Bottom? then 0 else if st.e.id == id then st.number else WithId(st.below, id) }

  predicate IsOpen(st: Stack, id: uint32) { if st.Bottom? then false else if st.e.id == id then !st.e.isOut else IsOpen(st.below, id) }

  // Before the table, or at the end of a <template>.
  function Foster(st: Stack, top: uint32): Place {
    if st.Bottom? then (if top > 1 then After(2) else Inside)
    else if st.e.tag == Table && !st.e.isOut then Before(st.number)
    else if st.e.tag == Template && !st.e.isOut then (if st.number < top then After(st.number + 1) else Inside)
    else Foster(st.below, top)
  }

  // The lowest block above that number, or 0.
  function BlockAbove(st: Stack, number: uint32, found: uint32): uint32 {
    if st.Bottom? || st.number <= number then found
    else BlockAbove(st.below, number, if !st.e.isOut && (IsSpecial(st.e.tag) || IsForeignEdge(st.e)) then st.number else found)
  }

  // What is above that number, on top of another stack. What belonged before one of these still does.
  function Onto(st: Stack, number: uint32, base: Stack): Stack {
    if st.Bottom? || st.number <= number then base
    else var below := Onto(st.below, number, base); On(st.e.(place := Moved(st.e.place, number, NumberOf(base))), st.items, below, Next_(NumberOf(below)))
  }

  function Moved(place: Place, number: uint32, base: uint32): Place {
    match place
    case Before(n) => if n > number then Before(Sum(n - number, base)) else place
    case After(n) => if n > number then After(Sum(n - number, base)) else place
    case _ => place
  }

  // The <li> or the like that ends before the next one, or 0: a list or another block is in between.
  function ItemAbove(st: Stack, one: Tag, other: Tag): Tag {
    if st.Bottom? then 0
    else if st.e.isOut then ItemAbove(st.below, one, other)
    else if st.e.tag == one || st.e.tag == other then st.e.tag
    else if (IsSpecial(st.e.tag) || IsForeignEdge(st.e)) && st.e.tag != Address && st.e.tag != Div && st.e.tag != P then 0
    else ItemAbove(st.below, one, other)
  }

  // The number of the heading that a </h2> ends, whichever it is.
  function HeadingAt(st: Stack): uint32 {
    if st.Bottom? then 0
    else if st.e.isOut then HeadingAt(st.below)
    else if IsHeading(st.e.tag) then st.number
    else if IsEdge(st.e.tag) || IsForeignEdge(st.e) then 0
    else HeadingAt(st.below)
  }

  // The number of the element that any other end tag ends.
  function NamedAt(st: Stack, name: string, tag: Tag): uint32 {
    if st.Bottom? then 0
    else if st.e.isOut then NamedAt(st.below, name, tag)
    else if st.e.space == OfHtml && st.e.tag == tag && (tag != 0 || st.e.name == name) then st.number
    else if IsSpecial(st.e.tag) || IsForeignEdge(st.e) then 0
    else NamedAt(st.below, name, tag)
  }

  // In a picture or a formula: the number of the element with this name, and 1 when an element of HTML comes first.
  function ForeignAt(st: Stack, name: string): uint32 {
    if st.Bottom? || st.number <= 1 then 0
    else if st.e.isOut then ForeignAt(st.below, name)
    else if st.e.space == OfHtml then 1
    else if Plain.ToLowerAscii(st.e.name) == name then st.number
    else ForeignAt(st.below, name)
  }

  predicate IsInTable(st: Stack) { st.On? && st.e.tag != Template && (st.e.tag == Table || IsInTable(st.below)) }

  // ---------------------------------------------------------------- <b>, <a> and the like, in the order in which they were opened

  function Marked(list: seq<Formatting>): seq<Formatting> { if list == [] then [Marker] else (if |list| >= MostListed as int then list[MostListed / 2..] else list) + [Marker] }

  // The place behind the last marker.
  function BehindMarker(list: seq<Formatting>, k: nat): (r: nat)
    requires k <= |list|
    ensures r <= k
  { if k == 0 || list[k - 1].Marker? then k else BehindMarker(list, k - 1) }

  // The third one that is as this one: three of the same are enough.
  function ThirdOf(list: seq<Formatting>, tag: Tag, key: Attributes_, k: nat, same: nat): (r: Option<nat>)
    requires k <= |list|
    ensures r.Some? ==> r.value < |list|
    decreases k
  {
    if k == 0 || list[k - 1].Marker? then None
    else if list[k - 1].tag == tag && list[k - 1].key == key then (if same == 2 then Some(k - 1) else ThirdOf(list, tag, key, k - 1, same + 1))
    else ThirdOf(list, tag, key, k - 1, same)
  }

  // Those from here on were closed with their paragraph.
  function ClosedFrom(list: seq<Formatting>, st: Stack, k: nat): (r: nat)
    requires k <= |list|
    ensures r <= k
  { if k == 0 || list[k - 1].Marker? || IsOpen(st, list[k - 1].id) then k else ClosedFrom(list, st, k - 1) }

  function PlaceIn(list: seq<Formatting>, id: uint32, k: nat): (r: Option<nat>)
    requires k <= |list|
    ensures r.Some? ==> r.value < |list|
    decreases k
  { if k == 0 then None else if list[k - 1].Format? && list[k - 1].id == id then Some(k - 1) else PlaceIn(list, id, k - 1) }

  function LastOf(list: seq<Formatting>, tag: Tag, k: nat): (r: Option<nat>)
    requires k <= |list|
    ensures r.Some? ==> r.value < |list| && list[r.value].Format?
    decreases k
  { if k == 0 || list[k - 1].Marker? then None else if list[k - 1].tag == tag then Some(k - 1) else LastOf(list, tag, k - 1) }

  // ---------------------------------------------------------------- the reader

  // `context`: for a part of a page, the element that it is from. Its attributes only matter for annotation-xml.
  function Read(text: Source, context: Option<Open>): seq<Xml> {
    var s: Source := if '\r' in text then LineEnds(text) else text;
    var tag := if context.Some? && context.value.space == OfHtml && s != "" then context.value.tag else 0;
    if tag == Title || tag == Textarea then [X.Text(Decode(Kept(s), false))]
    else if tag == Style || tag == Xmp || tag == Iframe || tag == Noembed || tag == Noframes || tag == Script || tag == Plaintext then [X.Text(Kept(s))]
    else Run(s, 0, Begin(context, if |s| >= 0x3000_0000 then 0xC000_0000 else |s| as uint32 * 4 + 40_000)).Finish()
  }

  function Begin(context: Option<Open>, budget: uint32): State {
    var b := State(Initial, InBody, Bottom, [], 1, 0, false, false, NoRaw, "", Rare(context, [], budget, 0, false, [], false, false, true, map[], map[]));
    match context
    case None => b
    case Some(e) =>
      var b := b.Push(Html, "html", []);
      var b := b.(rare := b.rare.(templates := if e.tag == Template then [InTemplate] else [], form := if e.tag == Form then 0xFFFF_FFFF else 0));
      b.To(b.ModeFor(b.stack))
  }

  function {:tailrecursion} Run(s: Source, i: uint32, b: State): State
    requires i as int <= |s|
    decreases |s| - i as int, if b.raw == NoRaw then 0 else 1
  {
    if i == |s| as uint32 then b
    else if b.raw != NoRaw then var to := EndOfRaw(s, i, b.raw); Run(s, to, b.TakeRaw(s[i..to]))
    else var (token, next) := Next(s, i, b.stack.On? && b.Adjusted().space != OfHtml); Run(s, next, b.Handle(token))
  }

  // Where the text of a <script>, <title> and so on ends. The tag that ends it comes next.
  function EndOfRaw(s: Source, i: uint32, raw: Raw): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
  {
    match raw
    case RawText(name) => if |name| < 1000 then RawEnd(s, i, name) else i
    case WordsOnly(name) => if |name| < 1000 then RawEnd(s, i, name) else i
    case ScriptText => ScriptEnd(s, i)
    case _ => |s| as uint32
  }

  // Again: the token is for the next mode too.
  datatype Went = Done(b: State) | Again(b: State)

  // What MoveOut finds between the two elements.
  datatype Moving = Moving(b: State, again: seq<Open>, bookmark: nat)

  // What seldom changes, so that the rest is quick to change.
  datatype Rare = Rare(
    context: Option<Open>,
    templates: seq<Mode>,
    budget: uint32,                    // how many characters the elements may have that are opened again: without a limit, a small text could ask for a very large page
    form: uint32,                      // the id of the open <form>, or 0
    hasHead: bool,
    late: seq<Xml>,                    // for the <head>, but found behind it
    isLate: bool,
    isQuirky: bool,
    isFramesetFine: bool,
    svgNames: map<string, string>,
    svgAttributes: map<string, string>)

  datatype State = State(
    mode: Mode,
    original: Mode,                    // to go back to, after InRaw and InTableText
    stack: Stack,
    list: seq<Formatting>,
    ids: uint32,
    paragraphs: uint32,                // how many <p> are open, or more. With none, nobody has to look for one
    isFostering: bool,                 // what does not belong into a table goes before it
    skipsLine: bool,                   // the line end after <pre>
    raw: Raw,
    waiting: string,                   // in a table, until it is clear whether it is only space
    rare: Rare)
  {
    function To(mode: Mode): State { this.(mode := mode) }

    // This page has something in it, so a <frameset> comes too late.
    function Filled(): State { if rare.isFramesetFine then this.(rare := rare.(isFramesetFine := false)) else this }

    function Top(): Open { if stack.On? then stack.e else NoOpen }

    // How many are open.
    function Used(): uint32 { NumberOf(stack) }

    // For a part of a page, the element it is from counts as the lowest one.
    function Adjusted(): Open { if rare.context.Some? && Used() == 1 then rare.context.value else Top() }

    // ---------------------------------------------------------------- what goes where

    function Put(place: Place, x: Xml): (r: State)
      ensures Height(r.stack) == Height(stack)
    {
      if stack.Bottom? then this
      else match place
        case Late => this.(rare := rare.(late := rare.late + [x]))
        case Before(n) => if n <= stack.number then this.(stack := Changed(stack, n, (e: Open) => e.(before := e.before + [x]))) else Append(x)
        case After(n) => if n <= stack.number then this.(stack := Changed(stack, n, (e: Open) => e.(after := e.after + [x]))) else Append(x)
        case Inside => Append(x)
    }

    function Append(x: Xml): (r: State)
      requires stack.On?
      ensures Height(r.stack) == Height(stack)
    { this.(stack := On(stack.e, WithLast(stack.items, x), stack.below, stack.number)) }

    function PutAll(place: Place, all: seq<Xml>, i: nat := 0): (r: State)
      requires i <= |all|
      ensures Height(r.stack) == Height(stack)
      decreases |all| - i
    { if i == |all| then this else Put(place, all[i]).PutAll(place, all, i + 1) }

    // Where the next element or text goes.
    function Here(): Place { if rare.isLate then Late else if isFostering && IsTableTag(Top().tag) then Foster(stack, Used()) else Inside }

    function AddText(text: string): (r: State)
      ensures Height(r.stack) == Height(stack)
    { Put(Here(), X.Text(text)) }

    // An element with nothing in it.
    function Void(name: string, attributes: Attributes_): State { Put(Here(), X.Element(name, attributes, [])) }

    // ---------------------------------------------------------------- open and close

    function Push(tag: Tag, name: string, attributes: Attributes_, space: Space := OfHtml): State {
      if Used() < MaxDepth then PushAt(tag, name, attributes, space)
      else
        var last := Top().tag;
        var b := Close();
        var b := if last == Applet || last == Marquee || last == Object || last == Template || IsCell(last) || last == Caption then b.Forget() else b;
        var b := if last == Template && rare.templates != [] then b.(rare := b.rare.(templates := rare.templates[..|rare.templates| - 1])) else b;
        b.PushAt(tag, name, attributes, space)
    }

    // As Push(...).To(mode), and with isMarked .Mark() too, in one step: cells and rows are most of many pages.
    function PushTo(mode: Mode, tag: Tag, name: string, attributes: Attributes_, isMarked: bool := false): State {
      if Used() < MaxDepth then
        this.(mode := mode, list := if isMarked then Marked(list) else list, stack := On(Open(ids, tag, OfHtml, name, attributes, Here()), NoItems, stack, Next_(Used())), ids := Later(ids))
      else var b := Push(tag, name, attributes); (if isMarked then b.Mark() else b).To(mode)
    }

    function PushAt(tag: Tag, name: string, attributes: Attributes_, space: Space): State {
      this.(stack := On(Open(ids, tag, space, name, attributes, Here()), NoItems, stack, Next_(Used())), ids := Later(ids), paragraphs := if tag == P then Next_(paragraphs) else paragraphs)
    }

    // The id of a <form> is never that of another element.
    function Later(id: uint32): uint32 { if id < 0xFFFF_FFFE then id + 1 else id }

    // The element on top becomes a value.
    function Close(): (r: State)
      ensures stack.On? ==> Height(r.stack) == Height(stack) - 1
      ensures stack.Bottom? ==> r == this
    {
      if stack.Bottom? then this
      else
        var e := stack.e;
        var x := X.Element(e.name, e.attributes, Sequence(stack.items));
        var left := if e.tag == P && paragraphs > 0 then paragraphs - 1 else paragraphs;
        var below := stack.below;
        if e.place.Inside? && below.On? && e.before == [] && e.after == [] then this.(stack := On(below.e, WithLast(below.items, x), below.below, below.number), paragraphs := left)
        else var b := this.(stack := below, paragraphs := left); b.PutAll(e.place, e.before).Put(e.place, x).PutAll(e.place, e.after)
    }

    // The same, also for those below it that were taken from the stack already. The lowest one stays.
    function Pop(): (r: State)
      ensures Height(r.stack) <= Height(stack) && (Used() > 1 ==> Height(r.stack) < Height(stack))
    { if Used() <= 1 then this else Close().CloseOut() }

    function CloseOut(): (r: State)
      ensures Height(r.stack) <= Height(stack)
      decreases Height(stack)
    { if Used() > 1 && stack.e.isOut then Close().CloseOut() else this }

    // Until the one with this number is closed.
    function PopTo(number: uint32): (r: State)
      ensures Height(r.stack) <= Height(stack)
      decreases Height(stack)
    { if Used() >= number && Used() > 1 then Pop().PopTo(number) else this }

    function PopThrough(tag: Tag): (r: State)
      ensures Height(r.stack) <= Height(stack)
      decreases Height(stack)
    { if Used() <= 1 then this else if stack.e.tag == tag then Pop() else Pop().PopThrough(tag) }

    // It is no longer on the stack, but what is above it stays in it.
    function TakeOut(number: uint32): State { if number == Used() then Pop() else this.(stack := Changed(stack, number, (e: Open) => e.(isOut := true))) }

    predicate Sees(tag: Tag, scope: Scope := Seen) { Locate(stack, tag, scope, 0) > 0 }

    // <p>, <li> and the like end without a tag.
    function EndImplied(but: Tag := 0, isAll: bool := false): (r: State)
      ensures Height(r.stack) <= Height(stack)
      decreases Height(stack)
    {
      if Used() <= 1 then this
      else
        var tag := stack.e.tag;
        if tag != but && (IsImplied(tag) || (isAll && (tag == Caption || tag == Colgroup || tag == Tbody || tag == Td || tag == Tfoot || tag == Th || tag == Thead || tag == Tr))) then Pop().EndImplied(but, isAll) else this
    }

    // Its end, when it is open, and that of all in it.
    function EndOf(tag: Tag, scope: Scope := Seen, but: Tag := 0): State { if Sees(tag, scope) then EndImplied(but).PopThrough(tag) else this }

    function CloseP(): State { if paragraphs == 0 then this else EndOf(P, OfButton, P) }

    // What begins a block: </p> first, when one is open.
    function PushBlock(tag: Tag, name: string, attributes: Attributes_): State { CloseP().Push(tag, name, attributes) }

    // ---------------------------------------------------------------- <b>, <a> and the like

    // The one on top was opened by <b> or the like.
    function Remember(): State {
      var e := Top();
      var key := InOrder(e.attributes);
      var list := match ThirdOf(list, e.tag, key, |list|, 0) case Some(k) => list[..k] + list[k + 1..] case None => list;
      var list := if |list| >= MostFormats as int then list[1..] else list;
      this.(list := list + [Format(e.id, e.tag, e.name, e.attributes, key)])
    }

    function Mark(): State { this.(list := Marked(list)) }

    // Up to the last marker, in the next mode.
    function Forget(next: Mode := mode): State { var k := BehindMarker(list, |list|); this.(list := if k > 1 then list[..k - 1] else [], mode := next) }

    // Those that were closed with their paragraph are opened again.
    function Reopen(): State {
      if list == [] then this
      else var k := ClosedFrom(list, stack, |list|); if k == |list| then this else ReopenFrom(list, k)
    }

    predicate IsAffordable(attributes: Attributes_) { Cost(attributes) <= rare.budget }

    function Pay(attributes: Attributes_): State { var n := Cost(attributes); this.(rare := rare.(budget := if n <= rare.budget then rare.budget - n else 0)) }

    function ReopenFrom(all: seq<Formatting>, k: nat): State
      requires k <= |all|
      decreases |all| - k
    {
      if k == |all| then this.(list := all)
      else if all[k].Marker? || !IsAffordable(all[k].attributes) then this.(list := all[..k])
      else var f := all[k]; var b := Pay(f.attributes).Push(f.tag, f.name, f.attributes); b.ReopenFrom(all[k := f.(id := b.Top().id)], k + 1)
    }

    function Unlist(k: nat): State
      requires k < |list|
    { this.(list := list[..k] + list[k + 1..]) }

    // The end of a <b> or the like, also when a <p> began in it: <b>one<p>two</b>three is <b>one</b><p><b>two</b>three</p>. The standard calls it the adoption agency.
    // Again: it is an end as any other.
    function Adopt(tag: Tag, round: nat := 0): Went
      requires round <= 8
      decreases 8 - round
    {
      if round == 0 && Top().tag == tag && PlaceIn(list, Top().id, |list|).None? then Done(Pop())
      else if round == 8 then Done(this)
      else match LastOf(list, tag, |list|)
        case None => if round > 0 then Done(this) else Again(this)
        case Some(place) =>
          var f := list[place];
          var number := Locate(stack, 0, Seen, f.id);
          if !IsOpen(stack, f.id) then Done(Unlist(place))
          else if number <= 1 then Done(this)
          else var block := BlockAbove(stack, number, 0);
            if block == 0 then Done(Unlist(place).PopTo(number)) else MoveOut(f, place, number, block).Adopt(tag, round + 1)
    }

    // The block goes behind the <b>, and what is in it into another <b>.
    function MoveOut(f: Formatting, place: nat, number: uint32, block: uint32): State
      requires f.Format? && place < |list|
    {
      var from := Down(stack, block);
      if from.Bottom? then this
      else
        // Those between the two are opened again around the block, at most three of them.
        var m := Between(from.below, number, 0, Moving(this, [], place));
        var copy := m.b.ids;
        var f := if m.b.IsAffordable(f.attributes) then f else f.(attributes := [], key := []);
        var b := match PlaceIn(m.b.list, f.id, |m.b.list|)
          case Some(k) => Moving(m.b.Unlist(k), m.again, if k < m.bookmark then m.bookmark - 1 else m.bookmark)
          case None => m;
        var at := if b.bookmark > |b.b.list| then |b.b.list| else b.bookmark;
        var list := b.b.list[..at] + [f.(id := copy)] + b.b.list[at..];
        var b := b.b.Pay(f.attributes).(list := list, ids := Later(copy), stack := from.below).CloseDownTo(number);
        var home := b.Here();
        var around := PushEach(b.stack, m.again, home, 0);
        var blockAgain := On(from.e.(place := if m.again == [] then home else Inside), NoItems, around, Next_(NumberOf(around)));
        var inside := On(Open(copy, f.tag, OfHtml, f.name, f.attributes), from.items, blockAgain, Next_(NumberOf(blockAgain)));
        b.(stack := Onto(stack, block, inside))
    }

    // From the top down to the one with this number, which is closed too.
    function CloseDownTo(number: uint32): State
      decreases Height(stack)
    { if stack.On? && (Used() >= number || (Used() > 1 && stack.e.isOut)) then Close().CloseDownTo(number) else this }

    // ---------------------------------------------------------------- one token after the other

    // The text of a <script>, <title> and so on.
    function TakeRaw(text: string): (r: State)
      requires raw != NoRaw && |text| < 0x7FFF_FFF0
      ensures r.raw == NoRaw
    {
      var text := if raw.WordsOnly? then Decode(Kept(text), false) else Kept(text);
      var text := if skipsLine && text != "" && text[0] == '\n' then text[1..] else text;
      var b := if raw.PlainText? then Reopen() else this;
      (if text != "" then b.AddText(text) else b).(raw := NoRaw, skipsLine := false)
    }

    function Handle(token: Token): State {
      match token
      case Nothing => this
      case Comment(_) => (if mode == InTableText then EndTableText() else this).(skipsLine := false)
      case Characters(all) =>
        var text := if skipsLine && all != "" && all[0] == '\n' then all[1..] else all;
        var b := if skipsLine then this.(skipsLine := false) else this;
        if text == "" then b
        else if mode.Initial? || mode.BeforeHtml? || mode.BeforeHead? || mode.InHead? || mode.AfterHead? || mode.InColumnGroup? || mode.AfterBody? || mode.AfterAfterBody? then
          var blanks := if |text| < 0x7FFF_FFF0 then Blanks(text) else 0;
          if 0 < blanks as int < |text| then b.Steps(Characters(text[..blanks]), 0).Steps(Characters(text[blanks..]), 0) else b.Steps(Characters(text), 0)
        else b.Steps(Characters(text), 0)
      case Start(name, _, _) => (if skipsLine then this.(skipsLine := false) else this).Steps(token, TagOf(name))
      case End(name) => (if skipsLine then this.(skipsLine := false) else this).Steps(token, TagOf(name))
      case Doctype(_, _, _, _) => this.(skipsLine := false).Steps(token, 0)
    }

    // Many tokens end one mode, and are then for the next one. So the limit is never met: each such step closes an element or goes on to a later mode.
    function Steps(token: Token, tag: Tag, most: uint32 := 2000): State
      decreases most
    { match Step(token, tag) case Done(b) => b case Again(b) => if most == 0 then b else b.Steps(token, tag, most - 1) }

    function Step(token: Token, tag: Tag): Went {
      if mode == InTableText && !token.Characters? then EndTableText().Step_(token, tag) else Step_(token, tag)
    }

    function Step_(token: Token, tag: Tag): Went {
      var current := Adjusted();
      if || stack.Bottom? || current.space == OfHtml || mode == InTableText
         || (IsMathText(current) && (token.Characters? || (token.Start? && token.name != "mglyph" && token.name != "malignmark")))
         || (token.Start? && tag == Svg && current.space == OfMath && current.name == "annotation-xml")
         || (IsHtmlPoint(current) && (token.Start? || token.Characters?)) then ByMode(token, tag)
      else Foreign(token, tag)
    }

    function ByMode(token: Token, tag: Tag): Went {
      match mode
      case Initial => AtFirst(token)
      case BeforeHtml => InBeforeHtml(token, tag)
      case BeforeHead => InBeforeHead(token, tag)
      case InHead => Head_(token, tag)
      case AfterHead => InAfterHead(token, tag)
      case InBody => Body_(token, tag)
      case InRaw => (match token case Characters(text) => Done(AddText(text)) case End(_) => Done(Pop().To(original)) case _ => Done(this))
      case InTable => Table_(token, tag)
      case InTableText => Done(if token.Characters? then this.(waiting := waiting + WithoutZeros(token.text)) else this)
      case InCaption => Caption_(token, tag)
      case InColumnGroup => Columns(token, tag)
      case InTableBody => TableBody(token, tag)
      case InRow => Row(token, tag)
      case InCell => Cell(token, tag)
      case InSelect => Select_(token, tag)
      case InSelectInTable => SelectInTable(token, tag)
      case InTemplate => Template_(token, tag)
      case AfterBody => InAfterBody(token, tag)
      case InFrameset => Frameset_(token, tag)
      case AfterFrameset => InAfterFrameset(token, tag)
      case AfterAfterBody => InAfterAfterBody(token, tag)
      case AfterAfterFrameset => InAfterAfterFrameset(token, tag)
    }

    // ---------------------------------------------------------------- before the body

    function AtFirst(token: Token): Went {
      match token
      case Characters(text) => if IsBlank(text) then Done(this) else Again(this.(rare := rare.(isQuirky := true), mode := BeforeHtml))
      case Doctype(kind, public, system, isWrong) =>
        Done(this.(rare := rare.(isQuirky := IsOldPage(kind.GetOr(""), public.GetOr(""), system.GetOr(""), public.Some?, system.Some?, isWrong)), mode := BeforeHtml))
      case _ => Again(this.(rare := rare.(isQuirky := true), mode := BeforeHtml))
    }

    // Before the body, only the ends of these are more than nothing.
    predicate IsLost(token: Token, tag: Tag) {
      match token
      case Characters(text) => IsBlank(text)
      case Start(_, _, _) => false
      case End(_) => tag != Head && tag != Body && tag != Html && tag != Br
      case _ => true
    }

    function InBeforeHtml(token: Token, tag: Tag): Went {
      if IsLost(token, tag) then Done(this)
      else if token.Start? && tag == Html then Done(Push(Html, token.name, token.attributes).To(BeforeHead))
      else Again(Push(Html, "html", []).To(BeforeHead))
    }

    function InBeforeHead(token: Token, tag: Tag): Went {
      if IsLost(token, tag) then Done(this)
      else if token.Start? && tag == Html then Body_(token, tag)
      else if token.Start? && tag == Head then Done(WithHead(token.name, token.attributes))
      else Again(WithHead("head", []))
    }

    function WithHead(name: string, attributes: Attributes_): State { var b := Push(Head, name, attributes); b.(mode := InHead, rare := b.rare.(hasHead := true)) }

    // What belongs into the <head>, also where it does not belong.
    function HeadStart(token: Token, tag: Tag): State
      requires token.Start?
    {
      var name, attributes := token.name, token.attributes;
      if tag == Title then PushRaw(tag, name, attributes, WordsOnly(name))
      else if tag == Noframes || tag == Style then PushRaw(tag, name, attributes, RawText(name))
      else if tag == Script then PushRaw(tag, name, attributes, ScriptText)
      else if tag == Template then (var b := Push(tag, name, attributes).Mark().Filled(); b.(mode := InTemplate, rare := b.rare.(templates := b.rare.templates + [InTemplate])))
      else Void(name, attributes)
    }

    function PushRaw(tag: Tag, name: string, attributes: Attributes_, kind: Raw): State { Push(tag, name, attributes).(raw := kind, original := mode, mode := InRaw) }

    function Head_(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => if IsBlank(text) then Done(AddText(text)) else LeaveHead()
      case Start(name, attributes, _) =>
        if tag == Html then Body_(token, tag)
        else if IsForHead(tag) && (Top().tag != Noscript || tag == Basefont || tag == Bgsound || tag == Link || tag == Meta || tag == Noframes || tag == Style) then Done(HeadStart(token, tag))
        else if tag == Noscript && Top().tag != Noscript then Done(Push(tag, name, attributes))
        else if tag == Head || tag == Noscript then Done(this)
        else LeaveHead()
      case End(_) =>
        if Top().tag == Noscript then (if tag == Noscript then Done(Pop()) else if tag == Br then LeaveHead() else Done(this))
        else if tag == Head then Done(Pop().To(AfterHead))
        else if tag == Template then Done(EndTemplate())
        else if tag != Body && tag != Html && tag != Br then Done(this)
        else LeaveHead()
      case _ => Done(this)
    }

    function LeaveHead(): Went { if Top().tag == Noscript then Again(Pop()) else Again(Pop().To(AfterHead)) }

    function EndTemplate(): State {
      if !IsThere(stack, Template) then this
      else
        var b := EndImplied(0, true).PopThrough(Template).Forget();
        var b := if b.rare.templates != [] then b.(rare := b.rare.(templates := b.rare.templates[..|b.rare.templates| - 1])) else b;
        b.To(b.ModeFor(b.stack))
    }

    function InAfterHead(token: Token, tag: Tag): Went {
      if token.Characters? && IsBlank(token.text) then Done(AddText(token.text))
      else if token.End? && tag == Template then Done(EndTemplate())
      else if IsLost(token, tag) || tag == Head then Done(this)
      else if token.Start? && tag == Html then Body_(token, tag)
      else if token.Start? && tag == Body then Done(Push(tag, token.name, token.attributes).Filled().To(InBody))
      else if token.Start? && tag == Frameset then Done(Push(tag, token.name, token.attributes).To(InFrameset))
      else if token.Start? && IsForHead(tag) then (var b := this.(rare := rare.(isLate := true)).HeadStart(token, tag); Done(b.(rare := b.rare.(isLate := false))))
      else Again(Push(Body, "body", []).To(InBody))
    }

    // ---------------------------------------------------------------- the body

    function Body_(token: Token, tag: Tag): Went {
      match token
      case Characters(all) =>
        var text := WithoutZeros(all);
        if text == "" then Done(this) else var b := Reopen().AddText(text); Done(if b.rare.isFramesetFine && !IsBlank(text) then b.Filled() else b)
      case Start(name, attributes, isClosed) => Done(BodyStart(name, attributes, isClosed, tag, token))
      case End(name) => if tag == Body || tag == Html then EndBody(tag) else Done(BodyEnd(name, tag))
      case _ => Done(this)
    }

    function EndBody(tag: Tag): Went { if !Sees(Body) then Done(this) else if tag == Html then Again(To(AfterBody)) else Done(To(AfterBody)) }

    function BodyStart(name: string, attributes: Attributes_, isClosed: bool, tag: Tag, token: Token): State
      requires token.Start?
    {
      if IsBlock(tag) || tag == P then PushBlock(tag, name, attributes)
      else if tag == Li then Filled().CloseItem(Li, Li).PushBlock(tag, name, attributes)
      else if tag == Dd || tag == Dt then Filled().CloseItem(Dd, Dt).PushBlock(tag, name, attributes)
      else if tag == A then EndLink().Reopen().Push(tag, name, attributes).Remember()
      else if tag == Nobr then
        var b := Reopen();
        (if b.Sees(Nobr) then b.Adopt(Nobr).b.Reopen() else b).Push(tag, name, attributes).Remember()
      else if IsFormatting(tag) then Reopen().Push(tag, name, attributes).Remember()
      else if tag == Area || tag == Br || tag == Embed || tag == Img || tag == Keygen || tag == Wbr then Reopen().Void(name, attributes).Filled()
      else if IsHeading(tag) then
        var b := CloseP();
        (if IsHeading(b.Top().tag) then b.Pop() else b).Push(tag, name, attributes)
      else if tag == Table then (if rare.isQuirky then this else CloseP()).Push(tag, name, attributes).Filled().To(InTable)
      else if IsForHead(tag) then HeadStart(token, tag)
      else if tag == Pre || tag == Listing then PushBlock(tag, name, attributes).Filled().(skipsLine := true)
      else if tag == Html then (if IsThere(stack, Template) then this else this.(stack := Changed(stack, 1, (e: Open) => e.(attributes := Added(e.attributes, attributes)))))
      else if tag == Body then
        if IsSecond(Body) && !IsThere(stack, Template) then Filled().(stack := Changed(stack, 2, (e: Open) => e.(attributes := Added(e.attributes, attributes)))) else this
      else if tag == Frameset then (if IsSecond(Body) && rare.isFramesetFine then this.(stack := Down(stack, 1)).Push(tag, name, attributes).To(InFrameset) else this)
      else if tag == Form then
        var isInTemplate := IsThere(stack, Template);
        if rare.form != 0 && !isInTemplate then this else var b := PushBlock(tag, name, attributes); if isInTemplate then b else b.(rare := b.rare.(form := b.Top().id))
      else if tag == Plaintext then PushBlock(tag, name, attributes).(raw := PlainText)
      else if tag == Button then EndOf(Button).Reopen().Push(tag, name, attributes).Filled()
      else if tag == Applet || tag == Marquee || tag == Object then Reopen().Push(tag, name, attributes).Mark().Filled()
      else if tag == Input then var b := Reopen().Void(name, attributes); if IsHiddenInput(attributes) then b else b.Filled()
      else if tag == Param || tag == SourceTag || tag == Track then Void(name, attributes)
      else if tag == Hr then CloseP().Void(name, attributes).Filled()
      else if tag == Image then Reopen().Void("img", attributes).Filled()
      else if tag == Textarea then PushRaw(tag, name, attributes, WordsOnly(name)).Filled().(skipsLine := true)
      else if tag == Xmp then CloseP().Reopen().Filled().PushRaw(tag, name, attributes, RawText(name))
      else if tag == Iframe then Filled().PushRaw(tag, name, attributes, RawText(name))
      else if tag == Noembed then PushRaw(tag, name, attributes, RawText(name))
      else if tag == Select then
        Reopen().Push(tag, name, attributes).Filled().To(if mode == InTable || mode == InCaption || mode == InTableBody || mode == InRow || mode == InCell then InSelectInTable else InSelect)
      else if tag == OptionTag || tag == Optgroup then PopWhen(OptionTag).Reopen().Push(tag, name, attributes)
      else if tag == Rb || tag == Rtc || tag == Rp || tag == Rt then
        (if Sees(Ruby) then EndImplied(if tag == Rp || tag == Rt then Rtc else 0) else this).Push(tag, name, attributes)
      else if tag == Math || tag == Svg then Reopen().PushForeign(name, attributes, if tag == Svg then OfSvg else OfMath, isClosed)
      else if IsPart(tag) || IsCell(tag) || tag == Frame || tag == Head || tag == Tr then this
      else Reopen().Push(tag, name, attributes)
    }

    function PopWhen(tag: Tag): State { if Top().tag == tag then Pop() else this }

    // <body> in <html>, and not the parts of another page.
    predicate IsSecond(tag: Tag) { Used() > 1 && var second := Down(stack, 2); second.On? && second.e.tag == tag }

    // Another <a> ends the one before.
    function EndLink(): State {
      match LastOf(list, A, |list|)
      case None => this
      case Some(k) =>
        var id := list[k].id;
        var b := Adopt(A).b;
        var b := match PlaceIn(b.list, id, |b.list|) case Some(left) => b.Unlist(left) case None => b;
        var number := WithId(b.stack, id);
        if number > 0 then b.TakeOut(number) else b
    }

    // A <li> ends the one before it.
    function CloseItem(one: Tag, other: Tag): State { var tag := ItemAbove(stack, one, other); if tag == 0 then this else EndImplied(tag).PopThrough(tag) }

    function BodyEnd(name: string, tag: Tag): State {
      if IsBlock(tag) || tag == Button || tag == Listing || tag == Pre || tag == Dd || tag == Dt then EndOf(tag, Seen, tag)
      else if tag == P then (if Sees(P, OfButton) then this else Push(P, "p", [])).CloseP()
      else if tag == Li then EndOf(Li, OfList, Li)
      else if IsFormatting(tag) then (match Adopt(tag) case Done(b) => b case Again(b) => b.EndNamed(name, tag))
      else if IsHeading(tag) then var number := HeadingAt(stack); if number > 0 then EndImplied().PopTo(number) else this
      else if tag == Form then EndForm()
      else if tag == Applet || tag == Marquee || tag == Object then (if Sees(tag) then EndOf(tag).Forget() else this)
      else if tag == Br then Reopen().Void("br", []).Filled()
      else if tag == Template then EndTemplate()
      else EndNamed(name, tag)
    }

    function EndForm(): State {
      if IsThere(stack, Template) then EndOf(Form)
      else
        var b := this.(rare := rare.(form := 0));
        var number := if rare.form == 0 then 0 else Locate(stack, 0, Seen, rare.form);
        if number == 0 then b else var b := b.EndImplied(); if number <= b.Used() then b.TakeOut(number) else b
    }

    function EndNamed(name: string, tag: Tag): State {
      var number := NamedAt(stack, name, tag);
      if number == 0 then this else EndImplied(if IsImplied(tag) then tag else 0).PopTo(number)
    }

    // ---------------------------------------------------------------- tables

    function Table_(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => if IsTableTag(Top().tag) || Top().tag == Template then Done(this.(waiting := WithoutZeros(text), original := mode, mode := InTableText)) else Fostered(token, tag)
      case Start(name, attributes, _) =>
        if tag == Caption then Done(ClearTo(Table).Mark().PushTo(InCaption, tag, name, attributes))
        else if tag == Colgroup then Done(ClearTo(Table).PushTo(InColumnGroup, tag, name, attributes))
        else if tag == Col then Again(ClearTo(Table).PushTo(InColumnGroup, Colgroup, "colgroup", []))
        else if tag == Tbody || tag == Tfoot || tag == Thead then Done(ClearTo(Table).PushTo(InTableBody, tag, name, attributes))
        else if IsCell(tag) || tag == Tr then Again(ClearTo(Table).PushTo(InTableBody, Tbody, "tbody", []))
        else if tag == Table then (if Sees(Table, OfTable) then Again(PopThrough(Table).Reset()) else Done(this))
        else if tag == Style || tag == Script || tag == Template then Done(HeadStart(token, tag))
        else if tag == Input && IsHiddenInput(attributes) then Done(Void(name, attributes))
        else if tag == Form then
          if rare.form == 0 && !IsThere(stack, Template) then var b := Push(tag, name, attributes); Done(b.(rare := b.rare.(form := b.Top().id)).Pop()) else Done(this)
        else Fostered(token, tag)
      case End(_) =>
        if tag == Table then Done(if Sees(Table, OfTable) then PopThrough(Table).Reset() else this)
        else if IsPart(tag) || IsCell(tag) || tag == Body || tag == Html || tag == Tr then Done(this)
        else if tag == Template then Done(EndTemplate())
        else Fostered(token, tag)
      case _ => Done(this)
    }

    // As in the body, but before the table.
    function Fostered(token: Token, tag: Tag): Went {
      match this.(isFostering := true).Body_(token, tag)
      case Done(b) => Done(b.(isFostering := false))
      case Again(b) => Again(b.(isFostering := false))
    }

    // What waited: space stays where it is, and anything else goes before the table.
    function EndTableText(): State {
      var b := this.(waiting := "", mode := original);
      if waiting == "" then b
      else if IsBlank(waiting) then b.AddText(waiting)
      else b.(isFostering := true).Reopen().AddText(waiting).Filled().(isFostering := false)
    }

    // Closes what is above the table, or the row, or the part of the table.
    function ClearTo(one: Tag, two: Tag := 0, three: Tag := 0): State
      decreases Height(stack)
    {
      if Used() <= 1 then this
      else
        var tag := stack.e.tag;
        if tag != 0 && (tag == one || tag == two || tag == three || tag == Template || tag == Html) then this else Pop().ClearTo(one, two, three)
    }

    // The mode that fits what is open.
    function Reset(): State { To(ModeFor(stack)) }

    function Caption_(token: Token, tag: Tag): Went {
      if (token.End? && (tag == Caption || tag == Table)) || (token.Start? && (IsPart(tag) || IsCell(tag) || tag == Tr)) then
        if !Sees(Caption, OfTable) then Done(this)
        else
          var b := EndImplied().PopThrough(Caption).Forget(InTable);
          if token.End? && tag == Caption then Done(b) else Again(b)
      else if token.End? && (IsPart(tag) || IsCell(tag) || tag == Body || tag == Html || tag == Tr) then Done(this)
      else Body_(token, tag)
    }

    function Columns(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => if IsBlank(text) then Done(AddText(text)) else if Top().tag != Colgroup then Done(AddBlanks(text)) else LeaveColumns()
      case Start(name, attributes, _) =>
        if tag == Html then Body_(token, tag)
        else if tag == Col then Done(Void(name, attributes))
        else if tag == Template then Done(HeadStart(token, tag))
        else LeaveColumns()
      case End(_) =>
        if tag == Colgroup then Done(if Top().tag == Colgroup then Pop().To(InTable) else this)
        else if tag == Col then Done(this)
        else if tag == Template then Done(EndTemplate())
        else LeaveColumns()
      case _ => Done(this)
    }

    function LeaveColumns(): Went { if Top().tag != Colgroup then Done(this) else Again(Pop().To(InTable)) }

    function TableBody(token: Token, tag: Tag): Went {
      if token.Start? && tag == Tr then Done(ClearTo(Tbody, Tfoot, Thead).PushTo(InRow, tag, token.name, token.attributes))
      else if token.Start? && IsCell(tag) then Again(ClearTo(Tbody, Tfoot, Thead).PushTo(InRow, Tr, "tr", []))
      else if token.End? && (tag == Tbody || tag == Tfoot || tag == Thead) then
        Done(if Sees(tag, OfTable) then ClearTo(Tbody, Tfoot, Thead).Pop().To(InTable) else this)
      else if (token.Start? && IsPart(tag)) || (token.End? && tag == Table) then
        if Sees(Tbody, OfTable) || Sees(Thead, OfTable) || Sees(Tfoot, OfTable) then Again(ClearTo(Tbody, Tfoot, Thead).Pop().To(InTable)) else Done(this)
      else if token.End? && (tag == Body || tag == Caption || tag == Col || tag == Colgroup || tag == Html || IsCell(tag) || tag == Tr) then Done(this)
      else Table_(token, tag)
    }

    function Row(token: Token, tag: Tag): Went {
      if token.Start? && IsCell(tag) then Done(ClearTo(Tr).PushTo(InCell, tag, token.name, token.attributes, true))
      else if (token.Start? && (IsPart(tag) || tag == Tr)) || (token.End? && IsTableTag(tag)) then
        if (token.End? && tag != Table && tag != Tr && !Sees(tag, OfTable)) || !Sees(Tr, OfTable) then Done(this)
        else
          var b := ClearTo(Tr).Pop().To(InTableBody);
          if token.End? && tag == Tr then Done(b) else Again(b)
      else if token.End? && (tag == Body || tag == Caption || tag == Col || tag == Colgroup || tag == Html || IsCell(tag)) then Done(this)
      else Table_(token, tag)
    }

    function Cell(token: Token, tag: Tag): Went {
      if token.End? && IsCell(tag) then Done(if Sees(tag, OfTable) then EndImplied().PopThrough(tag).Forget(InRow) else this)
      else if (token.Start? && (IsPart(tag) || IsCell(tag) || tag == Tr)) || (token.End? && IsTableTag(tag)) then
        var td, th := Locate(stack, Td, OfTable, 0), Locate(stack, Th, OfTable, 0);
        if (token.End? && !Sees(tag, OfTable)) || (td == 0 && th == 0) then Done(this) else Again(EndImplied().PopThrough(if td > th then Td else Th).Forget(InRow))
      else if token.End? && (tag == Body || tag == Caption || tag == Col || tag == Colgroup || tag == Html) then Done(this)
      else Body_(token, tag)
    }

    // ---------------------------------------------------------------- <select>, <template>

    // As it was until 2025: only options are in it. Browsers begin to allow more.
    function Select_(token: Token, tag: Tag): Went {
      match token
      case Characters(all) => var text := WithoutZeros(all); Done(if text != "" then AddText(text) else this)
      case Start(name, attributes, _) =>
        if tag == Html then Body_(token, tag)
        else if tag == OptionTag then Done(PopWhen(OptionTag).Push(tag, name, attributes))
        else if tag == Optgroup then Done(PopWhen(OptionTag).PopWhen(Optgroup).Push(tag, name, attributes))
        else if tag == Hr then Done(PopWhen(OptionTag).PopWhen(Optgroup).Void(name, attributes))
        else if tag == Select then Done(EndSelect())
        else if tag == Input || tag == Keygen || tag == Textarea then (if Sees(Select, OfSelect) then Again(EndSelect()) else Done(this))
        else if tag == Script || tag == Template then Done(HeadStart(token, tag))
        else Done(this)
      case End(_) =>
        if tag == Optgroup then Done((if Used() > 1 && stack.below.On? && stack.below.e.tag == Optgroup then PopWhen(OptionTag) else this).PopWhen(Optgroup))
        else if tag == OptionTag then Done(PopWhen(OptionTag))
        else if tag == Select then Done(EndSelect())
        else if tag == Template then Done(EndTemplate())
        else Done(this)
      case _ => Done(this)
    }

    function EndSelect(): State { if Sees(Select, OfSelect) then PopThrough(Select).Reset() else this }

    function SelectInTable(token: Token, tag: Tag): Went {
      if (token.Start? || token.End?) && (tag == Caption || IsTableTag(tag) || IsCell(tag)) then
        if token.End? && !Sees(tag, OfTable) then Done(this) else Again(PopThrough(Select).Reset())
      else Select_(token, tag)
    }

    function Template_(token: Token, tag: Tag): Went {
      match token
      case Start(_, _, _) =>
        if IsForHead(tag) then Done(HeadStart(token, tag))
        else
          var next := if tag == Col then InColumnGroup else if IsPart(tag) then InTable else if tag == Tr then InTableBody else if IsCell(tag) then InRow else InBody;
          Again(this.(mode := next, rare := rare.(templates := if rare.templates == [] then [] else rare.templates[|rare.templates| - 1 := next])))
      case End(_) => Done(if tag == Template then EndTemplate() else this)
      case _ => Body_(token, tag)
    }

    function ModeFor(st: Stack): Mode {
      if st.Bottom? then InBody
      else
        var isLast := st.number == 1;
        var e := if isLast && rare.context.Some? then rare.context.value else st.e;
        var tag := e.tag;
        if e.isOut then ModeFor(st.below)
        else if tag == Select then (if !isLast && IsInTable(st.below) then InSelectInTable else InSelect)
        else if IsCell(tag) && !isLast then InCell
        else if tag == Tr then InRow
        else if tag == Tbody || tag == Thead || tag == Tfoot then InTableBody
        else if tag == Caption then InCaption
        else if tag == Colgroup then InColumnGroup
        else if tag == Table then InTable
        else if tag == Template then (if rare.templates == [] then InTemplate else rare.templates[|rare.templates| - 1])
        else if tag == Head && !isLast then InHead
        else if tag == Body then InBody
        else if tag == Frameset then InFrameset
        else if tag == Html then (if rare.hasHead then AfterHead else BeforeHead)
        else ModeFor(st.below)
    }

    // ---------------------------------------------------------------- after the body, and pages with frames

    function InAfterBody(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => if IsBlank(text) then Body_(token, tag) else Again(To(InBody))
      case Start(_, _, _) => if tag == Html then Body_(token, tag) else Again(To(InBody))
      case End(_) => if tag != Html then Again(To(InBody)) else Done(if rare.context.None? then To(AfterAfterBody) else this)
      case _ => Done(this)
    }

    function InAfterAfterBody(token: Token, tag: Tag): Went {
      if token.Doctype? then Done(this)
      else if (token.Characters? && IsBlank(token.text)) || (token.Start? && tag == Html) then Body_(token, tag)
      else Again(To(InBody))
    }

    // Only spaces are a text there.
    function AddBlanks(text: string): State { var blanks := Without(text, IsSpace); if blanks != "" then AddText(blanks) else this }

    function Frameset_(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => Done(AddBlanks(text))
      case Start(name, attributes, _) =>
        if tag == Html then Body_(token, tag)
        else if tag == Frameset then Done(Push(tag, name, attributes))
        else if tag == Frame then Done(Void(name, attributes))
        else if tag == Noframes then Done(HeadStart(token, tag))
        else Done(this)
      case End(_) =>
        if tag != Frameset || Used() <= 1 then Done(this) else var b := Pop(); Done(if rare.context.None? && b.Top().tag != Frameset then b.To(AfterFrameset) else b)
      case _ => Done(this)
    }

    function InAfterFrameset(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => Done(AddBlanks(text))
      case Start(_, _, _) => if tag == Html then Body_(token, tag) else if tag == Noframes then Done(HeadStart(token, tag)) else Done(this)
      case End(_) => Done(if tag == Html then To(AfterAfterFrameset) else this)
      case _ => Done(this)
    }

    function InAfterAfterFrameset(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => var blanks := Without(text, IsSpace); if blanks != "" then Body_(Characters(blanks), 0) else Done(this)
      case Start(_, _, _) => if tag == Html then Body_(token, tag) else if tag == Noframes then Done(HeadStart(token, tag)) else Done(this)
      case _ => Done(this)
    }

    // ---------------------------------------------------------------- SVG and MathML

    function PushForeign(name: string, attributes: Attributes_, space: Space, isClosed: bool): State {
      var b := if space == OfSvg && rare.svgNames == map[] then this.(rare := rare.(svgNames := SvgNames(), svgAttributes := SvgAttributes())) else this;
      var known := if space == OfSvg && name in b.rare.svgNames then b.rare.svgNames[name] else name;
      var all := if space == OfSvg then Renamed(attributes, b.rare.svgAttributes)
                 else if Toml.PlaceOf(attributes, "definitionurl").Some? then Renamed(attributes, map["definitionurl" := "definitionURL"]) else attributes;
      if isClosed then b.Void(known, all) else b.Push(0, known, all, space)
    }

    function Foreign(token: Token, tag: Tag): Went {
      match token
      case Characters(text) => var b := AddText(Kept(text)); Done(if b.rare.isFramesetFine && !IsBlank(WithoutZeros(text)) then b.Filled() else b)
      case Start(name, attributes, isClosed) => if IsOnlyHtml(tag, attributes) then LeaveForeign().ByMode(token, tag) else Done(PushForeign(name, attributes, Adjusted().space, isClosed))
      case End(name) =>
        if tag == Br || tag == P then LeaveForeign().ByMode(token, tag)
        else var number := ForeignAt(stack, name); if number == 0 then Done(this) else if number == 1 then ByMode(token, tag) else Done(PopTo(number))
      case _ => Done(this)
    }

    function LeaveForeign(): State
      decreases Height(stack)
    { if Used() > 1 && stack.e.space != OfHtml && !IsMathText(stack.e) && !IsHtmlPoint(stack.e) then Pop().LeaveForeign() else this }

    // ---------------------------------------------------------------- the end

    // A page has a <head> and a <body>, and all templates end with it.
    function Ended(most: uint32): State
      decreases most
    {
      if most == 0 then this
      else if mode == InRaw then Pop().To(original).Ended(most - 1)
      else if mode == Initial || mode == BeforeHtml then Push(Html, "html", []).To(BeforeHead).Ended(most - 1)
      else if mode == BeforeHead then WithHead("head", []).Ended(most - 1)
      else if rare.templates != [] then (if IsThere(stack, Template) then EndTemplate().Ended(most - 1) else this)
      else if mode == InHead then Pop().To(if Top().tag == Noscript then InHead else AfterHead).Ended(most - 1)
      else if mode == AfterHead then Push(Body, "body", []).To(InBody).Ended(most - 1)
      else this
    }

    function Finish(): seq<Xml> {
      var b := (if mode == InTableText then EndTableText() else this).Ended(2000).PopTo(2);
      if b.stack.Bottom? then []
      else
        var root := b.stack.e;
        var children := Sequence(b.stack.items) + root.after;
        if rare.context.Some? then children
        else if b.rare.late != [] && children != [] && children[0].Element? && children[0].name == "head" then
          [X.Element("html", root.attributes, [children[0].(children := children[0].children + b.rare.late)] + children[1..])]
        else [X.Element("html", root.attributes, children)]
    }
  }

  function Between(st: Stack, number: uint32, round: nat, m: Moving): Moving {
    if st.Bottom? || st.number <= number then m
    else if st.e.isOut then Between(st.below, number, round, m)
    else match PlaceIn(m.b.list, st.e.id, |m.b.list|)
      case None => Between(st.below, number, round + 1, m)
      case Some(k) =>
        if round >= 3 then Between(st.below, number, round + 1, Moving(m.b.Unlist(k), m.again, if k < m.bookmark then m.bookmark - 1 else m.bookmark))
        else
          var f := m.b.list[k];
          var f := if f.Marker? then f else if m.b.IsAffordable(f.attributes) then f.(id := m.b.ids) else f.(id := m.b.ids, attributes := [], key := []);
          var e := Open(m.b.ids, st.e.tag, st.e.space, st.e.name, if f.Marker? then [] else f.attributes);
          var b := m.b.Pay(e.attributes).(list := m.b.list[k := f], ids := m.b.Later(e.id));
          Between(st.below, number, round + 1, Moving(b, [e] + m.again, if m.again == [] then k + 1 else m.bookmark))
  }

  // On the stack one after the other, the first one at its place.
  function PushEach(st: Stack, all: seq<Open>, home: Place, k: nat): Stack
    requires k <= |all|
    decreases |all| - k
  { if k == |all| then st else PushEach(On(all[k].(place := if k == 0 then home else Inside), NoItems, st, Next_(NumberOf(st))), all, home, k + 1) }
}
