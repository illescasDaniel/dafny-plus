// Plus.SafeHtml: HTML that somebody else wrote, for a page of yours: only the elements and attributes that you allow, and nothing that runs.
//
//   var html := SafeHtml.Clean(comment);                        // links, lists, tables, images, ...
//   var html := SafeHtml.Clean(comment, SafeHtml.Simple);       // <b>, <a>, <p>, <code> and the like
//
// Proved, by what Clean ensures: whatever the text was, a browser reads only allowed tags in the result, each with its end, and what Dom.Fragment reads in it is the very tree
// that was found to be safe.
module Plus.SafeHtml {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Seq = Std.Collections.Seq
  import opened Buffers
  import opened HtmlTokens
  import opened HtmlWrite
  import X = Xml
  import Dom
  import Toml
  import Names = HtmlNames
  import Read = HtmlTree
  import Links = MarkdownHtml
  import Plain = Text

  // `attributes`: more than the usual ones, as ("a", "target"), or ("*", "id") for all elements. `classes`: names, or how they begin, as "language-*".
  // `rel` is written into each link: search engines give nothing for it, and the page that opens knows nothing of yours. "": nothing.
  datatype Rules = Rules(elements: set<string>, attributes: set<(string, string)> := {}, classes: seq<string> := ["language-*"], rel: string := "nofollow noopener noreferrer")
  {
    function With(names: set<string>): Rules { this.(elements := elements + names) }
    function Without(names: set<string>): Rules { this.(elements := elements - names) }
    function Allow(element: string, attribute: string): Rules { this.(attributes := attributes + {(element, attribute)}) }
  }

  // For comments.
  const Simple: Rules := Rules({"a", "b", "blockquote", "br", "code", "del", "em", "i", "li", "ol", "p", "pre", "s", "strong", "sub", "sup", "u", "ul"})

  // For articles and mails.
  const Usual: Rules := Simple.With({
    "abbr", "address", "article", "aside", "bdi", "bdo", "big", "caption", "center", "cite", "col", "colgroup", "data", "dd", "details", "dfn", "div", "dl", "dt", "figcaption", "figure", "footer",
    "h1", "h2", "h3", "h4", "h5", "h6", "header", "hgroup", "hr", "img", "ins", "kbd", "main", "mark", "nav", "q", "rp", "rt", "ruby", "samp", "section", "small", "span", "strike", "summary",
    "table", "tbody", "td", "tfoot", "th", "thead", "time", "tr", "tt", "var", "wbr"})

  // Only the text. For a text and not for HTML, there is Dom.TextOf.
  const NoTags: Rules := Rules({})

  // ---------------------------------------------------------------- what is harmless

  // These run something, load something, ask for something, or change how what comes after them is read, so no rules allow them.
  predicate IsNever(name: string) {
    var t := Names.TagOf(name);
    || IsSwitch(name) || t == Names.Template || t == Names.Frame || t == Names.Frameset || t == Names.Object || t == Names.Embed || t == Names.Applet || t == Names.Param || t == Names.Base || t == Names.Basefont
    || t == Names.Bgsound || t == Names.Meta || t == Names.Link || t == Names.Head || t == Names.Html || t == Names.Body || t == Names.Listing || t == Names.Select || t == Names.OptionTag || t == Names.Optgroup
    || t == Names.Form || t == Names.Keygen || t == Names.Image || t == Names.Portal || t == Names.Fencedframe || t == Names.Webview || t == Names.Permission || t == Names.Geolocation || t == Names.Usermedia
    || t == Names.Model || (t == 0 && name == "selectedcontent")
  }

  predicate IsElement(rules: Rules, name: string) { name in rules.elements && !IsNever(name) && IsTagName(name) }

  // Attributes with an address.
  predicate IsAddress(name: string) {
    match |name|
    case 3 => name == "src"
    case 4 => name in ["href", "cite", "icon", "data"]
    case 6 => name in ["poster", "usemap", "lowsrc", "dynsrc"]
    case 7 => name in ["profile", "archive", "classid"]
    case 8 => name in ["longdesc", "manifest", "codebase"]
    case 10 => name == "background"
    case _ => false
  }

  // Code, CSS, addresses that are written in ways of their own, and what changes a form of yours.
  predicate IsNeverAttribute(name: string) {
    || "on" <= name || "xml" <= name || "form" <= name
    || name in ["style", "srcdoc", "srcset", "imagesrcset", "action", "ping", "attributionsrc", "referrerpolicy", "is", "slot", "nonce", "integrity", "allow", "sandbox", "http-equiv", "shadowrootmode", "attributename", "to", "from", "values"]
  }

  predicate IsNumber(value: string) { 0 < |value| <= 4 && forall k | 0 <= k < |value| :: IsDigit(value[k]) }

  // By how long the names are, so that few of them are compared.
  predicate IsUsualAttribute(rules: Rules, element: string, name: string, value: string) {
    match |name|
    case 3 =>
      || (name == "src" && element == "img" && Links.IsSafeUrl(value))
      || (name == "alt" && element == "img")
      || (name == "dir" && value in ["ltr", "rtl", "auto"])
      || (name == "rel" && element == "a" && value == rules.rel)
    case 4 =>
      || (name == "href" && element == "a" && Links.IsSafeUrl(value))
      || (name == "lang" && forall k | 0 <= k < |value| :: IsLetter(value[k]) || IsDigit(value[k]) || value[k] == '-')
      || (name == "cite" && element in ["blockquote", "q", "del", "ins"] && Links.IsSafeUrl(value))
      || (name == "span" && element in ["col", "colgroup"] && IsNumber(value))
      || (name == "type" && element == "ol" && value in ["1", "a", "A", "i", "I"])
      || (name == "open" && element == "details" && value == "")
    case 5 =>
      || (name == "class" && AreClasses(rules, Words(value)))
      || name == "title"
      || (name == "width" && element in ["img", "table", "td", "th", "col"] && (IsNumber(value) || (value != "" && value[|value| - 1] == '%' && IsNumber(value[..|value| - 1]))))
      || (name == "start" && element == "ol" && IsNumber(value))
      || (name == "value" && (element == "data" || (element == "li" && IsNumber(value))))
      || (name == "align" && value in ["left", "center", "right", "justify"])
      || (name == "scope" && element == "th" && value in ["row", "col", "rowgroup", "colgroup"])
    case 6 =>
      || (name == "height" && element == "img" && IsNumber(value))
      || (name == "valign" && value in ["top", "middle", "bottom", "baseline"])
    case 7 => (name == "colspan" || name == "rowspan") && element in ["td", "th"] && IsNumber(value)
    case 8 =>
      || (name == "datetime" && element in ["time", "del", "ins"])
      || (name == "reversed" && element == "ol" && value == "")
    case _ => false
  }

  function Words(value: string): seq<string> { Plain.SplitBy(value, (c: char) => IsSpace(c)) }

  predicate AreClasses(rules: Rules, words: seq<string>, i: nat := 0)
    requires i <= |words|
    ensures AreClasses(rules, words, i) <==> forall k | i <= k < |words| :: words[k] == "" || IsClass(rules, words[k])
    decreases |words| - i
  { i == |words| || ((words[i] == "" || IsClass(rules, words[i])) && AreClasses(rules, words, i + 1)) }
  by method {
    for k := i to |words|
      invariant forall j | i <= j < k :: words[j] == "" || IsClass(rules, words[j])
    { if words[k] != "" && !IsClass(rules, words[k]) { return false; } }
    return true;
  }

  predicate IsClass(rules: Rules, word: string) { exists c <- rules.classes :: c == word || (c != "" && c[|c| - 1] == '*' && c[..|c| - 1] <= word) }

  predicate IsAttribute(rules: Rules, element: string, name: string, value: string) {
    || IsUsualAttribute(rules, element, name, value)
    || (((element, name) in rules.attributes || ("*", name) in rules.attributes) && !IsNeverAttribute(name) && name != "class" && (IsAddress(name) ==> Links.IsSafeUrl(value)))
  }

  // One tag or text, as a browser reads it.
  ghost predicate IsHarmless(rules: Rules, token: Token) {
    match token
    case Characters(_) => true
    case Start(name, attributes, _) => IsElement(rules, name) && forall k | 0 <= k < |attributes| :: IsAttribute(rules, name, attributes[k].0, attributes[k].1)
    case End(name) => IsElement(rules, name)
    case _ => false
  }

  // What an element is in, of the elements here.
  datatype Around = Around(isList: bool, isTerms: bool, isTable: bool, isLink: bool)
  {
    function With(name: string): Around {
      var t := Names.TagOf(name);
      if t == Names.Ul || t == Names.Ol || t == Names.Menu || t == Names.Dir then this.(isList := true)
      else if t == Names.Dl then this.(isTerms := true)
      else if t == Names.Table then this.(isTable := true)
      else if t == Names.A then this.(isLink := true) else this
    }
  }

  const Outside := Around(false, false, false, false)

  // An <li> outside of a list would end the item of your list in which the comments are, and a cell your cell. A link in a link ends that one.
  predicate IsPlaced(name: string, around: Around) {
    var t := Names.TagOf(name);
    && (t == Names.Li ==> around.isList) && (t == Names.Dd || t == Names.Dt ==> around.isTerms) && (t == Names.A ==> !around.isLink)
    && (Read.IsPart(t) || Read.IsCell(t) || t == Names.Tr ==> around.isTable)
  }

  // Of a tree, all.
  ghost predicate IsSafe(rules: Rules, x: Xml, around: Around) {
    || x.Text?
    || (IsElement(rules, x.name) && IsPlaced(x.name, around) && (forall k | 0 <= k < |x.attributes| :: IsAttribute(rules, x.name, x.attributes[k].0, x.attributes[k].1))
        && forall k | 0 <= k < |x.children| :: IsSafe(rules, x.children[k], around.With(x.name)))
  }

  // Safe, and written so that it is read as it is.
  ghost predicate AreGood(rules: Rules, items: seq<Xml>, around: Around := Outside) {
    (forall k | 0 <= k < |items| :: IsNormal(items[k]) && IsSafe(rules, items[k], around)) && forall k | 0 < k < |items| :: items[k - 1].Text? ==> !items[k].Text?
  }

  // ---------------------------------------------------------------- what is asked for

  // What is not allowed is left out: of a <script>, an <iframe>, a <video> and the like all of it, of others only the tags.
  opaque function Clean(html: string, rules: Rules := Usual): (r: string)
    ensures |r| < 0x7FFF_FFF0
    ensures forall token <- Tokens(r) :: IsHarmless(rules, token)
    ensures exists tree :: IsWhat(r, rules, tree)
  { Write(Dom.Fragment(html), rules) }

  // Every tag has its end, and what is read in it is this tree: nothing in it ends something else before its end.
  ghost predicate IsWhat(r: string, rules: Rules, tree: seq<Xml>) { |r| < 0x7FFF_FFF0 && AreGood(rules, tree) && Tokens(r) == TokensOf(tree) && (r != "" ==> Dom.Fragment(r) == tree) }

  // The same for a tree, such as one of Dom.Fragment that you have changed.
  opaque function Write(items: seq<Xml>, rules: Rules := Usual): (r: string)
    ensures |r| < 0x7FFF_FFF0
    ensures forall token <- Tokens(r) :: IsHarmless(rules, token)
    ensures exists tree :: IsWhat(r, rules, tree)
  { Settled(Filter(items, rules), rules, 10) }

  // The tree of what is allowed, for Dom.Find and the like. Write writes it.
  opaque function Filter(items: seq<Xml>, rules: Rules := Usual): (r: seq<Xml>)
    ensures AreGood(rules, r)
  {
    var kept := KeepAll(rules, Outside, items, So(Read.NoItems, true), |items|).kept;
    KeptAreGood(rules, Outside, kept);
    Read.Sequence(kept)
  }

  // Some trees are read as others when they are written: a heading in a heading, or a block in a <p>, which only a table or a <button> between them made possible. That one is
  // taken then, until nothing changes, and the text alone for the few that do not come to an end.
  function Settled(tree: seq<Xml>, rules: Rules, rounds: nat): (r: string)
    requires AreGood(rules, tree)
    ensures |r| < 0x7FFF_FFF0
    ensures forall token <- Tokens(r) :: IsHarmless(rules, token)
    ensures exists tree :: IsWhat(r, rules, tree)
    decreases rounds
  {
    var r := WriteAll(tree);
    if |r| >= 0x7FFF_FFF0 then NothingIsWhat(rules); ""
    else
      var again := Dom.Fragment(r);
      if again == tree then GoodIsWhat(r, rules, tree); r
      else if rounds == 0 then NothingIsWhat(rules); ""
      else if rounds > 1 then Settled(Filter(again, rules), rules, rounds - 1)
      else
        var text := Clear(Dom.TextOfAll(again));
        Settled(if text == "" then [] else [X.Text(text)], rules, 0)
  }

  lemma GoodIsWhat(r: string, rules: Rules, tree: seq<Xml>)
    requires AreGood(rules, tree) && r == WriteAll(tree) && |r| < 0x7FFF_FFF0 && Dom.Fragment(r) == tree
    ensures IsWhat(r, rules, tree) && forall token <- Tokens(r) :: IsHarmless(rules, token)
  {
    GoodIsNormal(rules, tree, Outside);
    WritesTokens(tree);
    TokensAreHarmless(rules, tree, Outside);
  }

  lemma NothingIsWhat(rules: Rules)
    ensures IsWhat("", rules, []) && forall token <- Tokens("") :: IsHarmless(rules, token)
  { WritesTokens([]); }

  lemma GoodIsNormal(rules: Rules, items: seq<Xml>, around: Around)
    requires AreGood(rules, items, around)
    ensures AllNormal(items)
  {
    if items != [] {
      var rest := items[1..];
      forall k | 0 <= k < |rest| ensures rest[k] == items[k + 1] && (k > 0 && rest[k - 1].Text? ==> !rest[k].Text?) { if k > 0 { assert items[k + 1 - 1] == rest[k - 1]; } }
      GoodIsNormal(rules, rest, around);
      if |items| > 1 { assert items[1 - 1].Text? ==> !items[1].Text?; }
    }
  }

  lemma TokensAreHarmless(rules: Rules, items: seq<Xml>, around: Around)
    requires forall k | 0 <= k < |items| :: IsSafe(rules, items[k], around)
    ensures forall token <- TokensOf(items) :: IsHarmless(rules, token)
    decreases items
  {
    if items != [] {
      if items[0].Element? { TokensAreHarmless(rules, items[0].children, around.With(items[0].name)); }
      TokensAreHarmless(rules, items[1..], around);
    }
  }

  // ---------------------------------------------------------------- how

  // What is kept so far, the last one first. isApart: no word is at its end, so that the next one can come.
  datatype So = So(kept: Read.Items, isApart: bool)

  ghost predicate AreKept(rules: Rules, around: Around, kept: Read.Items) {
    kept.More? ==> IsNormal(kept.x) && IsSafe(rules, kept.x, around) && AreKept(rules, around, kept.before) && (kept.before.More? && kept.before.x.Text? ==> !kept.x.Text?)
  }

  lemma KeptAreGood(rules: Rules, around: Around, kept: Read.Items)
    requires AreKept(rules, around, kept)
    ensures AreGood(rules, Read.Sequence(kept), around)
  {
    if kept.More? {
      KeptAreGood(rules, around, kept.before);
      if kept.before.More? { var before := Read.Sequence(kept.before); assert before[|before| - 1] == kept.before.x; }
    }
  }

  // So that it is read as it was.
  function Clear(text: string): (r: string)
    ensures IsUsual(r) && |r| == |text|
  { if IsUsual(text) then text else seq(|text|, k requires 0 <= k < |text| => if text[k] == '\0' then '\U{FFFD}' else if text[k] == '\r' then '\n' else text[k]) }

  function AddText(rules: Rules, around: Around, so: So, text: string): (r: So)
    requires AreKept(rules, around, so.kept)
    ensures AreKept(rules, around, r.kept)
  { if text == "" then so else So(Read.WithLast(so.kept, X.Text(Clear(text))), IsSpace(text[|text| - 1])) }

  // What is not allowed, with all that is in it.
  predicate IsDropped(name: string) {
    var t := Names.TagOf(name);
    || t == Names.Script || t == Names.Style || t == Names.Template || t == Names.Iframe || t == Names.Noembed || t == Names.Noframes || t == Names.Noscript || t == Names.Object || t == Names.Applet
    || t == Names.Svg || t == Names.Math || t == Names.Title || t == Names.Textarea || t == Names.Select || t == Names.Datalist || t == Names.Audio || t == Names.Video || t == Names.Canvas
  }

  // The first n of them.
  function KeepAll(rules: Rules, around: Around, items: seq<Xml>, so: So, n: nat): (r: So)
    requires n <= |items| && AreKept(rules, around, so.kept)
    ensures AreKept(rules, around, r.kept)
    decreases items, n
  { if n == 0 then so else Keep(rules, around, items[n - 1], KeepAll(rules, around, items, so, n - 1)) }
  by method {
    var now := so;
    for k := 0 to n
      invariant now == if k == 0 then so else Keep(rules, around, items[k - 1], KeepAll(rules, around, items, so, k - 1))
      invariant AreKept(rules, around, now.kept)
    {
      assert now == KeepAll(rules, around, items, so, k);
      now := Keep(rules, around, items[k], now);
    }
    return now;
  }

  function Keep(rules: Rules, around: Around, x: Xml, so: So): (r: So)
    requires AreKept(rules, around, so.kept)
    ensures AreKept(rules, around, r.kept)
    decreases x
  {
    match x
    case Text(t) => AddText(rules, around, so, t)
    case Element(name, attributes, children) =>
      var tag := Names.TagOf(name);
      if IsElement(rules, name) && IsPlaced(name, around) then
        var some := AttributesOf(rules, name, attributes);
        // A picture without its address is none.
        if tag == Names.Img && Toml.PlaceOf(some, "src").None? then so
        else
          var inside := if IsVoid(name) || children == [] then [] else ChildrenOf(rules, around.With(name), name, KeepAll(rules, around.With(name), children, So(Read.NoItems, true), |children|).kept);
          GoodIsNormal(rules, inside, around.With(name));
          So(Read.More(X.Element(name, some, inside), so.kept), tag == Names.Br || Dom.IsBlock(tag) || tag == Names.P)
      else if IsDropped(name) then so
      else if Dom.IsBlock(tag) || tag == Names.P || Read.IsCell(tag) then
        // The words of two paragraphs stay apart.
        var gap := if Read.IsCell(tag) then " " else "\n";
        var before := if so.isApart then so else AddText(rules, around, so, gap);
        var after := KeepAll(rules, around, children, before, |children|);
        if after.isApart then after else AddText(rules, around, after, gap)
      else if tag == Names.Br then AddText(rules, around, so, "\n")
      else KeepAll(rules, around, children, so, |children|)
  }

  // <pre> with empty lines at its start: a browser leaves the first one out, and here they all are.
  function ChildrenOf(rules: Rules, around: Around, name: string, kept: Read.Items): (r: seq<Xml>)
    requires AreKept(rules, around, kept)
    ensures AreGood(rules, r, around) && !HidesLine(name, r)
  {
    KeptAreGood(rules, around, kept);
    var items := Read.Sequence(kept);
    if !HidesLine(name, items) then items
    else
      var t := NoLines(items[0].text);
      RestIsGood(rules, items, t, around);
      if t == "" then items[1..] else [X.Text(t)] + items[1..]
  }

  function NoLines(text: string): (r: string)
    requires IsUsual(text)
    ensures IsUsual(r) && (r != "" ==> r[0] != '\n')
  { text[LinesAt(text, 0)..] }

  function LinesAt(text: string, i: nat): (r: nat)
    requires i <= |text|
    ensures i <= r <= |text| && (r < |text| ==> text[r] != '\n')
    decreases |text| - i
  { if i < |text| && text[i] == '\n' then LinesAt(text, i + 1) else i }

  lemma RestIsGood(rules: Rules, items: seq<Xml>, t: string, around: Around)
    requires AreGood(rules, items, around) && items != [] && items[0].Text? && IsUsual(t)
    ensures AreGood(rules, items[1..], around) && (|items| > 1 ==> items[1].Element?)
    ensures t != "" ==> AreGood(rules, [X.Text(t)] + items[1..], around)
  {
    var rest := items[1..];
    if |items| > 1 { assert items[1 - 1].Text? ==> !items[1].Text?; }
    forall k | 0 <= k < |rest| ensures IsNormal(rest[k]) && IsSafe(rules, rest[k], around) && (k > 0 && rest[k - 1].Text? ==> !rest[k].Text?) { assert rest[k] == items[k + 1]; if k > 0 { assert items[k + 1 - 1] == rest[k - 1]; } }
    if t != "" {
      var r := [X.Text(t)] + rest;
      assert IsNormal(r[0]) && IsSafe(rules, r[0], around);
      forall k | 0 < k < |r| ensures IsNormal(r[k]) && IsSafe(rules, r[k], around) && (r[k - 1].Text? ==> !r[k].Text?) { assert r[k] == rest[k - 1] == items[k]; if k > 1 { assert r[k - 1] == items[k - 1]; } }
    }
  }

  ghost predicate AreFine(rules: Rules, name: string, attributes: seq<(string, string)>) {
    AreNormal(attributes) && forall k | 0 <= k < |attributes| :: IsAttribute(rules, name, attributes[k].0, attributes[k].1)
  }

  function AttributesOf(rules: Rules, element: string, attributes: seq<(string, string)>): (r: seq<(string, string)>)
    ensures AreFine(rules, element, r)
  {
    var some := AttributesFrom(rules, element, attributes, 0, []);
    if element == "a" && rules.rel != "" && IsUsual(rules.rel) && Toml.PlaceOf(some, "href").Some? && Toml.PlaceOf(some, "rel").None? then
      assert IsTagName("rel");
      some + [("rel", rules.rel)]
    else some
  }

  function AttributesFrom(rules: Rules, element: string, attributes: seq<(string, string)>, i: nat, done: seq<(string, string)>): (r: seq<(string, string)>)
    requires i <= |attributes| && AreFine(rules, element, done) && |done| <= 200
    ensures AreFine(rules, element, r) && |r| <= 200
    decreases |attributes| - i
  {
    if i == |attributes| || |done| == 200 then done
    else
      var (name, value) := attributes[i];
      if name != "rel" && IsTagName(name) && Toml.PlaceOf(done, name).None? then
        var there := if IsAddress(name) then AddressOf(value) else if name == "class" && !AreClasses(rules, Words(value)) then ClassesOf(rules, value) else Some(Clear(value));
        AttributesFrom(rules, element, attributes, i + 1, if there.Some? && IsAttribute(rules, element, name, there.value) then done + [(name, there.value)] else done)
      else AttributesFrom(rules, element, attributes, i + 1, done)
  }

  // Those of its words that are allowed.
  function ClassesOf(rules: Rules, value: string): Option<string> {
    var some := Seq.Filter((word: string) => word != "" && IsClass(rules, word), Words(value));
    if some == [] then None else Some(Clear(Plain.Join(some, " ")))
  }

  // As a browser reads it: without spaces around it, and without tabs and line ends.
  function AddressOf(value: string): (r: Option<string>)
    ensures r.Some? ==> IsUsual(r.value)
  {
    var url := if HasSpaces(value) then Plain.Trim(OneLine(value)) else value;
    match Links.Address(url) case Some(address) => if IsUsual(address) then Some(address) else None case None => None
  }

  predicate HasSpaces(text: string) { exists k | 0 <= k < |text| :: text[k] <= ' ' }
  by method {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: text[k] > ' '
    { if text[i] <= ' ' { return true; } }
    return false;
  }

  function OneLine(value: string): string { Plain.Replace(Plain.Replace(Plain.Replace(value, "\n", ""), "\t", ""), "\r", "") }
}
