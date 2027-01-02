// Plus.Xml: XML 1.0 as a value, as text, and back: what Write gives, Parse reads as the same (lemma ParseWrite).
module Plus.Xml {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Plain = Text
  import Toml

  // Element("a", [("href", "/")], [Text("home")]) is <a href="/">home</a>. Names are as they are written, svg:rect too.
  datatype Xml =
    | Text(text: string)
    | Element(name: string, attributes: seq<(string, string)> := [], children: seq<Xml> := [])
  {
    function Attribute(name: string): Option<string> {
      match this case Text(_) => None case Element(_, all, _) => (match Toml.PlaceOf(all, name) case Some(i) => Some(all[i].1) case None => None)
    }

    // The elements in this one, in order, without the texts between them.
    function Elements(): (r: seq<Xml>)
      ensures forall k | 0 <= k < |r| :: r[k].Element?
    { if this.Text? then [] else Only(children, "") }

    // Those with a name.
    function All(name: string): (r: seq<Xml>)
      ensures forall k | 0 <= k < |r| :: r[k].Element?
    { if this.Text? then [] else Only(children, name) }

    function Child(name: string): (r: Option<Xml>)
      ensures r.Some? ==> r.value.Element?
    { if this.Text? then None else First(children, name) }

    // All text in it, also that of the elements inside.
    function Content(): string {
      match this case Text(t) => t case Element(_, _, all) => Plain.Join(Each(all, (x: Xml) requires x in all => x.Content()), "")
    }
  }

  function Each<T>(items: seq<T>, write: T --> string, i: nat := 0, done: seq<string> := []): seq<string>
    requires i <= |items| && forall item | item in items :: write.requires(item)
    decreases |items| - i
  { if i == |items| then done else Each(items, write, i + 1, done + [write(items[i])]) }

  function Only(items: seq<Xml>, name: string, i: nat := 0, done: seq<Xml> := []): (r: seq<Xml>)
    requires i <= |items| && forall k | 0 <= k < |done| :: done[k].Element?
    ensures forall k | 0 <= k < |r| :: r[k].Element?
    decreases |items| - i
  { if i == |items| then done else Only(items, name, i + 1, if items[i].Element? && (name == "" || items[i].name == name) then done + [items[i]] else done) }

  function First(items: seq<Xml>, name: string, i: nat := 0): (r: Option<Xml>)
    requires i <= |items|
    ensures r.Some? ==> r.value.Element? && r.value.name == name
    decreases |items| - i
  { if i == |items| then None else if items[i].Element? && items[i].name == name then Some(items[i]) else First(items, name, i + 1) }

  // ---------------------------------------------------------------- a way through all of it

  // From the start of the document to its end, with what is known so far: for what depends on what came before, or stands around it. `enter` gets each
  // element and text, and says also whether to look into an element; then `leave` gets this element after everything in it.
  function Walk<S>(x: Xml, state: S, enter: (Xml, S) -> (S, bool), leave: (Xml, S) -> S): S
    decreases x
  {
    var (inside, looksIn) := enter(x, state);
    if looksIn && x.Element? then leave(x, WalkAll(x.children, |x.children|, inside, enter, leave)) else inside
  }

  // The first n of them, one after the other.
  function WalkAll<S>(items: seq<Xml>, n: nat, state: S, enter: (Xml, S) -> (S, bool), leave: (Xml, S) -> S): S
    requires n <= |items|
    decreases items, n
  {
    if n == 0 then state else Walk(items[n - 1], WalkAll(items, n - 1, state, enter, leave), enter, leave)
  } by method {
    var now := state;
    for k := 0 to n
      invariant now == if k == 0 then state else Walk(items[k - 1], WalkAll(items, k - 1, state, enter, leave), enter, leave)
    {
      assert now == WalkAll(items, k, state, enter, leave);
      now := Walk(items[k], now, enter, leave);
    }
    return now;
  }

  // ---------------------------------------------------------------- what can be written

  // Elements in each other.
  const MaxDepth: nat := 500

  // Attributes of one element: each new one is compared with those before it.
  const MaxAttributes: nat := 250

  predicate IsChar(c: char) { (' ' <= c && c != '\U{FFFE}' && c != '\U{FFFF}') || c == '\t' || c == '\n' || c == '\r' }

  predicate IsNameStart(c: char) {
    'a' <= c <= 'z' || 'A' <= c <= 'Z' || c == '_' || c == ':'
    || ('\U{C0}' <= c && c != '\U{D7}' && c != '\U{F7}' && !('\U{300}' <= c <= '\U{36F}') && c != '\U{37E}' && !('\U{2000}' <= c <= '\U{200B}') && !('\U{200E}' <= c <= '\U{206F}') && !('\U{2190}' <= c <= '\U{2BFF}')
        && !('\U{2FF0}' <= c <= '\U{3000}') && !('\U{E000}' <= c <= '\U{F8FF}') && !('\U{FDD0}' <= c <= '\U{FDEF}') && c != '\U{FFFE}' && c != '\U{FFFF}')
  }

  predicate IsNameChar(c: char) { IsNameStart(c) || '0' <= c <= '9' || c == '-' || c == '.' || c == '\U{B7}' || '\U{300}' <= c <= '\U{36F}' || '\U{203F}' <= c <= '\U{2040}' }

  predicate IsName(name: string) { name != "" && IsNameStart(name[0]) && forall k | 0 <= k < |name| :: IsNameChar(name[k]) }
  by method {
    var n := Size(name);
    if n == 0 || !IsNameStart(name[0]) { return false; }
    for i: uint32 := 1 to n
      invariant forall k | 0 <= k < i as int :: IsNameChar(name[k])
    { var c := name[i]; if !('a' <= c <= 'z') && !IsNameChar(c) { return false; } }
    return true;
  }

  predicate AreChars(text: string) { forall k | 0 <= k < |text| :: IsChar(text[k]) }
  by method {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: IsChar(text[k])
    { if !IsChar(text[i]) { return false; } }
    return true;
  }

  // Whether text can say exactly this: names are names, no attribute is there twice, and no text is empty or next to another one.
  ghost predicate IsRight(x: Xml, depth: nat := MaxDepth)
    decreases x, 0
  {
    match x
    case Text(t) => t != "" && AreChars(t)
    case Element(name, attributes, children) =>
      depth > 0 && IsName(name) && Toml.AreDistinct(attributes) && |attributes| <= MaxAttributes && (forall k | 0 <= k < |attributes| :: IsName(attributes[k].0) && AreChars(attributes[k].1))
      && AreRight(children, depth - 1)
  }

  ghost predicate AreRight(items: seq<Xml>, depth: nat)
    decreases items, 1
  { items == [] || (IsRight(items[0], depth) && (items[0].Text? && |items| > 1 ==> !items[1].Text?) && AreRight(items[1..], depth)) }

  // ---------------------------------------------------------------- writing

  // In an attribute, line ends and tabs would be read as spaces.
  function EscapeChar(c: char, inAttribute: bool): string {
    match c
    case '&' => "&amp;"
    case '<' => "&lt;"
    case '>' => "&gt;"
    case '\r' => "&#13;"
    case '"' => if inAttribute then "&quot;" else "\""
    case '\n' => if inAttribute then "&#10;" else "\n"
    case '\t' => if inAttribute then "&#9;" else "\t"
    case _ => [c]
  }

  function Escape(text: string, inAttribute: bool := false): (r: string) { if text == "" then "" else EscapeChar(text[0], inAttribute) + Escape(text[1..], inAttribute) }
  by method {
    var out := new Buffer<char>();
    PutEscaped(out, text, inAttribute);
    r := out.Contents();
  }

  method PutEscaped(out: Buffer<char>, text: string, inAttribute: bool)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Escape(text, inAttribute)
  {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all + Escape(text[i..], inAttribute) == old(out.all) + Escape(text, inAttribute)
    {
      ghost var before := out.all;
      var c := text[i];
      assert text[i..][0] == c && text[i..][1..] == text[i + 1..];
      if c == '&' || c == '<' || c == '>' || c < ' ' || c == '"' { out.PutAll(EscapeChar(c, inAttribute)); } else { out.Put(c); assert EscapeChar(c, inAttribute) == [c]; }
      assert out.all + Escape(text[i + 1..], inAttribute) == before + (EscapeChar(c, inAttribute) + Escape(text[i + 1..], inAttribute));
    }
    assert text[n..] == "";
    assert out.all + "" == out.all;
  }

  // Elements that never have anything in them. In HTML all others have an end: a browser reads <p/> as <p>.
  predicate IsVoid(name: string) { Plain.ToLowerAscii(name) in ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"] }

  // Whether it is written as <name/>.
  predicate IsShort(x: Xml, isHtml: bool)
    requires x.Element?
  { |x.children| == 0 && (!isHtml || IsVoid(x.name)) }

  // The text of an element: exactly this, without a line end or a space of our own. Failure("the name a b is not possible") when no text can say it:
  // so a name from a stranger does no harm either. `isHtml`: for a page, <p></p> and <br/>.
  function Write(x: Xml, isHtml: bool := false): (r: Result<string, string>)
    ensures r.Success? ==> IsPossible(x)
  { match ProblemOf(x, isHtml, MaxDepth) case Some(problem) => Failure(problem) case None => Success(Written(if isHtml && HasLostLine(x) then WithLines(x) else x, isHtml)) }

  // A browser leaves out the first line end in these.
  predicate LosesLine(name: string) { Plain.ToLowerAscii(name) in ["pre", "textarea", "listing"] }

  predicate {:tailrecursion} BeginsWithLine(items: seq<Xml>) { if items == [] || items[0].Element? then false else if items[0].text == "" then BeginsWithLine(items[1..]) else items[0].text[0] == '\n' }

  predicate HasLostLine(x: Xml) { x.Element? && ((BeginsWithLine(x.children) && LosesLine(x.name)) || exists child <- x.children :: HasLostLine(child)) }

  // With one more there.
  function WithLines(x: Xml): Xml {
    match x
    case Text(_) => x
    case Element(name, attributes, children) =>
      var isLost := BeginsWithLine(children) && LosesLine(name);
      Element(name, attributes, seq(|children|, k requires 0 <= k < |children| => if k == 0 && isLost then Text("\n" + children[0].text) else WithLines(children[k])))
  }

  // For a file: with <?xml ...?> before it.
  function Document(x: Xml): Result<string, string> { var text :- Write(x); Success("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + text + "\n") }

  // Names are names, no attribute is there twice, and all characters are some that XML has.
  ghost predicate IsPossible(x: Xml) {
    match x
    case Text(t) => AreChars(t)
    case Element(name, attributes, children) =>
      IsName(name) && Toml.AreDistinct(attributes) && (forall k | 0 <= k < |attributes| :: IsName(attributes[k].0) && AreChars(attributes[k].1)) && forall child | child in children :: IsPossible(child)
  }

  // What a browser reads as it stands, so &lt; would be four characters there.
  predicate IsRaw(name: string) { Plain.ToLowerAscii(name) in ["script", "style", "xmp", "iframe", "noembed", "noframes", "plaintext"] }

  predicate IsPlain(x: Xml) { x.Text? && forall c <- x.text :: c != '<' && c != '>' && c != '&' && c != '\r' }

  function ProblemOf(x: Xml, isHtml: bool, depth: nat): (r: Option<string>)
    ensures r.None? ==> IsPossible(x)
    decreases x
  {
    match x
    case Text(t) => if AreChars(t) then None else Some("a text has a character that XML does not have")
    case Element(name, attributes, children) =>
      if depth == 0 then Some("elements are in each other too often")
      else if !IsName(name) then Some("the name " + Plain.Printable(name) + " is not possible")
      else if |attributes| > MaxAttributes then Some("an element has more than 250 attributes")
      else if HasTwice(attributes, 0) then Some("an attribute is there twice")
      else
        match AttributeProblem(attributes, 0)
        case Some(problem) => Some(problem)
        case None =>
          if isHtml && |children| > 0 && IsVoid(name) then Some("nothing can be in a <" + name + "> of a page")
          else if isHtml && IsRaw(name) && exists child <- children :: !IsPlain(child) then Some("a page has no way to write <, >, & or \\r in a <" + name + ">")
          else
            var problemOf := (x: Xml) requires x in children => ProblemOf(x, isHtml, depth - 1);
            var problem := FirstProblem(children, problemOf, 0);
            assert problem.None? ==> forall child | child in children :: IsPossible(child) by {
              if problem.None? { forall child | child in children ensures IsPossible(child) { var k :| 0 <= k < |children| && children[k] == child; assert problemOf(children[k]).None?; } }
            }
            problem
  }

  // An element has few attributes, so each is compared with those behind it.
  predicate HasTwice(attributes: seq<(string, string)>, i: nat)
    requires i <= |attributes|
    ensures !HasTwice(attributes, i) ==> forall j, k | i <= j < k < |attributes| :: attributes[j].0 != attributes[k].0
    decreases |attributes| - i
  { if i + 1 >= |attributes| then false else if IsAgain(attributes, attributes[i].0, i + 1) then true else HasTwice(attributes, i + 1) }

  predicate IsAgain(attributes: seq<(string, string)>, name: string, i: nat)
    requires i <= |attributes|
    ensures !IsAgain(attributes, name, i) ==> forall k | i <= k < |attributes| :: attributes[k].0 != name
    decreases |attributes| - i
  { if i == |attributes| then false else if attributes[i].0 == name then true else IsAgain(attributes, name, i + 1) }

  function AttributeProblem(attributes: seq<(string, string)>, i: nat): (r: Option<string>)
    requires i <= |attributes|
    ensures r.None? ==> forall k | i <= k < |attributes| :: IsName(attributes[k].0) && AreChars(attributes[k].1)
    decreases |attributes| - i
  {
    if i == |attributes| then None
    else if !IsName(attributes[i].0) then Some("the name " + Plain.Printable(attributes[i].0) + " is not possible")
    else if !AreChars(attributes[i].1) then Some("a value has a character that XML does not have")
    else AttributeProblem(attributes, i + 1)
  }

  // A loop: ProblemOf comes as a function.
  function FirstProblem(items: seq<Xml>, problemOf: Xml --> Option<string>, i: nat): (r: Option<string>)
    requires i <= |items| && forall x | x in items :: problemOf.requires(x)
    ensures r.None? ==> forall k | i <= k < |items| :: problemOf(items[k]).None?
    decreases |items| - i
  { if i == |items| then None else (match problemOf(items[i]) case Some(problem) => Some(problem) case None => FirstProblem(items, problemOf, i + 1)) }

  // The text itself.
  function Written(x: Xml, isHtml: bool := false): (r: string)
    decreases x, 0
  {
    match x
    case Text(t) => Escape(t)
    case Element(name, attributes, children) => "<" + (name + (WriteAttributes(attributes) + (if IsShort(x, isHtml) then "/>" else ">" + (WriteAll(children, isHtml) + ("</" + (name + ">"))))))
  } by method {
    var out := new Buffer<char>(256);
    PutXml(out, x, isHtml);
    r := out.Contents();
  }

  ghost function WriteAttributes(attributes: seq<(string, string)>): string {
    if attributes == [] then "" else " " + (attributes[0].0 + ("=\"" + (Escape(attributes[0].1, true) + ("\"" + WriteAttributes(attributes[1..])))))
  }

  ghost function WriteAll(items: seq<Xml>, isHtml: bool): string
    decreases items, 1
  { if items == [] then "" else Written(items[0], isHtml) + WriteAll(items[1..], isHtml) }

  method {:isolate_assertions} PutXml(out: Buffer<char>, x: Xml, isHtml: bool)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Written(x, isHtml)
    decreases x
  {
    match x
    case Text(t) => PutEscaped(out, t, false);
    case Element(name, attributes, children) =>
      ghost var start := out.all;
      out.Put('<');
      out.PutAll(name);
      ghost var all := start + ("<" + name);
      for k := 0 to |attributes|
        invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all + WriteAttributes(attributes[k..]) == all + WriteAttributes(attributes)
      {
        ghost var before := out.all;
        var (key, value) := attributes[k];
        assert attributes[k..][0] == attributes[k] && attributes[k..][1..] == attributes[k + 1..];
        out.Put(' ');
        out.PutAll(key);
        out.PutAll("=\"");
        PutEscaped(out, value, true);
        out.Put('"');
        assert out.all + WriteAttributes(attributes[k + 1..]) == before + (" " + (key + ("=\"" + (Escape(value, true) + ("\"" + WriteAttributes(attributes[k + 1..]))))));
      }
      assert attributes[|attributes|..] == [];
      assert out.all == all + WriteAttributes(attributes);
      ghost var head := out.all;
      if IsShort(x, isHtml) {
        out.PutAll("/>");
        assert out.all == start + ("<" + (name + (WriteAttributes(attributes) + "/>")));
        return;
      }
      out.Put('>');
      for k := 0 to |children|
        invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all + WriteAll(children[k..], isHtml) == head + ">" + WriteAll(children, isHtml)
      {
        ghost var before := out.all;
        assert children[k..][0] == children[k] && children[k..][1..] == children[k + 1..];
        PutXml(out, children[k], isHtml);
        assert out.all + WriteAll(children[k + 1..], isHtml) == before + (Written(children[k], isHtml) + WriteAll(children[k + 1..], isHtml));
      }
      assert children[|children|..] == [];
      assert out.all == head + ">" + WriteAll(children, isHtml);
      out.PutAll("</");
      out.PutAll(name);
      out.Put('>');
      assert out.all == start + ("<" + (name + (WriteAttributes(attributes) + (">" + (WriteAll(children, isHtml) + ("</" + (name + ">")))))));
  }

  // ---------------------------------------------------------------- reading

  type Source = Toml.Source
  type Read<T> = Toml.Read<T>

  function Wrong<T>(message: string, i: uint32): Read<T> { Failure(Toml.Problem(message, i)) }

  predicate Is(s: Source, i: uint32, c: char) { i < |s| as uint32 && s[i] == c }

  predicate Starts(s: Source, i: uint32, t: string)
    requires i as int <= |s| && |t| < 100
  { |s| as uint32 - i >= |t| as uint32 && s[i..i + |t| as uint32] == t }

  predicate IsSpace(c: char) { c == ' ' || c == '\n' || c == '\t' || c == '\r' }

  function Spaces(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && IsSpace(s[i]) then Spaces(s, i + 1) else i }

  function NameEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && IsNameChar(s[i]) then NameEnd(s, i + 1) else i }

  function NameAt(s: Source, i: uint32): (r: Read<string>)
    requires i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  { if i == |s| as uint32 || !IsNameStart(s[i]) then Wrong("expected a name", i) else var end := NameEnd(s, i + 1); Success((s[i..end], end)) }

  // &lt; and the like, and &#233; or &#xE9;.
  function EntityAt(s: Source, i: uint32): (r: Read<char>)
    requires Is(s, i, '&')
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && IsChar(r.value.0)
  {
    if Is(s, i + 1, '#') then
      var isHex := Is(s, i + 2, 'x');
      CodeAt(s, i, if isHex then i + 3 else i + 2, if isHex then 16 else 10, 0, false)
    else if Starts(s, i, "&lt;") then Success(('<', i + 4))
    else if Starts(s, i, "&gt;") then Success(('>', i + 4))
    else if Starts(s, i, "&amp;") then Success(('&', i + 5))
    else if Starts(s, i, "&quot;") then Success(('"', i + 6))
    else if Starts(s, i, "&apos;") then Success(('\'', i + 6))
    else Wrong("only &lt; &gt; &amp; &quot; &apos; and numbers as &#233; are known; a & is written &amp;", i)
  }

  function CodeAt(s: Source, i: uint32, at: uint32, base: uint32, code: uint32, hasDigit: bool): (r: Read<char>)
    requires i < at && i as int < |s| && (base == 10 || base == 16) && code < 0x11_0000
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && IsChar(r.value.0)
    decreases |s| - at as int
  {
    if at >= |s| as uint32 then Wrong("a & has no ;", i)
    else if s[at] == ';' && hasDigit then
      if (code < 0xD800 || 0xE000 <= code) && IsChar(code as char) then Success((code as char, at + 1)) else Wrong("there is no character with this number", i)
    else
      match Toml.HexDigit(s[at])
      case Some(d) => if d < base && code * base + d < 0x11_0000 then CodeAt(s, i, at + 1, base, code * base + d, true) else Wrong("there is no character with this number", i)
      case None => Wrong("a & has no ;", i)
  }

  // Up to the closing quote; line ends and tabs become spaces.
  function ValueAt(s: Source, i: uint32, start: uint32, quote: char, done: string): (r: Read<string>)
    requires start <= i && i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Wrong("a value has no closing quote", start)
    else
      var c := s[i];
      if c == quote then Success((done + s[start..i], i + 1))
      else if c == '&' then var (e, next) :- EntityAt(s, i); ValueAt(s, next, next, quote, done + s[start..i] + [e])
      else if c == '\r' || c == '\n' || c == '\t' then var next := if c == '\r' && Is(s, i + 1, '\n') then i + 2 else i + 1; ValueAt(s, next, next, quote, done + s[start..i] + " ")
      else if c == '<' then Wrong("a < in a value is written &lt;", i)
      else if !IsChar(c) then Wrong("a character that XML does not have", i)
      else ValueAt(s, i + 1, start, quote, done)
  }

  // Up to the > or / of the element.
  function AttributesAt(s: Source, i: uint32, found: seq<(string, string)>): (r: Read<seq<(string, string)>>)
    requires i as int <= |s|
    ensures r.Success? ==> i <= r.value.1 && r.value.1 as int < |s| && (s[r.value.1] == '>' || s[r.value.1] == '/')
    decreases |s| - i as int
  {
    var j := Spaces(s, i);
    if j == |s| as uint32 then Wrong("an element has no >", i)
    else if s[j] == '>' || s[j] == '/' then Success((found, j))
    else if j == i then Wrong("expected a space, or the > of the element", i)
    else
      var (name, end) :- NameAt(s, j);
      var equals := Spaces(s, end);
      if !Is(s, equals, '=') then Wrong("an attribute is name=\"value\"", j)
      else
        var quote := Spaces(s, equals + 1);
        if !Is(s, quote, '"') && !Is(s, quote, '\'') then Wrong("a value needs quotes", quote)
        else
          var (value, next) :- ValueAt(s, quote + 1, quote + 1, s[quote], "");
          if |found| >= MaxAttributes then Wrong("an element has more than 250 attributes", j)
          else if Toml.PlaceOf(found, name).Some? then Wrong(name + " is there twice", j)
          else AttributesAt(s, next, found + [(name, value)])
  }

  // Where `t` begins next.
  function Next(s: Source, i: uint32, t: string): (r: Option<uint32>)
    requires i as int <= |s| && 0 < |t| < 100
    ensures r.Some? ==> i <= r.value && r.value as int + |t| <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 then None else if s[i] == t[0] && Starts(s, i, t) then Some(i) else Next(s, i + 1, t) }

  // Behind a <!-- comment -->, or an <? instruction ?>. None: neither is here.
  function RemarkEnd(s: Source, i: uint32): (r: Result<Option<uint32>, Toml.Problem>)
    requires i as int <= |s|
    ensures r.Success? && r.value.Some? ==> i < r.value.value && r.value.value as int <= |s|
  {
    if Starts(s, i, "<!--") then
      match Next(s, i + 4, "--")
      case Some(j) => if Is(s, j + 2, '>') then (if AreChars(s[i + 4..j]) then Success(Some(j + 3)) else Failure(Toml.Problem("a comment has a character that XML does not have", i))) else Failure(Toml.Problem("a comment has -- in it", j))
      case None => Failure(Toml.Problem("a comment has no -->", i))
    else if Starts(s, i, "<?") then
      var (name, end) :- NameAt(s, i + 2);
      if Plain.ToLowerAscii(name) == "xml" then Failure(Toml.Problem("<?xml ?> is only at the very start", i))
      else if !(Starts(s, end, "?>") || (end as int < |s| && IsSpace(s[end]))) then Failure(Toml.Problem("expected ?>", end))
      else
        match Next(s, end, "?>")
        case Some(j) => if AreChars(s[end..j]) then Success(Some(j + 2)) else Failure(Toml.Problem("a <? ?> has a character that XML does not have", i))
        case None => Failure(Toml.Problem("a <? has no ?>", i))
    else Success(None)
  }

  function WithText(items: seq<Xml>, text: string): seq<Xml> { if text == "" then items else items + [Text(text)] }

  // Line ends as \n.
  function Usual(text: string): string { if '\r' in text then Plain.Replace(Plain.Replace(text, "\r\n", "\n"), "\r", "\n") else text }

  // What reads an element. The content of another one gets it as a function, so it is read by a loop: only elements in each other need the stack.
  type Reader = uint32 --> Read<Xml>

  ghost predicate Reads(s: Source, read: Reader) { forall i: uint32 | Is(s, i, '<') :: read.requires(i) && (read(i).Success? ==> i < read(i).value.1 && read(i).value.1 as int <= |s|) }

  function Elements(s: Source, depth: nat): (r: Reader)
    ensures Reads(s, r) && forall i: uint32 | Is(s, i, '<') :: r(i) == ElementAt(s, i, depth)
    decreases depth, 1
  { (i: uint32) requires Is(s, i, '<') => ElementAt(s, i, depth) }

  // What is in an element, up to its "</". The text since the last element is done + s[start..i].
  function ContentAt(s: Source, i: uint32, start: uint32, done: string, items: seq<Xml>, read: Reader): (r: Read<seq<Xml>>)
    requires start <= i && i as int <= |s| && Reads(s, read)
    ensures r.Success? ==> i <= r.value.1 && r.value.1 as int < |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Wrong("an element is not closed", i)
    else
      var c := s[i];
      if c == '<' then
        if Is(s, i + 1, '/') then Success((WithText(items, done + s[start..i]), i))
        else if Is(s, i + 1, '!') && Starts(s, i, "<![CDATA[") then
          match Next(s, i + 9, "]]>")
          case Some(j) => ContentAt(s, j + 3, j + 3, done + s[start..i] + Usual(s[i + 9..j]), items, read)
          case None => Wrong("a <![CDATA[ has no ]]>", i)
        else if Is(s, i + 1, '!') || Is(s, i + 1, '?') then
          var end :- RemarkEnd(s, i);
          (match end case Some(next) => ContentAt(s, next, next, done + s[start..i], items, read) case None => Wrong("a < is written &lt;", i))
        else
          var (x, next) :- read(i);
          ContentAt(s, next, next, "", WithText(items, done + s[start..i]) + [x], read)
      else if c == '&' then var (e, next) :- EntityAt(s, i); ContentAt(s, next, next, done + s[start..i] + [e], items, read)
      else if c == '\r' then var next := if Is(s, i + 1, '\n') then i + 2 else i + 1; ContentAt(s, next, next, done + s[start..i] + "\n", items, read)
      else if !IsChar(c) then Wrong("a character that XML does not have", i)
      else if c == ']' && Starts(s, i, "]]>") then Wrong("]]> in a text is written ]]&gt;", i)
      else ContentAt(s, i + 1, start, done, items, read)
  }

  function ElementAt(s: Source, i: uint32, depth: nat): (r: Read<Xml>)
    requires Is(s, i, '<')
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && r.value.0.Element?
    decreases depth, 0
  {
    if depth == 0 then Wrong("elements are in each other too often", i)
    else
      var (name, end) :- NameAt(s, i + 1);
      var (attributes, next) :- AttributesAt(s, end, []);
      if s[next] == '/' then (if Is(s, next + 1, '>') then Success((Element(name, attributes, []), next + 2)) else Wrong("expected />", next))
      else
        var (children, close) :- ContentAt(s, next + 1, next + 1, "", [], Elements(s, depth - 1));
        var last := close + 2 + |name| as uint32;
        if last as int > |s| || s[close + 2..last] != name || (last as int < |s| && IsNameChar(s[last])) then Wrong("expected </" + name + ">", close)
        else var after := Spaces(s, last); if Is(s, after, '>') then Success((Element(name, attributes, children), after + 1)) else Wrong("expected </" + name + ">", close)
  }

  // Spaces, remarks, and a <!DOCTYPE ...>, which says nothing here. `mayHaveType`: it can only come before the element.
  function Around(s: Source, i: uint32, mayHaveType: bool): (r: Result<uint32, Toml.Problem>)
    requires i as int <= |s|
    ensures r.Success? ==> i <= r.value && r.value as int <= |s|
    decreases |s| - i as int
  {
    var j := Spaces(s, i);
    var end :- RemarkEnd(s, j);
    match end
    case Some(next) => Around(s, next, mayHaveType)
    case None =>
      if mayHaveType && Starts(s, j, "<!DOCTYPE") then
        match TypeEnd(s, j + 9, ' ')
        case Some(next) => Around(s, next, false)
        case None => Failure(Toml.Problem("a <!DOCTYPE that declares something is not read: that is how XML reaches files and fills memory", j))
      else Success(j)
  }

  function TypeEnd(s: Source, i: uint32, quote: char): (r: Option<uint32>)
    requires i as int <= |s|
    ensures r.Some? ==> i < r.value && r.value as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then None
    else if quote != ' ' then TypeEnd(s, i + 1, if s[i] == quote then ' ' else quote)
    else if s[i] == '[' then None
    else if s[i] == '>' then Some(i + 1)
    else TypeEnd(s, i + 1, if s[i] == '"' || s[i] == '\'' then s[i] else ' ')
  }

  // Behind <?xml version="1.0" ...?>. What it says of the encoding is no longer of use: this is text already.
  function Declaration(s: Source, i: uint32): (r: Result<uint32, Toml.Problem>)
    requires i as int <= |s|
    ensures r.Success? ==> i <= r.value && r.value as int <= |s|
  {
    if !Starts(s, i, "<?xml") || i as int + 5 == |s| || !IsSpace(s[i + 5]) then Success(i)
    else
      var j := Spaces(s, i + 5);
      if !Starts(s, j, "version") then Failure(Toml.Problem("expected version=\"1.0\"", j))
      else
        match Next(s, j, "?>")
        case Some(end) => Success(end + 2)
        case None => Failure(Toml.Problem("a <? has no ?>", i))
  }

  function Whole(s: Source, start: uint32): (r: Result<Xml, Toml.Problem>)
    requires start as int <= |s|
    ensures r.Success? ==> r.value.Element?
  {
    var begin :- Declaration(s, start);
    var i :- Around(s, begin, true);
    if !Is(s, i, '<') then Failure(Toml.Problem("expected an element", i))
    else
      var (x, next) :- ElementAt(s, i, MaxDepth);
      var end :- Around(s, next, false);
      if end as int < |s| then Failure(Toml.Problem("expected the end: there is one element around all others", end)) else Success(x)
  }

  // The element of the text. Failure("line 3: expected </a>").
  function Parse(s: string): (r: Result<Xml, string>)
    ensures r.Success? ==> r.value.Element?
  {
    if |s| >= 0x7FFF_FFF0 then Failure("the text is too long")
    else
      match Whole(s, if s != "" && s[0] == '\U{FEFF}' then 1 else 0)
      case Success(x) => Success(x)
      case Failure(problem) => Failure(Toml.LineAt(s, problem.at as nat) + problem.message)
  }

  // ---------------------------------------------------------------- lemmas: what is written is read back

  // The text from i on is a, and then the rest.
  lemma Skip(s: Source, i: nat, a: string, rest: string)
    requires i <= |s| && s[i..] == a + rest
    ensures i + |a| <= |s| && s[i + |a|..] == rest && s[i..i + |a|] == a && (a != "" ==> s[i] == a[0]) && (|a| > 1 ==> s[i + 1] == a[1])
  {
    assert |s[i..]| == |a| + |rest|;
    assert s[i..][..|a|] == a && s[i..][|a|..] == rest;
    if a != "" { assert s[i..][0] == a[0]; }
    if |a| > 1 { assert s[i..][1] == a[1]; }
  }

  lemma FirstOf(s: Source, i: nat, rest: string)
    requires i <= |s| && s[i..] == rest
    ensures |s| == i + |rest| && (rest != "" ==> s[i] == rest[0]) && (|rest| > 1 ==> s[i + 1] == rest[1])
  { Skip(s, i, rest, ""); assert rest + "" == rest; }

  lemma NameIs(s: Source, i: uint32, name: string, k: nat, rest: string)
    requires i as int + |name| <= |s| && k <= |name| && s[i..] == name + rest && (forall j | 0 <= j < |name| :: IsNameChar(name[j])) && rest != "" && !IsNameChar(rest[0])
    ensures NameEnd(s, i + k as uint32) as int == i as int + |name|
    decreases |name| - k
  {
    Skip(s, i as nat, name, rest);
    if k < |name| { assert s[i as int + k] == name[k] by { assert s[i..][k] == name[k]; } NameIs(s, i, name, k + 1, rest); }
    else { FirstOf(s, i as nat + |name|, rest); }
  }

  lemma NameRead(s: Source, i: uint32, name: string, rest: string)
    requires i as int <= |s| && s[i..] == name + rest && IsName(name) && rest != "" && !IsNameChar(rest[0])
    ensures i as int + |name| < |s| && NameAt(s, i) == Success((name, i + |name| as uint32))
  {
    Skip(s, i as nat, name, rest);
    FirstOf(s, i as nat + |name|, rest);
    NameIs(s, i, name, 1, rest);
  }

  // Names of characters differ in their second letter.
  lemma SecondOf(s: Source, i: uint32, text: string)
    requires i as int <= |s| && 1 < |text| < 100 && Starts(s, i, text)
    ensures i as int + 1 < |s| && s[i as int + 1] == text[1]
  { assert s[i as int..i as int + |text|] == text; assert s[i as int..i as int + |text|][1] == s[i as int + 1]; }

  // What stands for a character is read as that character.
  lemma {:isolate_assertions} EntityIs(s: Source, i: uint32, c: char, inAttribute: bool, rest: string)
    requires i as int <= |s| && s[i..] == EscapeChar(c, inAttribute) + rest && EscapeChar(c, inAttribute) != [c]
    ensures EntityAt(s, i) == Success((c, i + |EscapeChar(c, inAttribute)| as uint32))
  {
    var e := EscapeChar(c, inAttribute);
    Skip(s, i as nat, e, rest);
    assert forall k | 0 <= k < |e| :: s[i as int + k] == e[k] by { forall k | 0 <= k < |e| ensures s[i as int + k] == e[k] { assert s[i..i as int + |e|][k] == e[k]; } }
    if c == '&' { assert !Starts(s, i, "&lt;") by { assert s[i + 1] == 'a'; } assert !Starts(s, i, "&gt;") by { assert s[i + 1] == 'a'; } assert Starts(s, i, "&amp;"); }
    else if c == '<' { assert Starts(s, i, "&lt;"); }
    else if c == '>' { assert !Starts(s, i, "&lt;") by { assert s[i + 1] == 'g'; } assert Starts(s, i, "&gt;"); }
    else if c == '"' {
      assert s[i + 1] == 'q';
      assert !Starts(s, i, "&lt;") && !Starts(s, i, "&gt;") && !Starts(s, i, "&amp;") by {
        if Starts(s, i, "&lt;") { SecondOf(s, i, "&lt;"); } if Starts(s, i, "&gt;") { SecondOf(s, i, "&gt;"); } if Starts(s, i, "&amp;") { SecondOf(s, i, "&amp;"); }
      }
      assert Starts(s, i, "&quot;");
    }
    else if c == '\t' { assert s[i + 1] == '#' && s[i + 2] == '9' && s[i + 3] == ';'; assert CodeAt(s, i, i + 3, 10, 9, true) == Success(('\t', i + 4)); }
    else {
      var d: uint32 := if c == '\r' then 3 else 0;
      assert s[i + 1] == '#' && s[i + 2] == '1' && s[i + 4] == ';' && Toml.HexDigit(s[i + 3]) == Some(d);
      assert CodeAt(s, i, i + 4, 10, 10 + d, true) == Success((c, i + 5));
      assert CodeAt(s, i, i + 3, 10, 1, true) == CodeAt(s, i, i + 4, 10, 10 + d, true);
    }
  }

  lemma EscapeStep(text: string, inAttribute: bool, rest: string)
    requires text != ""
    ensures Escape(text, inAttribute) + rest == EscapeChar(text[0], inAttribute) + (Escape(text[1..], inAttribute) + rest)
  {}

  lemma {:isolate_assertions} ValueIs(s: Source, i: uint32, start: uint32, done: string, text: string, rest: string)
    requires start <= i && i as int <= |s| && s[i..] == Escape(text, true) + ("\"" + rest) && AreChars(text)
    ensures i as int + |Escape(text, true)| < |s| && ValueAt(s, i, start, '"', done) == Success((done + s[start..i] + text, i + |Escape(text, true)| as uint32 + 1))
    decreases |text|
  {
    if text == "" {
      FirstOf(s, i as nat, "\"" + rest);
      assert done + s[start..i] + text == done + s[start..i];
    } else {
      var c, more := text[0], text[1..];
      var e := EscapeChar(c, true);
      EscapeStep(text, true, "\"" + rest);
      Skip(s, i as nat, e, Escape(more, true) + ("\"" + rest));
      var next := i + |e| as uint32;
      assert AreChars(more) by { forall k | 0 <= k < |more| ensures IsChar(more[k]) { assert more[k] == text[k + 1]; } }
      if e == [c] {
        ValueIs(s, next, start, done, more, rest);
        assert done + s[start..next] + more == done + s[start..i] + text by { assert s[start..next] == s[start..i] + [c]; assert text == [c] + more; }
      } else {
        EntityIs(s, i, c, true, Escape(more, true) + ("\"" + rest));
        ValueIs(s, next, next, done + s[start..i] + [c], more, rest);
        assert s[next..next] == "";
        assert done + s[start..i] + [c] + "" + more == done + s[start..i] + text by { assert text == [c] + more; }
      }
    }
  }

  // One attribute, and the place behind it.
  lemma {:isolate_assertions} AttributeIs(s: Source, i: uint32, found: seq<(string, string)>, name: string, value: string, tail: string) returns (next: uint32)
    requires i as int <= |s| && s[i..] == " " + (name + ("=" + ("\"" + (Escape(value, true) + ("\"" + tail)))))
    requires IsName(name) && AreChars(value) && |found| < MaxAttributes && forall k | 0 <= k < |found| :: found[k].0 != name
    ensures next as int == i as int + 4 + |name| + |Escape(value, true)| <= |s| && s[next..] == tail
    ensures AttributesAt(s, i, found) == AttributesAt(s, next, found + [(name, value)])
  {
    hide AttributesAt, ValueAt, NameAt, Escape;
    var value_ := Escape(value, true);
    Skip(s, i as nat, " ", name + ("=" + ("\"" + (value_ + ("\"" + tail)))));
    var j := i + 1;
    assert s[j] == name[0] by { FirstOf(s, j as nat, name + ("=" + ("\"" + (value_ + ("\"" + tail))))); }
    assert Spaces(s, j) == j;
    assert Spaces(s, i) == j;
    NameRead(s, j, name, "=" + ("\"" + (value_ + ("\"" + tail))));
    Skip(s, j as nat, name, "=" + ("\"" + (value_ + ("\"" + tail))));
    var equals := j + |name| as uint32;
    Skip(s, equals as nat, "=", "\"" + (value_ + ("\"" + tail)));
    assert Spaces(s, equals) == equals;
    var quote := equals + 1;
    Skip(s, quote as nat, "\"", value_ + ("\"" + tail));
    assert Spaces(s, quote) == quote;
    ValueIs(s, quote + 1, quote + 1, "", value, tail);
    assert "" + s[quote + 1..quote + 1] + value == value;
    Skip(s, quote as nat + 1, value_, "\"" + tail);
    Skip(s, quote as nat + 1 + |value_|, "\"", tail);
    next := quote + 2 + |value_| as uint32;
    NotThere(found, name);
    OneStep(s, i, found, name, value, equals, next);
  }

  lemma NotThere(found: seq<(string, string)>, name: string)
    requires forall k | 0 <= k < |found| :: found[k].0 != name
    ensures Toml.PlaceOf(found, name).None?
  {
    if Toml.PlaceOf(found, name).Some? { var p := Toml.PlaceOf(found, name).value; assert found[p].0 == name; }
  }

  // What AttributesAt does when all its parts are known.
  lemma OneStep(s: Source, i: uint32, found: seq<(string, string)>, name: string, value: string, equals: uint32, next: uint32)
    requires i as int + 1 < equals as int && equals as int + 2 < next as int <= |s| && s[i] == ' ' && Spaces(s, i) == i + 1 && s[i + 1] != '>' && s[i + 1] != '/'
    requires NameAt(s, i + 1) == Success((name, equals)) && Spaces(s, equals) == equals && s[equals] == '=' && Spaces(s, equals + 1) == equals + 1 && s[equals + 1] == '"'
    requires ValueAt(s, equals + 2, equals + 2, '"', "") == Success((value, next)) && Toml.PlaceOf(found, name).None? && |found| < MaxAttributes
    ensures AttributesAt(s, i, found) == AttributesAt(s, next, found + [(name, value)])
  {}

  lemma NoAttributes(s: Source, i: uint32, found: seq<(string, string)>, rest: string)
    requires i as int <= |s| && s[i..] == rest && rest != "" && (rest[0] == '>' || rest[0] == '/')
    ensures i as int < |s| && AttributesAt(s, i, found) == Success((found, i))
  { FirstOf(s, i as nat, rest); }

  lemma {:isolate_assertions} AttributesAre(s: Source, i: uint32, found: seq<(string, string)>, all: seq<(string, string)>, rest: string)
    requires i as int <= |s| && s[i..] == WriteAttributes(all) + rest && rest != "" && (rest[0] == '>' || rest[0] == '/')
    requires Toml.AreDistinct(found + all) && |found| + |all| <= MaxAttributes && forall k | 0 <= k < |all| :: IsName(all[k].0) && AreChars(all[k].1)
    ensures i as int + |WriteAttributes(all)| < |s| && AttributesAt(s, i, found) == Success((found + all, i + |WriteAttributes(all)| as uint32))
    decreases |all|
  {
    hide AttributesAt;
    if all == [] {
      assert WriteAttributes(all) + rest == rest && found + all == found;
      NoAttributes(s, i, found, rest);
    } else {
      var (name, value) := all[0];
      var tail := WriteAttributes(all[1..]) + rest;
      AttributeText(all, rest);
      assert forall k | 0 <= k < |found| :: found[k].0 != name by {
        forall k | 0 <= k < |found| ensures found[k].0 != name { assert (found + all)[k].0 != (found + all)[|found|].0; }
      }
      var next := AttributeIs(s, i, found, name, value, tail);
      assert found + [(name, value)] + all[1..] == found + all;
      AttributesAre(s, next, found + [(name, value)], all[1..], rest);
      hide *;
      var end := next + |WriteAttributes(all[1..])| as uint32;
      assert i as int + |WriteAttributes(all)| == end as int < |s|;
      assert AttributesAt(s, i, found) == AttributesAt(s, next, found + [(name, value)]) == Success((found + [(name, value)] + all[1..], end));
    }
  }

  lemma AttributeText(all: seq<(string, string)>, rest: string)
    requires all != []
    ensures WriteAttributes(all) + rest == " " + (all[0].0 + ("=" + ("\"" + (Escape(all[0].1, true) + ("\"" + (WriteAttributes(all[1..]) + rest))))))
    ensures |WriteAttributes(all)| == 4 + |all[0].0| + |Escape(all[0].1, true)| + |WriteAttributes(all[1..])|
  { assert "=\"" == "=" + "\""; }

  // Reading a text goes on behind it, with the text in done + s[start..i].
  lemma {:isolate_assertions} TextIs(s: Source, i: uint32, start: uint32, done: string, items: seq<Xml>, read: Reader, text: string, rest: string) returns (start_: uint32, done_: string)
    requires start <= i && i as int <= |s| && s[i..] == Escape(text) + rest && Reads(s, read) && AreChars(text) && rest != "" && rest[0] == '<'
    ensures i as int + |Escape(text)| <= |s| && start_ <= i + |Escape(text)| as uint32 && done_ + s[start_..i + |Escape(text)| as uint32] == done + s[start..i] + text
    ensures ContentAt(s, i, start, done, items, read) == ContentAt(s, i + |Escape(text)| as uint32, start_, done_, items, read)
    decreases |text|
  {
    if text == "" { start_, done_ := start, done; assert done + s[start..i] + text == done + s[start..i]; }
    else {
      var c, more := text[0], text[1..];
      var e := EscapeChar(c, false);
      EscapeStep(text, false, rest);
      Skip(s, i as nat, e, Escape(more) + rest);
      var next := i + |e| as uint32;
      assert AreChars(more) by { forall k | 0 <= k < |more| ensures IsChar(more[k]) { assert more[k] == text[k + 1]; } }
      assert text == [c] + more;
      if e == [c] {
        assert c != '<' && c != '&' && c != '\r';
        assert !(c == ']' && Starts(s, i, "]]>")) by {
          if c == ']' && Starts(s, i, "]]>") { NoEnd(s, next, more, rest); assert s[i..i + 3][1] == ']' && s[i..i + 3][2] == '>'; assert s[i + 1] == ']' && s[i + 2] == '>'; }
        }
        start_, done_ := TextIs(s, next, start, done, items, read, more, rest);
        assert s[start..next] == s[start..i] + [c];
        assert done + s[start..next] + more == done + s[start..i] + text;
      } else {
        EntityIs(s, i, c, false, Escape(more) + rest);
        start_, done_ := TextIs(s, next, next, done + s[start..i] + [c], items, read, more, rest);
        assert s[next..next] == "";
        assert done + s[start..i] + [c] + "" + more == done + s[start..i] + text;
      }
    }
  }

  // No "]>" in what is written.
  lemma NoEnd(s: Source, i: uint32, text: string, rest: string)
    requires i as int <= |s| && s[i..] == Escape(text) + rest && rest != "" && rest[0] == '<'
    ensures !(i as int + 1 < |s| && s[i] == ']' && s[i + 1] == '>')
  {
    if text == "" { FirstOf(s, i as nat, rest); }
    else {
      EscapeStep(text, false, rest);
      var e := EscapeChar(text[0], false);
      Skip(s, i as nat, e, Escape(text[1..]) + rest);
      if text[0] == ']' {
        assert e == "]";
        if text[1..] == "" { FirstOf(s, i as nat + 1, rest); }
        else { EscapeStep(text[1..], false, rest); Skip(s, i as nat + 1, EscapeChar(text[1], false), Escape(text[1..][1..]) + rest); }
      }
    }
  }

  lemma {:isolate_assertions} ContentIs(s: Source, i: uint32, start: uint32, done: string, items: seq<Xml>, all: seq<Xml>, rest: string, depth: nat, isHtml: bool)
    requires start <= i && i as int <= |s| && s[i..] == WriteAll(all, isHtml) + ("</" + rest) && AreRight(all, depth) && depth <= MaxDepth
    requires done + s[start..i] != "" && all != [] ==> all[0].Element?
    ensures i as int + |WriteAll(all, isHtml)| < |s| && ContentAt(s, i, start, done, items, Elements(s, depth)) == Success((WithText(items, done + s[start..i]) + all, i + |WriteAll(all, isHtml)| as uint32))
    decreases all, 1
  {
    hide WithText, ContentAt, ElementAt, Escape;
    if all == [] { ContentEnds(s, i, start, done, items, rest, depth); assert WithText(items, done + s[start..i]) + all == WithText(items, done + s[start..i]); }
    else {
      var x, more := all[0], all[1..];
      var tail := WriteAll(more, isHtml) + ("</" + rest);
      assert s[i..] == Written(x, isHtml) + tail;
      Skip(s, i as nat, Written(x, isHtml), tail);
      var next := i + |Written(x, isHtml)| as uint32;
      var before := done + s[start..i];
      var read, end := Elements(s, depth), i as int + |WriteAll(all, isHtml)|;
      assert end == next as int + |WriteAll(more, isHtml)|;
      match x
      case Text(t) =>
        assert Written(x, isHtml) == Escape(t);
        BeginsWithTag(more, "</" + rest, isHtml);
        var start_, done_ := TextIs(s, i, start, done, items, Elements(s, depth), t, tail);
        ContentIs(s, next, start_, done_, items, more, rest, depth, isHtml);
        assert ContentAt(s, i, start, done, items, read) == ContentAt(s, next, start_, done_, items, read);
        TextFirst(items, before, all);
        assert done_ + s[start_..next] == before + t;
        assert ContentAt(s, i, start, done, items, Elements(s, depth)) == Success((WithText(items, done + s[start..i]) + all, i + |WriteAll(all, isHtml)| as uint32));
      case Element(_, _, _) =>
        ElementIs(s, i, x, tail, depth, isHtml);
        AfterElement(s, i, start, done, items, read, x, next);
        ContentIs(s, next, next, "", WithText(items, before) + [x], more, rest, depth, isHtml);
        assert "" + s[next..next] == "";
        ElementFirst(WithText(items, before), all);
        assert ContentAt(s, i, start, done, items, Elements(s, depth)) == Success((WithText(items, done + s[start..i]) + all, i + |WriteAll(all, isHtml)| as uint32));
    }
  }

  lemma ContentEnds(s: Source, i: uint32, start: uint32, done: string, items: seq<Xml>, rest: string, depth: nat)
    requires start <= i && i as int <= |s| && s[i..] == "</" + rest
    ensures i as int < |s| && ContentAt(s, i, start, done, items, Elements(s, depth)) == Success((WithText(items, done + s[start..i]), i))
  { Skip(s, i as nat, "</", rest); }

  lemma AfterElement(s: Source, i: uint32, start: uint32, done: string, items: seq<Xml>, read: Reader, x: Xml, next: uint32)
    requires start <= i && i as int <= |s| && Reads(s, read) && Is(s, i, '<') && !Is(s, i + 1, '/') && !Is(s, i + 1, '!') && !Is(s, i + 1, '?')
    requires read(i) == Success((x, next))
    ensures ContentAt(s, i, start, done, items, read) == ContentAt(s, next, next, "", WithText(items, done + s[start..i]) + [x], read)
  {}

  lemma TextFirst(items: seq<Xml>, before: string, all: seq<Xml>)
    requires all != [] && all[0].Text? && all[0].text != "" && before == ""
    ensures WithText(items, before + all[0].text) + all[1..] == WithText(items, before) + all
  { assert before + all[0].text == all[0].text; assert items + [all[0]] + all[1..] == items + all; }

  lemma ElementFirst(items: seq<Xml>, all: seq<Xml>)
    requires all != []
    ensures WithText(items + [all[0]], "") + all[1..] == items + all
  {}

  // After a text comes an element, or the end.
  lemma BeginsWithTag(all: seq<Xml>, rest: string, isHtml: bool)
    requires rest != "" && rest[0] == '<' && (all != [] ==> all[0].Element?)
    ensures (WriteAll(all, isHtml) + rest)[0] == '<'
  { if all != [] { assert Written(all[0], isHtml)[0] == '<'; } }

  ghost function Inside(x: Xml, isHtml: bool): string
    requires x.Element?
  { if IsShort(x, isHtml) then "/>" else ">" + (WriteAll(x.children, isHtml) + ("</" + (x.name + ">"))) }

  lemma AllAttributes(s: Source, i: uint32, all: seq<(string, string)>, rest: string)
    requires i as int <= |s| && s[i..] == WriteAttributes(all) + rest && rest != "" && (rest[0] == '>' || rest[0] == '/')
    requires Toml.AreDistinct(all) && |all| <= MaxAttributes && forall k | 0 <= k < |all| :: IsName(all[k].0) && AreChars(all[k].1)
    ensures i as int + |WriteAttributes(all)| < |s| && AttributesAt(s, i, []) == Success((all, i + |WriteAttributes(all)| as uint32))
  {
    hide *;
    assert [] + all == all;
    AttributesAre(s, i, [], all, rest);
  }

  lemma OpeningText(x: Xml, rest: string, isHtml: bool)
    requires x.Element?
    ensures Written(x, isHtml) + rest == "<" + (x.name + (WriteAttributes(x.attributes) + (Inside(x, isHtml) + rest)))
    ensures var inside := Inside(x, isHtml) + rest; |inside| > 0 && inside[0] == (if IsShort(x, isHtml) then '/' else '>') && (WriteAttributes(x.attributes) + inside)[0] == (if x.attributes == [] then inside[0] else ' ')
  { assert Written(x, isHtml) == "<" + (x.name + (WriteAttributes(x.attributes) + Inside(x, isHtml))); }

  // The name and the attributes of an element, and the place behind them.
  lemma {:isolate_assertions} OpeningIs(s: Source, i: uint32, x: Xml, rest: string, depth: nat, isHtml: bool) returns (next: uint32)
    requires i as int <= |s| && x.Element? && s[i..] == Written(x, isHtml) + rest && IsRight(x, depth)
    ensures Is(s, i, '<') && !Is(s, i + 1, '/') && !Is(s, i + 1, '!') && !Is(s, i + 1, '?')
    ensures next as int == i as int + 1 + |x.name| + |WriteAttributes(x.attributes)| <= |s| && s[next..] == Inside(x, isHtml) + rest
    ensures NameAt(s, i + 1) == Success((x.name, i + 1 + |x.name| as uint32)) && AttributesAt(s, i + 1 + |x.name| as uint32, []) == Success((x.attributes, next))
  {
    hide Write, Inside, WriteAttributes, AttributesAt;
    var name, written, tail := x.name, WriteAttributes(x.attributes), Inside(x, isHtml) + rest;
    OpeningText(x, rest, isHtml);
    Skip(s, i as nat, "<", name + (written + tail));
    FirstOf(s, i as nat + 1, name + (written + tail));
    NameRead(s, i + 1, name, written + tail);
    Skip(s, i as nat + 1, name, written + tail);
    var end := i + 1 + |name| as uint32;
    assert Toml.AreDistinct(x.attributes) && |x.attributes| <= MaxAttributes && forall k | 0 <= k < |x.attributes| :: IsName(x.attributes[k].0) && AreChars(x.attributes[k].1) by { reveal IsRight; }
    AllAttributes(s, end, x.attributes, tail);
    Skip(s, end as nat, written, tail);
    next := end + |written| as uint32;
  }

  lemma {:isolate_assertions} ClosingIs(s: Source, close: uint32, name: string, rest: string)
    requires close as int <= |s| && s[close..] == "</" + (name + (">" + rest)) && IsName(name)
    ensures var last := close as int + 2 + |name|; last < |s| && s[close + 2..last] == name && s[last] == '>' && Spaces(s, last as uint32) as int == last
  {
    Skip(s, close as nat, "</", name + (">" + rest));
    Skip(s, close as nat + 2, name, ">" + rest);
    Skip(s, close as nat + 2 + |name|, ">", rest);
  }

  lemma {:isolate_assertions} ElementIs(s: Source, i: uint32, x: Xml, rest: string, depth: nat, isHtml: bool)
    requires i as int <= |s| && x.Element? && s[i..] == Written(x, isHtml) + rest && IsRight(x, depth) && depth <= MaxDepth
    ensures i as int + |Written(x, isHtml)| <= |s| && Is(s, i, '<') && !Is(s, i + 1, '/') && !Is(s, i + 1, '!') && !Is(s, i + 1, '?')
    ensures ElementAt(s, i, depth) == Success((x, i + |Written(x, isHtml)| as uint32))
    decreases x, 0
  {
    hide ElementAt, ContentAt, AttributesAt, NameAt, WriteAttributes, WriteAll;
    Skip(s, i as nat, Written(x, isHtml), rest);
    var next := OpeningIs(s, i, x, rest, depth, isHtml);
    var end := i + |Written(x, isHtml)| as uint32;
    assert next as int + |Inside(x, isHtml)| == end as int by { Lengths(x, isHtml); }
    if IsShort(x, isHtml) {
      Skip(s, next as nat, "/>", rest);
      EmptyElement(s, i, x, depth, next);
    } else {
      var close := InsideIs(s, next, x, rest, depth, isHtml);
      FullElement(s, i, x, depth, next, close);
    }
  }

  lemma Lengths(x: Xml, isHtml: bool)
    requires x.Element?
    ensures |Written(x, isHtml)| == 1 + |x.name| + |WriteAttributes(x.attributes)| + |Inside(x, isHtml)|
    ensures !IsShort(x, isHtml) ==> |Inside(x, isHtml)| == 1 + |WriteAll(x.children, isHtml)| + 2 + |x.name| + 1
  {}

  lemma {:isolate_assertions} InsideIs(s: Source, next: uint32, x: Xml, rest: string, depth: nat, isHtml: bool) returns (close: uint32)
    requires next as int <= |s| && x.Element? && !IsShort(x, isHtml) && s[next..] == Inside(x, isHtml) + rest && IsRight(x, depth) && depth <= MaxDepth
    ensures next as int < |s| && s[next] == '>' && ContentAt(s, next + 1, next + 1, "", [], Elements(s, depth - 1)) == Success((x.children, close))
    ensures close as int == next as int + 1 + |WriteAll(x.children, isHtml)| && close as int + 2 + |x.name| < |s|
    ensures var last := close + 2 + |x.name| as uint32; s[close + 2..last] == x.name && s[last] == '>' && Spaces(s, last) == last
    decreases x.children, 2
  {
    var after := x.name + (">" + rest);
    var written := WriteAll(x.children, isHtml);
    InsideText(x, rest, isHtml);
    Skip(s, next as nat, ">", written + ("</" + after));
    assert "" + s[next + 1..next + 1] == "";
    ContentIs(s, next + 1, next + 1, "", [], x.children, after, depth - 1, isHtml);
    assert WithText([], "") + x.children == x.children;
    Skip(s, next as nat + 1, written, "</" + after);
    close := next + 1 + |written| as uint32;
    ClosingIs(s, close, x.name, rest);
  }

  // What ElementAt does when all its parts are known.
  lemma EmptyElement(s: Source, i: uint32, x: Xml, depth: nat, next: uint32)
    requires x.Element? && x.children == [] && depth > 0 && Is(s, i, '<') && i as int + 1 + |x.name| <= next as int && next as int + 1 < |s| && s[next] == '/' && s[next + 1] == '>'
    requires NameAt(s, i + 1) == Success((x.name, i + 1 + |x.name| as uint32)) && AttributesAt(s, i + 1 + |x.name| as uint32, []) == Success((x.attributes, next))
    ensures ElementAt(s, i, depth) == Success((x, next + 2))
  {}

  lemma FullElement(s: Source, i: uint32, x: Xml, depth: nat, next: uint32, close: uint32)
    requires x.Element? && depth > 0 && Is(s, i, '<') && i as int + 1 + |x.name| <= next as int < close as int && close as int + 2 + |x.name| < |s| && s[next] == '>'
    requires NameAt(s, i + 1) == Success((x.name, i + 1 + |x.name| as uint32)) && AttributesAt(s, i + 1 + |x.name| as uint32, []) == Success((x.attributes, next))
    requires ContentAt(s, next + 1, next + 1, "", [], Elements(s, depth - 1)) == Success((x.children, close))
    requires var last := close + 2 + |x.name| as uint32; s[close + 2..last] == x.name && s[last] == '>' && Spaces(s, last) == last
    ensures ElementAt(s, i, depth) == Success((x, close + 3 + |x.name| as uint32))
  {}

  lemma InsideText(x: Xml, rest: string, isHtml: bool)
    requires x.Element? && !IsShort(x, isHtml)
    ensures Inside(x, isHtml) + rest == ">" + (WriteAll(x.children, isHtml) + ("</" + (x.name + (">" + rest))))
  {}

  // Writing an element and reading it gives the same. For a page, that is without the line ends that Write adds for the browser.
  lemma ParseWrite(x: Xml, isHtml: bool := false)
    requires x.Element? && IsRight(x) && (isHtml ==> !HasLostLine(x)) && Write(x, isHtml).Success? && |Write(x, isHtml).value| < 0x7FFF_FFF0
    ensures Parse(Write(x, isHtml).value) == Success(x)
  { ParseWritten(x, isHtml); }

  lemma ParseWritten(x: Xml, isHtml: bool)
    requires x.Element? && IsRight(x) && |Written(x, isHtml)| < 0x7FFF_FFF0
    ensures Parse(Written(x, isHtml)) == Success(x)
  {
    var s: Source := Written(x, isHtml);
    assert s[0..] == Written(x, isHtml) + "";
    ElementIs(s, 0, x, "", MaxDepth, isHtml);
    assert s[0] == '<';
    assert Spaces(s, 0) == 0;
    NoRemark(s, 0);
    assert Declaration(s, 0) == Success(0) by { if Starts(s, 0, "<?xml") { assert s[0..5][1] == '?'; } }
    assert Around(s, 0, true) == Success(0);
    var n := |s| as uint32;
    assert Spaces(s, n) == n;
    assert !Starts(s, n, "<!--") && !Starts(s, n, "<?");
    assert Around(s, n, false) == Success(n);
  }

  lemma NoRemark(s: Source, i: uint32)
    requires Is(s, i, '<') && !Is(s, i + 1, '!') && !Is(s, i + 1, '?')
    ensures !Starts(s, i, "<!--") && !Starts(s, i, "<?") && !Starts(s, i, "<!DOCTYPE")
  {
    if Starts(s, i, "<!--") { assert s[i..i + 4][1] == '!'; }
    if Starts(s, i, "<?") { assert s[i..i + 2][1] == '?'; }
    if Starts(s, i, "<!DOCTYPE") { assert s[i..i + 9][1] == '!'; }
  }
}
