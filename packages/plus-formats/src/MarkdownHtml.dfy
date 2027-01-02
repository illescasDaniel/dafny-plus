// HTML for a page. The lemma Safe says why no text can do harm in it.
module Plus.MarkdownHtml {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened Marks = MarkdownText
  import X = Xml
  import Toml
  import Url
  import Format
  import Plain = Text

  type Xml = X.Xml

  // Elements in each other: less than Plus.Xml reads, as the lemma puts one around them.
  const MaxDepth: nat := 499

  predicate IsName(name: string) { name in Names }

  const Names := ["p", "h1", "h2", "h3", "h4", "h5", "h6", "pre", "code", "blockquote", "ul", "ol", "li", "table", "thead", "tbody", "tr", "th", "td", "hr", "br", "em", "strong", "del", "a", "img"]

  predicate IsAttribute(attribute: (string, string)) {
    var (name, value) := attribute;
    match name
    case "href" => IsSafeUrl(value)
    case "src" => IsSafeUrl(value)
    case "title" => true
    case "alt" => true
    case "class" => "language-" <= value && forall c <- value :: !IsSpace(c)    // one class, and none of the page
    case "start" => value != "" && forall c <- value :: IsDigit(c)
    case "align" => value in ["left", "center", "right"]
    case _ => false
  }

  // Nothing that runs, and nothing that loads from anywhere but http and https.
  ghost predicate IsSafe(x: Xml) {
    x.Text? || (IsName(x.name) && (forall k | 0 <= k < |x.attributes| :: IsAttribute(x.attributes[k])) && forall k | 0 <= k < |x.children| :: IsSafe(x.children[k]))
  }

  // ---------------------------------------------------------------- addresses

  // Only characters that an address has, so none that a browser skips as in "java\nscript:", and no scheme but these.
  predicate IsSafeUrl(url: string) { AreUrlChars(url, 0) && HasSafeScheme(url, 0) }

  predicate AreUrlChars(url: string, i: nat)
    decreases |url| - i
  { i >= |url| || (Url.IsUrlCharacter(url[i]) && AreUrlChars(url, i + 1)) }
  by method {
    var n := Size(url);
    if i >= |url| { return true; }
    var k := i as uint32;
    while k < n
      invariant i <= k as int <= |url| && AreUrlChars(url, i) == AreUrlChars(url, k as nat)
    {
      if !Url.IsUrlCharacter(url[k]) { return false; }
      k := k + 1;
    }
    return true;
  }

  // A scheme is a letter, then letters, digits, + - and ., then a colon. Without one, a browser stays with that of the page: /notes and //example.com.
  predicate HasSafeScheme(url: string, i: nat)
    decreases |url| - i
  {
    if i < |url| && (IsLetter(url[i]) || (i > 0 && (IsDigit(url[i]) || url[i] == '+' || url[i] == '-' || url[i] == '.'))) then HasSafeScheme(url, i + 1)
    else i == 0 || i >= |url| || url[i] != ':' || Plain.ToLowerAscii(url[..i]) in ["http", "https", "mailto", "tel"]
  }

  // With %20 for a space and the like. What is escaped already stays.
  function Encoded(url: string, i: nat := 0, start: nat := 0, done: string := "", host: nat := 0): string
    requires start <= i <= |url|
    decreases |url| - i
  {
    if i == 0 && start == 0 && IsKeptWhole(url) then url
    else if i == |url| then (if start == 0 then url else done + url[start..])
    else if IsKept(url, i, host) then Encoded(url, i + 1, start, done, host)
    else Encoded(url, i + 1, i + 1, done + url[start..i] + Url.PercentEncode([url[i]]), host)
  }

  // The usual address has nothing to escape.
  predicate IsKeptWhole(url: string) { forall k | 0 <= k < |url| :: url[k] != '%' && url[k] != '[' && url[k] != ']' && Url.IsUrlCharacter(url[k]) }
  by method {
    var n := Size(url);
    for k: uint32 := 0 to n
      invariant forall j | 0 <= j < k as int :: url[j] != '%' && url[j] != '[' && url[j] != ']' && Url.IsUrlCharacter(url[j])
    { if url[k] == '%' || url[k] == '[' || url[k] == ']' || !Url.IsUrlCharacter(url[k]) { return false; } }
    return true;
  }

  predicate IsKept(url: string, i: nat, host: nat)
    requires i < |url|
  { if url[i] == '%' then i + 2 < |url| && Url.HexValue(url[i + 1]).Some? && Url.HexValue(url[i + 2]).Some? else Url.IsUrlCharacter(url[i]) && (i < host || (url[i] != '[' && url[i] != ']')) }

  // The place behind the host when that is an address in brackets, as in http://[::1]/, where these are not escaped. Else 0.
  function HostEnd(url: string): nat {
    var a := if "//" <= url then 2 else if |url| > 8 && Plain.ToLowerAscii(url[..7]) == "http://" then 7 else if |url| > 8 && Plain.ToLowerAscii(url[..8]) == "https://" then 8 else 0;
    if 0 < a < |url| then (var b := HostStart(url, a, a); if b < |url| && url[b] == '[' then BracketEnd(url, b + 1) else 0) else 0
  }

  // Behind a name and its @, if there is one.
  function HostStart(url: string, i: nat, start: nat): nat
    requires i <= |url|
    decreases |url| - i
  { if i == |url| || url[i] in "/?#[]\\" then start else if url[i] == '@' then i + 1 else HostStart(url, i + 1, start) }

  function BracketEnd(url: string, i: nat): nat
    decreases |url| - i
  { if i >= |url| then 0 else if url[i] == ']' then i + 1 else if Url.HexValue(url[i]).Some? || url[i] == ':' || url[i] == '.' then BracketEnd(url, i + 1) else 0 }

  // None: it is not safe.
  function Address(url: string): (r: Option<string>)
    ensures r.Some? ==> IsSafeUrl(r.value)
  { var encoded := Encoded(url, host := HostEnd(url)); if IsSafeUrl(encoded) then Some(encoded) else None }

  // ---------------------------------------------------------------- texts

  // Characters that HTML does not have are U+FFFD.
  function Clean(text: string, i: nat := 0, start: nat := 0, done: string := ""): (r: string)
    requires start <= i <= |text| && X.AreChars(done) && X.AreChars(text[start..i])
    ensures X.AreChars(r)
    decreases |text| - i
  {
    if i == |text| then (if start == 0 && done == "" then Whole(text, i); text else done + text[start..i])
    else if X.IsChar(text[i]) then OneMore(text, start, i); Clean(text, i + 1, start, done)
    else Clean(text, i + 1, i + 1, done + text[start..i] + "\U{FFFD}")
  }

  lemma OneMore(text: string, start: nat, i: nat)
    requires start <= i < |text| && X.AreChars(text[start..i]) && X.IsChar(text[i])
    ensures X.AreChars(text[start..i + 1])
  { assert text[start..i + 1] == text[start..i] + [text[i]]; }

  lemma Whole(text: string, i: nat)
    requires i == |text|
    ensures text[0..i] == text
  {}

  // The usual text has nothing to clean.
  function Cleaned(text: string): (r: string)
    ensures X.AreChars(r) && (text != "" ==> r != "")
  { if text != "" then CleanIsLong(text); (if X.AreChars(text) then text else Clean(text)) else "" }

  // What comes out of this has no empty texts, and none next to each other: so it is what a reader sees.
  ghost predicate IsJoined(items: seq<Xml>, depth: nat) {
    (forall k | 0 <= k < |items| :: IsSafe(items[k]) && X.IsRight(items[k], depth)) && forall k | 0 < k < |items| :: items[k - 1].Text? ==> !items[k].Text?
  }

  // Safe, but the texts are as they came.
  ghost predicate AreFine(items: seq<Xml>, depth: nat) { forall k | 0 <= k < |items| :: IsSafe(items[k]) && (items[k].Element? ==> X.IsRight(items[k], depth)) }

  function Joined(items: seq<Xml>, ghost depth: nat, i: nat := 0, text: string := "", done: seq<Xml> := []): (r: seq<Xml>)
    requires i <= |items| && AreFine(items, depth) && IsJoined(done, depth) && (done != [] ==> !done[|done| - 1].Text?)
    ensures IsJoined(r, depth)
    decreases |items| - i
  {
    if i == |items| then WithText(done, text, depth)
    else match items[i] case Text(more) => Joined(items, depth, i + 1, text + more, done) case Element(_, _, _) => Joined(items, depth, i + 1, "", WithText(done, text, depth) + [items[i]])
  } by method {
    // Most elements have one thing in them.
    if i == 0 && |items| == 1 && text == "" && done == [] {
      assert "" + (if items[0].Text? then items[0].text else "") == (if items[0].Text? then items[0].text else "");
      if items[0].Element? { assert [] + [items[0]] == items; return items; }
      return WithText([], items[0].text, depth);
    }
    var out := new Buffer<Xml>();
    out.PutAll(done);
    assert out.all == done;
    var collected := text;
    var k := i;
    while k < |items|
      invariant i <= k <= |items| && out.Valid() && fresh(out.Own())
      invariant IsJoined(out.all, depth) && (out.all != [] ==> !out.all[|out.all| - 1].Text?)
      invariant Joined(items, depth, i, text, done) == Joined(items, depth, k, collected, out.all)
    {
      ghost var before := out.all;
      match items[k] {
        case Text(more) => if collected == "" { assert collected + more == more; collected := more; } else { collected := collected + more; }
        case Element(_, _, _) =>
          if collected != "" { out.Put(X.Text(Cleaned(collected))); }
          assert out.all == WithText(before, collected, depth);
          out.Put(items[k]);
          collected := "";
      }
      k := k + 1;
    }
    if collected != "" { out.Put(X.Text(Cleaned(collected))); }
    r := out.Contents();
  }

  function WithText(done: seq<Xml>, text: string, ghost depth: nat): (r: seq<Xml>)
    requires IsJoined(done, depth) && (done != [] ==> !done[|done| - 1].Text?)
    ensures IsJoined(r, depth)
  { if text == "" then done else CleanIsLong(text); done + [X.Text(Cleaned(text))] }

  lemma CleanIsLong(text: string, i: nat := 0, start: nat := 0, done: string := "")
    requires text != ""
    requires start <= i <= |text| && X.AreChars(done) && X.AreChars(text[start..i]) && (done == "" ==> start == 0)
    ensures Clean(text, i, start, done) != ""
    decreases |text| - i
  {
    if i == |text| {
    } else if X.IsChar(text[i]) {
      OneMore(text, start, i);
      CleanIsLong(text, i + 1, start, done);
    } else {
      CleanIsLong(text, i + 1, i + 1, done + text[start..i] + "\U{FFFD}");
    }
  }

  lemma JoinedIsRight(items: seq<Xml>, depth: nat)
    requires IsJoined(items, depth)
    ensures X.AreRight(items, depth)
  {
    if items != [] {
      var rest := items[1..];
      assert forall k | 0 <= k < |rest| :: rest[k] == items[k + 1];
      assert IsJoined(rest, depth) by {
        forall k | 0 < k < |rest| ensures rest[k - 1].Text? ==> !rest[k].Text? { assert items[k + 1 - 1].Text? ==> !items[k + 1].Text?; }
      }
      JoinedIsRight(rest, depth);
      if |items| > 1 { assert items[1 - 1].Text? ==> !items[1].Text?; }
    }
  }

  function Make(name: string, attributes: seq<(string, string)>, inside: seq<Xml>, ghost depth: nat): (r: Xml)
    requires depth > 0 && AreFine(inside, depth - 1) && IsName(name)
    requires Toml.AreDistinct(attributes) && |attributes| <= 5 && forall k | 0 <= k < |attributes| :: IsAttribute(attributes[k]) && X.AreChars(attributes[k].1)
    ensures r.Element? && IsSafe(r) && X.IsRight(r, depth)
  {
    var children := Joined(inside, depth - 1);
    JoinedIsRight(children, depth - 1);
    NamesAreNames(name, attributes);
    X.Element(name, attributes, children)
  }

  lemma NamesAreNames(name: string, attributes: seq<(string, string)>)
    requires IsName(name) && forall k | 0 <= k < |attributes| :: IsAttribute(attributes[k])
    ensures X.IsName(name) && forall k | 0 <= k < |attributes| :: X.IsName(attributes[k].0)
  {}

  lemma BothAreFine(a: seq<Xml>, b: seq<Xml>, depth: nat)
    requires AreFine(a, depth) && AreFine(b, depth)
    ensures AreFine(a + b, depth)
  { forall k | 0 <= k < |a + b| ensures IsSafe((a + b)[k]) && ((a + b)[k].Element? ==> X.IsRight((a + b)[k], depth)) { if k < |a| { assert (a + b)[k] == a[k]; } else { assert (a + b)[k] == b[k - |a|]; } } }

  // f(0) + f(1) + ...
  function Gather(n: nat, f: nat --> seq<Xml>, ghost depth: nat, i: nat := 0, done: seq<Xml> := []): (r: seq<Xml>)
    requires i <= n && AreFine(done, depth) && forall k: nat | k < n :: f.requires(k) && AreFine(f(k), depth)
    ensures AreFine(r, depth)
    decreases n - i
  { if i == n then done else BothAreFine(done, f(i), depth); Gather(n, f, depth, i + 1, done + f(i)) }

  // ---------------------------------------------------------------- the elements

  function Spans(items: seq<Inline>, depth: nat): (r: seq<Xml>)
    ensures AreFine(r, depth)
    decreases depth, 1
  { if depth < 2 then [] else Gather(|items|, (k: nat) requires k < |items| => Span(items[k], depth), depth) }

  function Span(x: Inline, depth: nat): (r: seq<Xml>)
    requires depth >= 2
    ensures AreFine(r, depth)
    decreases depth, 0
  {
    match x
    case Text(text) => [X.Text(text)]
    case Code(text) => [Make("code", [], [X.Text(text)], depth)]
    case Emphasis(inside) => [Make("em", [], Spans(inside, depth - 1), depth)]
    case Strong(inside) => [Make("strong", [], Spans(inside, depth - 1), depth)]
    case Struck(inside) => [Make("del", [], Spans(inside, depth - 1), depth)]
    case Link(url, title, inside) =>
      (match Address(url)
       case Some(address) => UrlIsText(address, 0); [Make("a", [("href", address)] + Title(title), Spans(inside, depth - 1), depth)]
       case None => Lift(Spans(inside, depth - 1), depth); Spans(inside, depth - 1))
    case Image(url, title, words) =>
      (match Address(url)
       case Some(address) => UrlIsText(address, 0); [Make("img", [("src", address), ("alt", Cleaned(words))] + Title(title), [], depth)]
       case None => [X.Text(words)])
    case Break => [Make("br", [], [], depth), X.Text("\n")]
  }

  function Title(title: string): (r: seq<(string, string)>)
    ensures |r| <= 1 && forall k | 0 <= k < |r| :: r[k].0 == "title" && X.AreChars(r[k].1)
  { if title == "" then [] else [("title", Cleaned(title))] }

  lemma UrlIsText(url: string, i: nat)
    requires i <= |url| && AreUrlChars(url, i) && X.AreChars(url[..i])
    ensures X.AreChars(url)
    decreases |url| - i
  { if i < |url| { UrlIsText(url, i + 1); } else { assert url[..i] == url; } }

  // What may be somewhere may also be less deep.
  lemma Lift(items: seq<Xml>, depth: nat)
    requires depth > 0 && AreFine(items, depth - 1)
    ensures AreFine(items, depth)
  { forall k | 0 <= k < |items| && items[k].Element? ensures X.IsRight(items[k], depth) { LiftOne(items[k], depth - 1); } }

  lemma LiftOne(x: Xml, depth: nat)
    requires X.IsRight(x, depth)
    ensures X.IsRight(x, depth + 1)
    decreases x, 0
  { if x.Element? { LiftAll(x.children, depth - 1); } }

  lemma LiftAll(items: seq<Xml>, depth: nat)
    requires X.AreRight(items, depth)
    ensures X.AreRight(items, depth + 1)
    decreases items, 1
  { if items != [] { LiftOne(items[0], depth); LiftAll(items[1..], depth); } }

  function Blocks(blocks: seq<Block>, isTight: bool, depth: nat): (r: seq<Xml>)
    ensures AreFine(r, depth)
    decreases depth, 2
  { if depth < 6 then [] else Gather(|blocks|, (k: nat) requires k < |blocks| => BlockOf_(blocks[k], isTight, k > 0 && !(isTight && blocks[k - 1].Paragraph?), depth), depth) }

  // `isNewLine`: a line end is before it. In a list without empty lines, a paragraph is only its words.
  function BlockOf_(x: Block, isTight: bool, isNewLine: bool, depth: nat): (r: seq<Xml>)
    requires depth >= 6
    ensures AreFine(r, depth)
    decreases depth, 1
  {
    if isTight && x.Paragraph? then Spans(x.inside, depth)
    else
      var one := match x
        case Paragraph(inside) => Make("p", [], Spans(inside, depth - 1), depth)
        case Heading(level, inside) => Make(match level case 0 => "h1" case 1 => "h1" case 2 => "h2" case 3 => "h3" case 4 => "h4" case 5 => "h5" case _ => "h6", [], Spans(inside, depth - 1), depth)
        case CodeBlock(language, code) => Make("pre", [], [Make("code", ClassOf(FirstWord(Cleaned(language))), [X.Text(code)], depth - 1)], depth)
        case Quote(blocks) => Make("blockquote", [], [X.Text("\n")] + Blocks(blocks, false, depth - 1), depth)
        case Bullets(items, isTight) => Make("ul", [], [X.Text("\n")] + Items(items, isTight, depth - 1), depth)
        case Numbered(first, items, isTight) => Make("ol", StartOf(first), [X.Text("\n")] + Items(items, isTight, depth - 1), depth)
        case Table(sides, head, rows) => TableOf(sides, head, rows, depth)
        case Rule => Make("hr", [], [], depth);
      (if isTight && !isNewLine then [X.Text("\n")] else []) + [one, X.Text("\n")]
  }

  function ClassOf(language: string): (r: seq<(string, string)>)
    requires X.AreChars(language) && forall c <- language :: !IsSpace(c)
    ensures |r| <= 1 && forall k | 0 <= k < |r| :: IsAttribute(r[k]) && X.AreChars(r[k].1)
  { if language == "" then [] else [("class", "language-" + language)] }

  function StartOf(first: nat): (r: seq<(string, string)>)
    ensures |r| <= 1 && forall k | 0 <= k < |r| :: IsAttribute(r[k]) && X.AreChars(r[k].1)
  {
    var digits := Format.Nat(first);
    assert IsAttribute(("start", digits)) && X.AreChars(digits) by { forall k | 0 <= k < |digits| ensures IsDigit(digits[k]) && X.IsChar(digits[k]) { assert digits[k] in digits; } }
    if first == 1 then [] else [("start", digits)]
  }

  function Items(items: seq<seq<Block>>, isTight: bool, depth: nat): (r: seq<Xml>)
    requires depth >= 5
    ensures AreFine(r, depth)
    decreases depth, 3
  {
    Gather(|items|, (k: nat) requires k < |items| => [Make("li", [], (if isTight || items[k] == [] then [] else [X.Text("\n")]) + Blocks(items[k], isTight, depth - 1), depth), X.Text("\n")], depth)
  }

  function TableOf(sides: seq<Side>, head: seq<seq<Inline>>, rows: seq<seq<seq<Inline>>>, depth: nat): (r: Xml)
    requires depth >= 6
    ensures r.Element? && IsSafe(r) && X.IsRight(r, depth)
  {
    var top := Make("thead", [], [X.Text("\n"), Row(sides, head, "th", depth - 2), X.Text("\n")], depth - 1);
    var body := if rows == [] then [] else [Make("tbody", [], [X.Text("\n")] + Gather(|rows|, (k: nat) requires k < |rows| => [Row(sides, rows[k], "td", depth - 2), X.Text("\n")], depth - 2), depth - 1), X.Text("\n")];
    Make("table", [], [X.Text("\n"), top, X.Text("\n")] + body, depth)
  }

  function Row(sides: seq<Side>, cells: seq<seq<Inline>>, name: string, depth: nat): (r: Xml)
    requires depth >= 4 && (name == "th" || name == "td")
    ensures r.Element? && IsSafe(r) && X.IsRight(r, depth)
  {
    Make("tr", [], [X.Text("\n")] + Gather(|cells|, (k: nat) requires k < |cells| => [Make(name, SideOf(if k < |sides| then sides[k] else Usual), Spans(cells[k], depth - 2), depth - 1), X.Text("\n")], depth - 1), depth)
  }

  function SideOf(side: Side): (r: seq<(string, string)>)
    ensures |r| <= 1 && forall k | 0 <= k < |r| :: IsAttribute(r[k]) && X.AreChars(r[k].1)
  { match side case Usual => [] case Left => [("align", "left")] case Center => [("align", "center")] case Right => [("align", "right")] }

  function Tree(blocks: seq<Block>): (r: seq<Xml>)
    ensures IsJoined(r, MaxDepth)
  { Joined(Blocks(blocks, false, MaxDepth), MaxDepth) }

  function Write(tree: seq<Xml>): (r: string) { if tree == [] then "" else X.Written(tree[0], true) + Write(tree[1..]) }
  by method {
    var out := new Buffer<char>(1024);
    for k := 0 to |tree|
      invariant out.Valid() && fresh(out.Own()) && out.all + Write(tree[k..]) == Write(tree)
    {
      ghost var before := out.all;
      assert tree[k..][0] == tree[k] && tree[k..][1..] == tree[k + 1..];
      X.PutXml(out, tree[k], true);
      assert out.all + Write(tree[k + 1..]) == before + (X.Written(tree[k], true) + Write(tree[k + 1..]));
    }
    assert tree[|tree|..] == [];
    r := out.Contents();
  }

  // The same for a tree that was changed, which may have names that are none.
  function WriteChecked(tree: seq<Xml>, i: nat := 0): Result<string, string>
    requires i <= |tree|
    decreases |tree| - i
  { if i == |tree| then Success(Write(tree)) else (match X.ProblemOf(tree[i], true, X.MaxDepth) case Some(problem) => Failure(problem) case None => WriteChecked(tree, i + 1)) }

  lemma WriteIsWriteAll(tree: seq<Xml>)
    ensures Write(tree) == X.WriteAll(tree, true)
  { if tree != [] { WriteIsWriteAll(tree[1..]); } }

  lemma Safe(blocks: seq<Block>)
    requires |X.Written(X.Element("div", [], Tree(blocks)), true)| < 0x7FFF_FFF0
    ensures X.Written(X.Element("div", [], Tree(blocks)), true) == "<div>" + Write(Tree(blocks)) + "</div>"
    ensures X.Parse("<div>" + Write(Tree(blocks)) + "</div>") == Success(X.Element("div", [], Tree(blocks)))
    ensures forall x <- Tree(blocks) :: IsSafe(x)
  {
    var tree := Tree(blocks);
    var page := X.Element("div", [], tree);
    WriteIsWriteAll(tree);
    assert X.Written(page, true) == "<div>" + Write(tree) + "</div>" by {
      assert Plain.ToLowerAscii("div") == "div";
      assert X.Written(page, true) == "<" + ("div" + (X.WriteAttributes([]) + (">" + (X.WriteAll(tree, true) + ("</" + ("div" + ">"))))));
    }
    JoinedIsRight(tree, MaxDepth);
    assert X.IsRight(page, X.MaxDepth) by { assert X.IsName("div"); }
    X.ParseWritten(page, true);
  }
}
