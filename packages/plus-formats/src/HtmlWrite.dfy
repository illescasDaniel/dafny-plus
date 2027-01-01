// Writes HTML. The lemma WritesTokens says what a browser reads in it: exactly the tags, the attributes and the texts of the tree.
module Plus.HtmlWrite {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened HtmlTokens
  import X = Xml
  import Toml
  import Plain = Text
  import Names = HtmlNames

  type Xml = X.Xml

  function EscapeChar(c: char, inAttribute: bool): string {
    if c == '&' then "&amp;" else if c == '<' then "&lt;" else if c == '>' then "&gt;" else if c == '"' && inAttribute then "&quot;" else if c == '\r' then "&#13;" else if c == '\0' then "\U{FFFD}" else [c]
  }

  ghost function Escape(text: string, inAttribute: bool): string { if text == "" then "" else EscapeChar(text[0], inAttribute) + Escape(text[1..], inAttribute) }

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
      if c == '&' || c == '<' || c == '>' || c == '\r' || c == '\0' || c == '"' { out.PutAll(EscapeChar(c, inAttribute)); } else { out.Put(c); assert EscapeChar(c, inAttribute) == [c]; }
      assert out.all + Escape(text[i + 1..], inAttribute) == before + (EscapeChar(c, inAttribute) + Escape(text[i + 1..], inAttribute));
    }
    assert text[n..] == "";
    assert out.all + "" == out.all;
  }

  // Elements that never have anything in them, and no end.
  predicate IsVoid(name: string) {
    var t := Names.TagOf(name);
    || t == Names.Br || t == Names.Img || t == Names.Input || t == Names.Hr || t == Names.Meta || t == Names.Link || t == Names.Area || t == Names.Base || t == Names.Col || t == Names.Embed || t == Names.SourceTag
    || t == Names.Track || t == Names.Wbr || t == Names.Param || t == Names.Frame || t == Names.Keygen || t == Names.Basefont || t == Names.Bgsound
  }

  // What is in them is read as it stands.
  predicate IsRaw(name: string) {
    var t := Names.TagOf(name);
    t == Names.Script || t == Names.Style || t == Names.Xmp || t == Names.Iframe || t == Names.Noembed || t == Names.Noframes || t == Names.Plaintext
  }

  // SVG and MathML have <style> too, and there a browser does not read it as it stands. So this is written as any text is: otherwise it could become a tag.
  // InMathText: in an <mi> and its like, which have HTML, but for two elements. InNote: right in an <annotation-xml>, which has MathML, but for an <svg>.
  // These are the rules of HtmlTree.Step_. There the two elements are HTML when they are deeper in an <mi>; here not, as a browser can leave out what is between,
  // such as a <form> in a <form>, and then reads them as MathML.
  datatype Within = InHtml | InSvg | InMath | InMathText | InNote

  function Inside(within: Within, name: string, attributes: seq<(string, string)>): Within {
    var t := Names.TagOf(name);
    if IsHtml(within, name) then (if t == Names.Svg then InSvg else if t == Names.Math then InMath else within)
    else if within == InSvg then (if name in ["foreignObject", "desc", "title"] then InHtml else InSvg)
    else if within == InNote && t == Names.Svg then InSvg
    else if name in ["mi", "mo", "mn", "ms", "mtext"] then InMathText
    else if name == "annotation-xml" then (if HasHtml(attributes) then InHtml else InNote)
    else InMath
  }

  // Is an element with this name one of HTML there? An <input> of an SVG or of MathML is an element as any other, and has an end.
  predicate IsHtml(within: Within, name: string) { within == InHtml || (within == InMathText && name != "mglyph" && name != "malignmark") }

  // What an <annotation-xml> says of itself.
  predicate HasHtml(attributes: seq<(string, string)>) {
    match Toml.PlaceOf(attributes, "encoding") case Some(i) => Plain.ToLowerAscii(attributes[i].1) in ["text/html", "application/xhtml+xml"] case None => false
  }

  // What comes after the start of one of these is read in another way than the rest of a page.
  predicate IsSwitch(name: string) {
    var t := Names.TagOf(name);
    IsRaw(name) || t == Names.Title || t == Names.Textarea || t == Names.Noscript || t == Names.Svg || t == Names.Math
  }

  // A line end right behind <pre> is not read, so one more is written.
  predicate HidesLine(name: string, children: seq<Xml>) {
    var t := Names.TagOf(name);
    (t == Names.Pre || t == Names.Textarea || t == Names.Listing) && X.BeginsWithLine(children)
  }

  // Any tree has a text. When its names are those of a parsed page, that is read as the same tree.
  function Written(x: Xml, isRaw: bool := false, within: Within := InHtml): (r: string)
    decreases x, 0
  {
    match x
    case Text(t) => if isRaw then t else Escape(t, false)
    case Element(name, attributes, children) =>
      "<" + (name + (WriteAttributes(attributes) + (">" + (if IsHtml(within, name) && IsVoid(name) then "" else (if IsHtml(within, name) && HidesLine(name, children) then "\n" else "") + (WriteAll(children, IsRaw(name) && IsHtml(within, name), Inside(within, name, attributes)) + ("</" + (name + ">")))))))
  } by method {
    var out := new Buffer<char>(256);
    PutXml(out, x, isRaw, within);
    r := out.Contents();
  }

  ghost function WriteAttributes(attributes: seq<(string, string)>): string {
    if attributes == [] then "" else " " + (attributes[0].0 + ("=\"" + (Escape(attributes[0].1, true) + ("\"" + WriteAttributes(attributes[1..])))))
  }

  function WriteAll(items: seq<Xml>, isRaw: bool := false, within: Within := InHtml): (r: string)
    decreases items, 1
  { if items == [] then "" else Written(items[0], isRaw, within) + WriteAll(items[1..], isRaw, within) }
  by method {
    var out := new Buffer<char>(256);
    PutItems(out, items, isRaw, within);
    r := out.Contents();
  }

  method PutItems(out: Buffer<char>, items: seq<Xml>, isRaw: bool, within: Within)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + WriteAll(items, isRaw, within)
    decreases items, 1
  {
    var n := Size(items);
    for k: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all + WriteAll(items[k..], isRaw, within) == old(out.all) + WriteAll(items, isRaw, within)
    {
      ghost var before := out.all;
      assert items[k..][0] == items[k] && items[k..][1..] == items[k + 1..];
      PutXml(out, items[k], isRaw, within);
      assert out.all + WriteAll(items[k + 1..], isRaw, within) == before + (Written(items[k], isRaw, within) + WriteAll(items[k + 1..], isRaw, within));
    }
    assert items[n..] == [];
  }

  method {:isolate_assertions} PutXml(out: Buffer<char>, x: Xml, isRaw: bool, within: Within)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Written(x, isRaw, within)
    decreases x, 0
  {
    match x
    case Text(t) => if isRaw { out.PutAll(t); } else { PutEscaped(out, t, false); }
    case Element(name, attributes, children) =>
      ghost var start := out.all;
      out.Put('<');
      out.PutAll(name);
      ghost var all := start + ("<" + name);
      var n := Size(attributes);
      for k: uint32 := 0 to n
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
      assert attributes[n..] == [];
      assert out.all == all + WriteAttributes(attributes);
      out.Put('>');
      ghost var head := out.all;
      assert head == start + ("<" + (name + (WriteAttributes(attributes) + ">")));
      if IsHtml(within, name) && IsVoid(name) {
        assert out.all == start + ("<" + (name + (WriteAttributes(attributes) + (">" + ""))));
        return;
      }
      ghost var line := if IsHtml(within, name) && HidesLine(name, children) then "\n" else "";
      if IsHtml(within, name) && HidesLine(name, children) { out.Put('\n'); }
      assert out.all == head + line;
      PutItems(out, children, IsRaw(name) && IsHtml(within, name), Inside(within, name, attributes));
      out.PutAll("</");
      out.PutAll(name);
      out.Put('>');
      assert out.all == start + ("<" + (name + (WriteAttributes(attributes) + (">" + (line + (WriteAll(children, IsRaw(name) && IsHtml(within, name), Inside(within, name, attributes)) + ("</" + (name + ">")))))))) ;
  }

  // ---------------------------------------------------------------- what is read in it

  // All tokens of a text, as a browser reads them where nothing is open that changes how, like <script>.
  ghost function Tokens(s: Source, i: uint32 := 0): seq<Token>
    requires i as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 then [] else var (token, end) := Next(s, i, false); [token] + Tokens(s, end) }

  ghost function TokensOf(items: seq<Xml>): seq<Token>
    decreases items, 1
  { if items == [] then [] else TokensOfOne(items[0]) + TokensOf(items[1..]) }

  ghost function TokensOfOne(x: Xml): seq<Token>
    decreases x, 0
  { match x case Text(t) => [Characters(t)] case Element(name, attributes, children) => [Start(name, attributes, false)] + (if IsVoid(name) then [] else WithLine(name, children, TokensOf(children)) + [End(name)]) }

  // The line end that a browser reads behind <pre>, and leaves out of its text.
  ghost function WithLine(name: string, children: seq<Xml>, tokens: seq<Token>): seq<Token> {
    if HidesLine(name, children) && tokens != [] && tokens[0].Characters? then [Characters("\n" + tokens[0].text)] + tokens[1..] else tokens
  }

  predicate IsSmall(c: char) { 'a' <= c <= 'z' }

  predicate IsNamePart(c: char) { IsSmall(c) || '0' <= c <= '9' || c == '-' }

  // Names as they are after reading, and without odd characters.
  predicate IsTagName(name: string) { name != "" && IsSmall(name[0]) && forall k | 0 <= k < |name| :: IsNamePart(name[k]) }
  by method {
    var n := Size(name);
    if n == 0 || !IsSmall(name[0]) { return false; }
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: IsNamePart(name[k])
    { if !IsNamePart(name[i]) { return false; } }
    return true;
  }

  predicate IsUsual(text: string) { forall k | 0 <= k < |text| :: text[k] != '\0' && text[k] != '\r' }
  by method {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: text[k] != '\0' && text[k] != '\r'
    { if text[i] == '\0' || text[i] == '\r' { return false; } }
    return true;
  }

  ghost predicate AreNormal(attributes: seq<(string, string)>) {
    Toml.AreDistinct(attributes) && |attributes| <= MaxAttributes as int && forall k | 0 <= k < |attributes| :: IsTagName(attributes[k].0) && IsUsual(attributes[k].1)
  }

  // What a text can say exactly: no empty texts, none next to each other, and no element that is read in a way of its own.
  ghost predicate IsNormal(x: Xml)
    decreases x, 0
  {
    match x
    case Text(t) => t != "" && IsUsual(t)
    case Element(name, attributes, children) =>
      IsTagName(name) && !IsSwitch(name) && AreNormal(attributes) && (IsVoid(name) ==> children == []) && AllNormal(children)
  }

  ghost predicate AllNormal(items: seq<Xml>)
    decreases items, 1
  { items == [] || (IsNormal(items[0]) && (items[0].Text? && |items| > 1 ==> !items[1].Text?) && AllNormal(items[1..])) }

  lemma WritesTokens(items: seq<Xml>)
    requires AllNormal(items) && |WriteAll(items)| < 0x7FFF_FFF0
    ensures Tokens(WriteAll(items)) == TokensOf(items)
  {
    var s: Source := WriteAll(items);
    ItemsAt(s, 0, items);
  }

  // `w` is in s at i.
  ghost predicate At(s: Source, i: uint32, w: string) { i as int + |w| <= |s| && s[i..i as int + |w|] == w }

  lemma Split(s: Source, i: uint32, a: string, b: string)
    requires At(s, i, a + b)
    ensures At(s, i, a) && i as int + |a| <= |s| && At(s, i + |a| as uint32, b)
  {
    var w := a + b;
    forall k | 0 <= k < |w| ensures s[i as int + k] == w[k] { CharAt(s, i, w, k); }
    assert forall k | 0 <= k < |a| :: w[k] == a[k];
    assert forall k | 0 <= k < |b| :: w[|a| + k] == b[k];
    assert forall k | 0 <= k < |b| :: s[i as int + |a| + k] == b[k] by { forall k | 0 <= k < |b| ensures s[i as int + |a| + k] == b[k] { assert w[|a| + k] == b[k]; assert s[i as int + (|a| + k)] == w[|a| + k]; } }
  }

  // Where a text ends: at a tag, or at the end of all.
  ghost predicate IsBorder(s: Source, i: uint32) { i as int <= |s| && (i as int < |s| ==> s[i] == '<') }

  lemma TokensStep(s: Source, i: uint32, token: Token, end: uint32)
    requires i as int < |s| && Next(s, i, false) == (token, end)
    ensures end as int <= |s| && Tokens(s, i) == [token] + Tokens(s, end)
  { hide Next; }

  lemma WriteFirstItem(items: seq<Xml>)
    requires items != []
    ensures WriteAll(items) == Written(items[0]) + WriteAll(items[1..]) && TokensOf(items) == TokensOfOne(items[0]) + TokensOf(items[1..])
  { hide Written, TokensOfOne; }

  lemma {:isolate_assertions} ItemsAt(s: Source, i: uint32, items: seq<Xml>)
    requires AllNormal(items) && At(s, i, WriteAll(items)) && IsBorder(s, i + |WriteAll(items)| as uint32)
    ensures Tokens(s, i) == TokensOf(items) + Tokens(s, i + |WriteAll(items)| as uint32)
    decreases items, 1
  {
    if items == [] { return; }
    hide Tokens, Written, TokensOfOne, TokensOf, WriteAll;
    WriteFirstItem(items);
    var one := Written(items[0]);
    var rest := WriteAll(items[1..]);
    assert AllNormal(items[1..]) && IsNormal(items[0]);
    Split(s, i, one, rest);
    var next := i + |one| as uint32;
    if items[0].Text? { StartsWithTag(s, next, items[1..]); }
    OneAt(s, i, items[0]);
    ItemsAt(s, next, items[1..]);
    calc {
      Tokens(s, i);
      TokensOfOne(items[0]) + Tokens(s, next);
      TokensOfOne(items[0]) + (TokensOf(items[1..]) + Tokens(s, next + |rest| as uint32));
      TokensOf(items) + Tokens(s, next + |rest| as uint32);
    }
  }

  lemma StartsWithTag(s: Source, i: uint32, items: seq<Xml>)
    requires At(s, i, WriteAll(items)) && IsBorder(s, i + |WriteAll(items)| as uint32) && (items != [] ==> items[0].Element?)
    ensures IsBorder(s, i)
  { if items != [] { Split(s, i, Written(items[0]), WriteAll(items[1..])); assert Written(items[0])[0] == '<'; assert s[i..i as int + |Written(items[0])|][0] == s[i]; } }

  lemma {:isolate_assertions} OneAt(s: Source, i: uint32, x: Xml)
    requires IsNormal(x) && At(s, i, Written(x)) && (x.Text? ==> IsBorder(s, i + |Written(x)| as uint32))
    ensures Tokens(s, i) == TokensOfOne(x) + Tokens(s, i + |Written(x)| as uint32)
    decreases x, 0
  {
    match x
    case Text(t) => TextAt(s, i, t);
    case Element(name, attributes, children) =>
      var head := "<" + (name + (WriteAttributes(attributes) + ">"));
      var line := if HidesLine(name, children) then "\n" else "";
      var tail := if IsVoid(name) then "" else line + (WriteAll(children) + ("</" + (name + ">")));
      assert Written(x) == head + tail by {
        assert Written(x) == "<" + (name + (WriteAttributes(attributes) + (">" + tail))) by { assert Inside(InHtml, name, attributes) == InHtml && !IsRaw(name); }
      }
      Split(s, i, head, tail);
      StartAt(s, i, name, attributes);
      var a := i + |head| as uint32;
      TokensStep(s, i, Start(name, attributes, false), a);
      hide Tokens, Next;
      assert Tokens(s, i) == [Start(name, attributes, false)] + Tokens(s, a);
      if !IsVoid(name) {
        var end := "</" + (name + ">");
        var inside := line + WriteAll(children);
        assert tail == inside + end;
        Split(s, a, inside, end);
        var b := a + |inside| as uint32;
        assert end[0] == '<' && s[b..b as int + |end|][0] == s[b];
        if HidesLine(name, children) { LineAt(s, a, name, children); } else { assert inside == WriteAll(children); ItemsAt(s, a, children); }
        EndAt(s, b, name);
        TokensStep(s, b, End(name), b + |end| as uint32);
        assert Tokens(s, b) == [End(name)] + Tokens(s, b + |end| as uint32);
        assert Tokens(s, i) == [Start(name, attributes, false)] + (WithLine(name, children, TokensOf(children)) + ([End(name)] + Tokens(s, b + |end| as uint32)));
        assert Tokens(s, i) == TokensOfOne(x) + Tokens(s, b + |end| as uint32);
      }
  }

  // A line end more, in front of a text that begins with one.
  lemma {:isolate_assertions} LineAt(s: Source, i: uint32, name: string, children: seq<Xml>)
    requires HidesLine(name, children) && AllNormal(children) && At(s, i, "\n" + WriteAll(children)) && IsBorder(s, i + |"\n" + WriteAll(children)| as uint32)
    ensures Tokens(s, i) == WithLine(name, children, TokensOf(children)) + Tokens(s, i + |"\n" + WriteAll(children)| as uint32)
    decreases children, 0
  {
    var t, rest := children[0].text, WriteAll(children[1..]);
    var one := Escape("\n" + t, false);
    assert ("\n" + t)[0] == '\n' && ("\n" + t)[1..] == t;
    assert one == "\n" + Escape(t, false);
    hide Tokens;
    WriteFirstItem(children);
    assert "\n" + WriteAll(children) == one + rest;
    Split(s, i, one, rest);
    var next := i + |one| as uint32;
    StartsWithTag(s, next, children[1..]);
    TextAt(s, i, "\n" + t);
    ItemsAt(s, next, children[1..]);
    assert TokensOf(children) == [Characters(t)] + TokensOf(children[1..]);
    assert TokensOf(children)[1..] == TokensOf(children[1..]);
  }

  lemma CharAt(s: Source, i: uint32, w: string, k: nat)
    requires At(s, i, w) && k < |w|
    ensures s[i as int + k] == w[k]
  { assert s[i..i as int + |w|][k] == s[i as int + k]; }

  // ---------------------------------------------------------------- texts

  lemma EscapeIsPlain(t: string, inAttribute: bool)
    requires IsUsual(t)
    ensures |Escape(t, inAttribute)| >= |t|
    ensures forall k | 0 <= k < |Escape(t, inAttribute)| :: var c := Escape(t, inAttribute)[k]; c != '<' && c != '\0' && (inAttribute ==> c != '"')
  {
    if t != "" {
      EscapeIsPlain(t[1..], inAttribute);
      var one := EscapeChar(t[0], inAttribute);
      assert forall k | 0 <= k < |one| :: one[k] != '<' && one[k] != '\0' && (inAttribute ==> one[k] != '"');
    }
  }

  lemma TextAt(s: Source, i: uint32, t: string)
    requires t != "" && IsUsual(t) && At(s, i, Escape(t, false)) && IsBorder(s, i + |Escape(t, false)| as uint32)
    ensures Tokens(s, i) == [Characters(t)] + Tokens(s, i + |Escape(t, false)| as uint32)
  {
    var w := Escape(t, false);
    EscapeIsPlain(t, false);
    var end := i + |w| as uint32;
    forall k | i <= k < end ensures s[k] != '<' { CharAt(s, i, w, k as int - i as int); }
    TextEndIs(s, i + 1, end);
    assert s[i..end] == w;
    DecodeEscape(t, false);
  }

  lemma TextEndIs(s: Source, i: uint32, end: uint32)
    requires i <= end && IsBorder(s, end) && forall k | i <= k < end :: s[k] != '<'
    ensures TextEnd(s, i) == end
    decreases end - i
  { if i < end { TextEndIs(s, i + 1, end); } }

  lemma DecodeEscape(t: string, inAttribute: bool)
    requires IsUsual(t) && |Escape(t, inAttribute)| < 0x7FFF_FFF0
    ensures Decode(Escape(t, inAttribute), inAttribute) == t
  { DecodeEscapeFrom(Escape(t, inAttribute), 0, 0, "", t, inAttribute); }

  // One step of the reader each, so that the proof below has no function to look into.
  lemma DecodePlain(w: Source, start: uint32, i: uint32, done: string, inAttribute: bool)
    requires start <= i && i as int < |w| && w[i] != '&'
    ensures DecodeFrom(w, start, i, done, inAttribute) == DecodeFrom(w, start, i + 1, done, inAttribute)
  {}

  lemma DecodeReference(w: Source, start: uint32, i: uint32, done: string, inAttribute: bool, text: string, end: uint32)
    requires start <= i && i as int < |w| && w[i] == '&' && Reference(w, i, inAttribute) == Some((text, end))
    ensures end as int <= |w| && DecodeFrom(w, start, i, done, inAttribute) == DecodeFrom(w, end, end, done + w[start..i] + text, inAttribute)
  { hide Reference; }

  lemma EscapeAt(w: Source, i: uint32, u: string, inAttribute: bool)
    requires i as int <= |w| && u != "" && w[i..] == Escape(u, inAttribute)
    ensures var one := EscapeChar(u[0], inAttribute); one != "" && At(w, i, one) && w[i] == one[0] && w[i as int + |one|..] == Escape(u[1..], inAttribute)
  {
    var one, rest := EscapeChar(u[0], inAttribute), Escape(u[1..], inAttribute);
    assert w[i..] == one + rest;
    assert w[i as int + |one|..] == w[i..][|one|..] == rest;
    assert w[i..i as int + |one|] == w[i..][..|one|] == one;
    assert w[i] == w[i..][0];
  }

  lemma {:isolate_assertions} DecodeEscapeFrom(w: Source, start: uint32, i: uint32, done: string, u: string, inAttribute: bool)
    requires start <= i && i as int <= |w| && w[i..] == Escape(u, inAttribute) && IsUsual(u)
    ensures DecodeFrom(w, start, i, done, inAttribute) == done + w[start..i] + u
    decreases |u|
  {
    if u == "" { assert i as int == |w|; assert w[start..] == w[start..i]; return; }
    hide DecodeFrom, Reference;
    var c, rest := u[0], u[1..];
    var one := EscapeChar(c, inAttribute);
    EscapeAt(w, i, u, inAttribute);
    var next := i + |one| as uint32;
    assert [c] + rest == u;
    if one == [c] {
      DecodePlain(w, start, i, done, inAttribute);
      DecodeEscapeFrom(w, start, next, done, rest, inAttribute);
      assert w[start..next] == w[start..i] + [c];
      assert done + (w[start..i] + [c]) + rest == done + w[start..i] + u;
    } else {
      ReferenceAt(w, i, c, inAttribute);
      DecodeReference(w, start, i, done, inAttribute, [c], next);
      var more := done + w[start..i] + [c];
      DecodeEscapeFrom(w, next, next, more, rest, inAttribute);
      assert w[next..next] == "";
      assert more + "" + rest == done + w[start..i] + u;
    }
  }

  ghost function NameFor(c: char): string { if c == '&' then "amp" else if c == '<' then "lt" else if c == '>' then "gt" else "quot" }

  lemma NameForIs(c: char, inAttribute: bool)
    requires EscapeChar(c, inAttribute) != [c] && c != '\0' && c != '\r'
    ensures var name := NameFor(c); EscapeChar(c, inAttribute) == ("&" + name) + ";" && Common(name) == Some([c]) && 2 <= |name| <= 4 && forall k | 0 <= k < |name| :: IsLetter(name[k])
  {
    if c == '&' { assert EscapeChar(c, inAttribute) == "&amp;" == ("&" + "amp") + ";"; }
    else if c == '<' { assert EscapeChar(c, inAttribute) == "&lt;" == ("&" + "lt") + ";"; }
    else if c == '>' { assert EscapeChar(c, inAttribute) == "&gt;" == ("&" + "gt") + ";"; }
    else { assert EscapeChar(c, inAttribute) == "&quot;" == ("&" + "quot") + ";"; }
  }

  lemma {:isolate_assertions} ReferenceAt(w: Source, i: uint32, c: char, inAttribute: bool)
    requires EscapeChar(c, inAttribute) != [c] && c != '\0' && c != '\r' && At(w, i, EscapeChar(c, inAttribute))
    ensures w[i] == '&' && Reference(w, i, inAttribute) == Some(([c], i + |EscapeChar(c, inAttribute)| as uint32))
  {
    hide NameFor, Common;
    NameForIs(c, inAttribute);
    var name := NameFor(c);
    Split(w, i, "&" + name, ";");
    Split(w, i, "&", name);
    var end := i + 1 + |name| as uint32;
    CharAt(w, i, "&", 0);
    CharAt(w, end, ";", 0);
    forall k | i + 1 <= k < end ensures IsLetter(w[k]) { CharAt(w, i + 1, name, k as int - (i as int + 1)); }
    WordEndIs(w, i + 1, end, i + 40);
    assert w[i + 1..end] == name;
    assert w[i + 1] != '#' by { assert IsLetter(w[i + 1]); }
  }

  lemma WordEndIs(s: Source, i: uint32, end: uint32, most: uint32)
    requires i <= end < most && end as int < |s| && !IsLetter(s[end]) && !IsDigit(s[end]) && forall k | i <= k < end :: IsLetter(s[k])
    ensures WordEnd(s, i, most) == end
    decreases end - i
  { if i < end { WordEndIs(s, i + 1, end, most); } }

  // ---------------------------------------------------------------- tags

  lemma NameIs(s: Source, i: uint32, name: string)
    requires IsTagName(name) && At(s, i, name) && i as int + |name| < |s|
    ensures Name(s, i, i + |name| as uint32) == name
    ensures (s[i as int + |name|] == '>' || s[i as int + |name|] == ' ') ==> NameEnd(s, i) == i + |name| as uint32
    ensures s[i as int + |name|] == '=' ==> AttributeEnd(s, i + 1) == i + |name| as uint32
  {
    var end := i + |name| as uint32;
    forall k | 0 <= k < |name| ensures s[i as int + k] == name[k] && IsNamePart(name[k]) && Lower(name[k]) == name[k] { CharAt(s, i, name, k); }
    assert Name(s, i, end) == name;
    if s[end] == '>' || s[end] == ' ' { NameEndIs(s, i, end); }
    if s[end] == '=' { AttributeEndIs(s, i + 1, end); }
  }

  lemma NameEndIs(s: Source, i: uint32, end: uint32)
    requires i <= end && end as int < |s| && (s[end] == '>' || s[end] == ' ') && forall k | i <= k < end :: IsNamePart(s[k])
    ensures NameEnd(s, i) == end
    decreases end - i
  { if i < end { NameEndIs(s, i + 1, end); } }

  lemma AttributeEndIs(s: Source, i: uint32, end: uint32)
    requires i <= end && end as int < |s| && s[end] == '=' && forall k | i <= k < end :: IsNamePart(s[k])
    ensures AttributeEnd(s, i) == end
    decreases end - i
  { if i < end { AttributeEndIs(s, i + 1, end); } }

  lemma {:isolate_assertions} StartAt(s: Source, i: uint32, name: string, attributes: seq<(string, string)>)
    requires IsTagName(name) && AreNormal(attributes) && At(s, i, "<" + (name + (WriteAttributes(attributes) + ">")))
    ensures Next(s, i, false) == (Start(name, attributes, false), i + |"<" + (name + (WriteAttributes(attributes) + ">"))| as uint32)
  {
    var tail := WriteAttributes(attributes) + ">";
    Split(s, i, "<", name + tail);
    Split(s, i + 1, name, tail);
    CharAt(s, i, "<", 0);
    CharAt(s, i + 1, name, 0);
    var end := i + 1 + |name| as uint32;
    CharAt(s, end, tail, 0);
    NameIs(s, i + 1, name);
    assert [] + attributes == attributes;
    AttributesAt(s, end, [], attributes);
  }

  lemma {:isolate_assertions} EndAt(s: Source, i: uint32, name: string)
    requires IsTagName(name) && At(s, i, "</" + (name + ">"))
    ensures Next(s, i, false) == (End(name), i + |"</" + (name + ">")| as uint32)
  {
    Split(s, i, "</", name + ">");
    Split(s, i + 2, name, ">");
    CharAt(s, i, "</", 0);
    CharAt(s, i, "</", 1);
    CharAt(s, i + 2, name, 0);
    var end := i + 2 + |name| as uint32;
    CharAt(s, end, ">", 0);
    NameIs(s, i + 2, name);
  }

  // Reading one of them, and where the next one is.
  lemma {:isolate_assertions} OneOfThem(s: Source, i: uint32, done: seq<(string, string)>, key: string, value: string, more: string)
    requires IsTagName(key) && IsUsual(value) && Toml.AreDistinct(done) && |done| < MaxAttributes as int && Toml.PlaceOf(done, key).None?
    requires At(s, i, " " + (key + ("=\"" + (Escape(value, true) + ("\"" + more)))))
    ensures var next := i as int + 1 + |key| + 2 + |Escape(value, true)| + 1;
      && next <= |s| && At(s, next as uint32, more) && Toml.AreDistinct(done + [(key, value)]) && Attributes(s, i, done) == Attributes(s, next as uint32, done + [(key, value)])
  {
    hide Attributes, At, Escape, IsTagName, IsNamePart, IsUsual, With;
    var v := Escape(value, true);
    assert key != "" by { reveal IsTagName; }
    assert i as int + 1 + |key| + 2 + |v| + 1 + |more| <= |s| by { reveal At; }
    var a := i + 1;
    var d := a + |key| as uint32 + 2 + |v| as uint32;
    var now := done + [(key, value)];
    assert next: d as int < |s| && At(s, d + 1, more) by { PartsAt(s, i, key, v, more); }
    assert distinct: With(done, key, value) == now && Toml.AreDistinct(now) by { reveal With; }
    assert first: Attributes(s, i, done) == Attributes(s, a, done) by { PartsAt(s, i, key, v, more); reveal Attributes; }
    assert Attributes(s, a, done) == Attributes(s, d + 1, With(done, key, value)) by {
      var b := a + |key| as uint32;
      PartsAt(s, i, key, v, more);
      NameIs(s, a, key);
      assert IsNamePart(s[a]) by { reveal IsTagName, IsNamePart; }
      assert forall k | b + 2 <= k < d :: s[k] != '"' by { EscapeIsPlain(value, true); }
      FindIs(s, b + 2, d, '"');
      ValueIs(s, b + 2, d, value);
      OneAttribute(s, a, b, d, done, key, value);
    }
    reveal next, distinct, first;
  }

  lemma WriteFirst(rest: seq<(string, string)>)
    requires rest != []
    ensures WriteAttributes(rest) + ">" == " " + (rest[0].0 + ("=\"" + (Escape(rest[0].1, true) + ("\"" + (WriteAttributes(rest[1..]) + ">")))))
    ensures |WriteAttributes(rest)| == 1 + |rest[0].0| + 2 + |Escape(rest[0].1, true)| + 1 + |WriteAttributes(rest[1..])|
  {}

  lemma {:isolate_assertions} AttributesAt(s: Source, i: uint32, done: seq<(string, string)>, rest: seq<(string, string)>)
    requires AreNormal(done + rest) && Toml.AreDistinct(done) && At(s, i, WriteAttributes(rest) + ">")
    ensures Attributes(s, i, done) == Some((done + rest, false, i + |WriteAttributes(rest)| as uint32 + 1))
    decreases |rest|
  {
    if rest == [] { assert done + rest == done; CharAt(s, i, ">", 0); return; }
    hide Attributes, WriteAttributes, Escape, At;
    var (key, value) := rest[0];
    assert (done + rest)[|done|] == (key, value);
    assert Toml.PlaceOf(done, key).None? by {
      if Toml.PlaceOf(done, key).Some? { var j := Toml.PlaceOf(done, key).value; assert (done + rest)[j] == done[j]; assert false; }
    }
    WriteFirst(rest);
    var now := done + [(key, value)];
    OneOfThem(s, i, done, key, value, WriteAttributes(rest[1..]) + ">");
    assert now + rest[1..] == done + rest;
    AttributesAt(s, i + 1 + |key| as uint32 + 2 + |Escape(value, true)| as uint32 + 1, now, rest[1..]);
  }

  lemma ValueIs(s: Source, c: uint32, d: uint32, value: string)
    requires IsUsual(value) && c <= d && d as int <= |s| && s[c..d] == Escape(value, true)
    ensures Value(s, c, d) == value
  {
    var v := Escape(value, true);
    EscapeIsPlain(value, true);
    assert Kept(v) == v;
    DecodeEscape(value, true);
  }

  // Where the parts of  key="v" are.
  lemma PartsAt(s: Source, i: uint32, key: string, v: string, more: string)
    requires At(s, i, " " + (key + ("=\"" + (v + ("\"" + more))))) && key != ""
    ensures var a := i as int + 1; var c := a + |key| + 2; var d := c + |v|;
      && d < |s| && s[i] == ' ' && s[a] == key[0] && At(s, i + 1, key) && s[c - 2] == '=' && s[c - 1] == '"' && s[c..d] == v && (forall k | c <= k < d :: s[k] == v[k - c]) && s[d] == '"' && At(s, d as uint32 + 1, more)
  {
    Split(s, i, " ", key + ("=\"" + (v + ("\"" + more))));
    CharAt(s, i, " ", 0);
    var a := i + 1;
    Split(s, a, key, "=\"" + (v + ("\"" + more)));
    CharAt(s, a, key, 0);
    var b := a + |key| as uint32;
    Split(s, b, "=\"", v + ("\"" + more));
    CharAt(s, b, "=\"", 0);
    CharAt(s, b, "=\"", 1);
    Split(s, b + 2, v, "\"" + more);
    var d := b + 2 + |v| as uint32;
    Split(s, d, "\"", more);
    CharAt(s, d, "\"", 0);
    forall k | b as int + 2 <= k < d as int ensures s[k] == v[k - (b as int + 2)] { CharAt(s, b + 2, v, k - (b as int + 2)); }
  }

  // key="value" from a to d, with = at b.
  lemma OneAttribute(s: Source, a: uint32, b: uint32, d: uint32, done: seq<(string, string)>, key: string, value: string)
    requires a < b && b as int + 2 <= d as int < |s| && Toml.AreDistinct(done) && |done| <= MaxAttributes as int
    requires IsNamePart(s[a]) && AttributeEnd(s, a + 1) == b && Name(s, a, b) == key
    requires s[b] == '=' && s[b + 1] == '"' && Find(s, b + 2, '"') == d && Value(s, b + 2, d) == value
    ensures Attributes(s, a, done) == Attributes(s, d + 1, With(done, key, value))
  { assert Spaces(s, b) == b && Spaces(s, b + 1) == b + 1; }

  lemma FindIs(s: Source, i: uint32, end: uint32, c: char)
    requires i <= end && end as int < |s| && s[end] == c && forall k | i <= k < end :: s[k] != c
    ensures Find(s, i, c) == end
    decreases end - i
  { if i < end { FindIs(s, i + 1, end, c); } }
}
