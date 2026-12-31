// Plus.Dom: HTML as browsers read it, however wrong it is, as a tree in which CSS selectors find things.
//
//   var page := Dom.Parse(html);
//   var title :- Dom.First(page, "h1");
//   var prices :- Dom.Find(page, "table.prices tr > td:last-child");
module Plus.Dom {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened Selectors
  import X = Xml
  import Tree = HtmlTree
  import Toml
  import Names = HtmlNames
  import W = HtmlWrite
  import Plain = Text

  type Xml = X.Xml
  type Selector = Selectors.Selector

  // A whole page: its <html> element, which has a <head> and a <body> whether they are written or not. Any text is a page, so nothing can fail.
  opaque function Parse(text: string): (page: Xml)
    ensures page.Element?
  { var items := Tree.Read(Cut(text), None); if items != [] && items[0].Element? then items[0] else X.Element("html") }

  // A part of a page, as it is read inside of an element with this name: "<td>1</td>" needs "tr".
  opaque function Fragment(text: string, inside: string := "div"): seq<Xml>
  { var name := Plain.ToLowerAscii(inside); Tree.Read(Cut(text), Some(Tree.Open(0, Names.TagOf(name), Tree.OfHtml, name, []))) }

  // No page has 2^31 characters; of one that had, this is the first part.
  function Cut(text: string): Toml.Source { if |text| < 0x7FFF_FFF0 then text else text[..0x7FFF_FFEF] }

  // ---------------------------------------------------------------- finding

  // All elements that the selector describes, x itself too, in the order of the page. x is the root here, whatever it was taken from: "ul li" needs the <ul> in x. Failure: the selector is wrong, "the selector "a >" has something else than ...".
  opaque function Find(x: Xml, selector: string): (r: Result<seq<Xml>, string>)
    ensures r.Success? ==> forall found <- r.value :: found.Element?
  { var steps :- Selectors.Read(selector); Success(FindAll(x, steps)) }

  // The first one. Failure also when there is none.
  opaque function First(x: Xml, selector: string): (r: Result<Xml, string>)
    ensures r.Success? ==> r.value.Element?
  {
    var steps :- Selectors.Read(selector);
    FoundAreElements(steps, [x], None, 0);
    match SearchOne(steps, x) case Some(found) => Success(found) case None => Failure("nothing is like \"" + Plain.Printable(selector) + "\"")
  }

  // A selector for many pages.
  opaque function Select(selector: string): Result<Selector, string> { Selectors.Read(selector) }

  opaque function FirstOf(x: Xml, selector: Selector): (r: Option<Xml>)
    ensures r.Some? ==> r.value.Element?
  { FoundAreElements(selector, [x], None, 0); SearchOne(selector, x) }

  opaque function FindAll(x: Xml, selector: Selector): (r: seq<Xml>)
    ensures forall found <- r :: found.Element?
  { FoundAreElements(selector, [x], None, 0); Search(selector, x) }

  lemma FoundAreElements(steps: Selector, items: seq<Xml>, above: Option<Spot>, i: nat)
    requires i <= |items| && (above.Some? ==> IsSpot(above.value))
    ensures forall found <- Found(steps, items, above, i) :: found.Element?
    decreases items, |items| - i
  {
    if i < |items| {
      FoundAreElements(steps, items, above, i + 1);
      if items[i].Element? { FoundAreElements(steps, items[i].children, Some(Spot(items, i, above)), 0); }
    }
  }

  // ---------------------------------------------------------------- writing

  // As a browser writes what it has read. For pages of your own or those you trust: a <script> stays one. For all others there is Plus.SafeHtml.
  opaque function ToHtml(x: Xml): string { W.Written(x) }

  opaque function ToHtmlAll(items: seq<Xml>): string { W.WriteAll(items) }

  // ---------------------------------------------------------------- reading

  // What a person sees of a text so far. `lines`: line ends before the next word, `gap`: a space or tabs.
  datatype Shown = Shown(text: string, lines: nat, gap: string)

  // The words as a browser shows them: spaces are one, paragraphs and blocks have lines of their own, cells have tabs between them, and scripts, styles, what is hidden and what is only for browsers that cannot show a video are left out.
  opaque function TextOf(x: Xml): string { Show(x, false, Shown("", 0, "")).text }

  opaque function TextOfAll(items: seq<Xml>): string { ShowAll(items, false, Shown("", 0, ""), |items|).text }

  // The first n of them.
  function ShowAll(items: seq<Xml>, isPre: bool, so: Shown, n: nat): Shown
    requires n <= |items|
    decreases items, n
  { if n == 0 then so else Show(items[n - 1], isPre, ShowAll(items, isPre, so, n - 1)) }
  by method {
    var now := so;
    for k := 0 to n
      invariant now == if k == 0 then so else Show(items[k - 1], isPre, ShowAll(items, isPre, so, k - 1))
    {
      assert now == ShowAll(items, isPre, so, k);
      now := Show(items[k], isPre, now);
    }
    return now;
  }

  function Show(x: Xml, isPre: bool, so: Shown): Shown
    decreases x
  {
    match x
    case Text(t) => if isPre then (if t == "" then so else Shown(Before(so) + t, 0, "")) else if |t| >= 0x8000_0000 then so.(text := so.text + t) else ShowWords(t, 0, so)
    case Element(name, _, children) =>
      var tag := Names.TagOf(name);
      if IsHidden(tag) || x.Attribute("hidden").Some? then so
      else if tag == Names.Br then so.(lines := so.lines + 1, gap := "")
      else if tag == Names.Td || tag == Names.Th then
        // A cell for itself: the paragraphs in it have no empty line before the first one.
        var inside := ShowAll(children, false, Shown("", 0, ""), |children|).text;
        if inside == "" then so.(gap := so.gap + "\t") else Shown(Before(so) + inside, 0, "\t")
      else
        var lines := if tag == Names.P then 2 else if IsBlock(tag) then 1 else 0;
        var after := ShowAll(children, isPre || tag == Names.Pre || tag == Names.Textarea || tag == Names.Listing, Apart(so, lines), |children|);
        Apart(after, lines)
  }

  // At least so many line ends.
  function Apart(so: Shown, lines: nat): Shown { if lines == 0 then so else Shown(so.text, if so.lines < lines then lines else so.lines, "") }

  // After a line end there are only the tabs of empty cells, and before the first word no space.
  function Before(so: Shown): string { if so.text == "" then (if so.gap == " " then "" else so.gap) else if so.lines > 0 then so.text + Plain.Repeat('\n', so.lines) + so.gap else so.text + so.gap }

  function ShowWords(t: string, i: uint32, so: Shown): Shown
    requires i as int <= |t| < 0x8000_0000
    decreases |t| - i as int
  {
    if i as int == |t| then so
    else
      var start := SkipSpaces(t, i);
      var next := if start > i && so.gap == "" && so.lines == 0 then so.(gap := " ") else so;
      if start as int == |t| then next
      else var end := WordEnd(t, start + 1); ShowWords(t, end, Shown(Before(next) + t[start..end], 0, ""))
  }

  function SkipSpaces(t: string, i: uint32): (r: uint32)
    requires i as int <= |t| < 0x8000_0000
    ensures i <= r && r as int <= |t|
    decreases |t| - i as int
  { if i < |t| as uint32 && Selectors.IsSpace(t[i]) then SkipSpaces(t, i + 1) else i }

  function WordEnd(t: string, i: uint32): (r: uint32)
    requires i as int <= |t| < 0x8000_0000
    ensures i <= r && r as int <= |t|
    decreases |t| - i as int
  { if i < |t| as uint32 && !Selectors.IsSpace(t[i]) then WordEnd(t, i + 1) else i }

  predicate IsHidden(t: Names.Tag) {
    || t == Names.Script || t == Names.Style || t == Names.Template || t == Names.Head || t == Names.Title || t == Names.Noembed || t == Names.Noframes || t == Names.Param || t == Names.Rp || t == Names.Link
    || t == Names.Meta || t == Names.Iframe || t == Names.Datalist || t == Names.Noscript || t == Names.Audio || t == Names.Video || t == Names.Canvas || t == Names.Object
  }

  predicate IsBlock(t: Names.Tag) {
    || Tree.IsBlock(t) || Tree.IsHeading(t) || Tree.IsTableTag(t) || t == Names.Html || t == Names.Body || t == Names.Li || t == Names.Dt || t == Names.Dd || t == Names.Pre || t == Names.Listing || t == Names.Form || t == Names.Hr
    || t == Names.Caption || t == Names.Legend || t == Names.OptionTag
  }

  // The cells of a table, row by row, as TextOf shows them. Tables in cells are a part of the text of the cell.
  opaque function Rows(table: Xml): seq<seq<string>> { if table.Text? then [] else RowsIn(table.children, true, 0, []) }

  function RowsIn(items: seq<Xml>, isTable: bool, i: nat, done: seq<seq<string>>): seq<seq<string>>
    requires i <= |items|
    decreases items, |items| - i
  {
    if i == |items| then done
    else if items[i].Text? then RowsIn(items, isTable, i + 1, done)
    else
      var tag := Names.TagOf(items[i].name);
      if tag == Names.Tr then RowsIn(items, isTable, i + 1, done + [CellsIn(items[i].children, 0, [])])
      else if isTable && (tag == Names.Tbody || tag == Names.Thead || tag == Names.Tfoot) then RowsIn(items, isTable, i + 1, RowsIn(items[i].children, false, 0, done))
      else RowsIn(items, isTable, i + 1, done)
  }
  by method {
    var rows := done;
    for k := i to |items|
      invariant RowsIn(items, isTable, i, done) == RowsIn(items, isTable, k, rows)
    {
      if items[k].Element? {
        var tag := Names.TagOf(items[k].name);
        if tag == Names.Tr { var cells := CellsIn(items[k].children, 0, []); rows := rows + [cells]; }
        else if isTable && (tag == Names.Tbody || tag == Names.Thead || tag == Names.Tfoot) { rows := RowsIn(items[k].children, false, 0, rows); }
      }
    }
    return rows;
  }

  function CellsIn(items: seq<Xml>, i: nat, done: seq<string>): seq<string>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then done
    else if items[i].Element? && (var tag := Names.TagOf(items[i].name); tag == Names.Td || tag == Names.Th) then CellsIn(items, i + 1, done + [TextOfAll(items[i].children)])
    else CellsIn(items, i + 1, done)
  }
}
