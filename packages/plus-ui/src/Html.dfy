// Plus.Html: pages as values, and as text. D is what a listener answers with: Plus.Ui says what that is.
module Plus.Html {
  import opened Std.Wrappers
  import opened Buffers
  import Css
  import Format
  import Strings = Text

  datatype Node<!D> =
    | Text(text: string)
    // `key` tells a list which element is which when they change places, "" when nobody needs to know.
    | Tag(name: string, key: string, attributes: seq<Attribute>, listeners: seq<Listener<D>>, children: seq<Node<D>>)

  datatype Attribute =
    | Attribute(name: string, value: string)
    // There, or not: `disabled`.
    | Flag(name: string, on: bool)
    // What the user can change as well: the text of an input, `checked`. "" and "true" for the latter.
    | Property(name: string, value: string)
    // How it looks, in CSS of its own: the text of Css.Looks.
    | Style(name: string, text: string)

  // `instead`: of what the browser does by itself, such as sending a form.
  datatype Listener<!D> = Listener(event: string, run: Event -> D, instead: bool := false)

  // What happened: the text of the field, whether it is ticked, the key, where the mouse is.
  datatype Event = Event(text: string := "", ticked: bool := false, key: string := "", x: int := 0, y: int := 0)

  // ---------------------------------------------------------------- attributes, each only once

  function TextOf(a: Attribute): string { if a.Flag? then "" else if a.Style? then a.text else a.value }

  // Where it is, or |attributes|.
  function IndexOf(attributes: seq<Attribute>, name: string, i: nat): (r: nat)
    requires i <= |attributes|
    ensures i <= r <= |attributes| && (r < |attributes| ==> attributes[r].name == name) && forall j | i <= j < r :: attributes[j].name != name
    decreases |attributes| - i
  {
    if i == |attributes| || attributes[i].name == name then i else IndexOf(attributes, name, i + 1)
  }

  ghost predicate IsOnce(attributes: seq<Attribute>) { forall i, j | 0 <= i < j < |attributes| :: attributes[i].name != attributes[j].name }

  // With this one, instead of the one that has its name.
  function With(attributes: seq<Attribute>, a: Attribute): (r: seq<Attribute>)
    ensures a in r && (IsOnce(attributes) ==> IsOnce(r))
  {
    if attributes == [] then [a] else
    var i := IndexOf(attributes, a.name, 0);
    if i == |attributes| then
      assert (attributes + [a])[|attributes|] == a;
      attributes + [a]
    else
      assert attributes[i := a][i] == a;
      attributes[i := a]
  }

  // ---------------------------------------------------------------- what is safe in a page

  predicate IsNameChar(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' }

  // Elements that run or load something for the page itself, or change an address later, and attributes that do. `data-look` is ours: see Style.
  // One by one and not as a list, so that Dafny finds out by itself for a name that is written in the program, also inside of a large view.
  predicate IsRefused(name: string) {
    || Is(name, "script") || Is(name, "style") || Is(name, "srcdoc") || Is(name, "object") || Is(name, "embed") || Is(name, "base")
    || Is(name, "meta") || Is(name, "link") || Is(name, "set") || Is(name, "animate") || Is(name, "data-look")
  }

  // Attributes that are addresses.
  predicate IsAddress(name: string) { Is(name, "href") || Is(name, "src") || Is(name, "action") || Is(name, "formaction") || Is(name, "poster") }

  // The same name, in large or small letters? Most names differ in their length or their first letters.
  predicate Is(name: string, small: string) {
    |name| == |small| > 1 && Strings.ToLowerAsciiChar(name[0]) == small[0] && Strings.ToLowerAsciiChar(name[1]) == small[1] && IsAlike(name, small, 2)
  }

  predicate IsAlike(name: string, small: string, i: nat)
    requires i <= |name| == |small|
    decreases |name| - i
  {
    i == |name| || (Strings.ToLowerAsciiChar(name[i]) == small[i] && IsAlike(name, small, i + 1))
  }

  // It is that: the same as making it small first.
  lemma AlikeIsLower(name: string, small: string, i: nat)
    requires i <= |name| == |small|
    ensures IsAlike(name, small, i) <==> Strings.ToLowerAscii(name)[i..] == small[i..]
    decreases |name| - i
  {
    if i < |name| {
      AlikeIsLower(name, small, i + 1);
      assert small[i..] == [small[i]] + small[i + 1..];
      assert Strings.ToLowerAscii(name)[i..] == [Strings.ToLowerAsciiChar(name[i])] + Strings.ToLowerAscii(name)[i + 1..];
    }
  }

  lemma IsIsLower(name: string, small: string)
    requires |small| > 1
    ensures Is(name, small) <==> Strings.ToLowerAscii(name) == small
  {
    if |name| == |small| {
      AlikeIsLower(name, small, 0);
      assert Strings.ToLowerAscii(name)[0..] == Strings.ToLowerAscii(name) && small[0..] == small;
    }
  }

  // Names of elements and attributes that no text can come from, and that run nothing: not `onclick`, `script`, `srcdoc`. Large letters are the
  // same as small ones, as they are for a browser.
  predicate IsName(name: string) {
    name != "" && (forall c <- name :: IsNameChar(c)) && !('0' <= name[0] <= '9') && name[0] != '-'
    && !(|name| > 1 && name[0] in "oO" && name[1] in "nN") && !IsRefused(name)
  }

  // A picture of points in the address itself. Not one in SVG, which can have a script when it is shown in a frame.
  predicate IsPoints(url: string) {
    exists kind <- ["png", "jpeg", "gif", "webp", "avif"] :: Strings.StartsWith(url, "data:image/" + kind + ";") || Strings.StartsWith(url, "data:image/" + kind + ",")
  }

  // An address that a click cannot make into a script: one without a scheme, or with one of these.
  predicate IsSafeUrl(url: string) {
    var end := SchemeEnd(url, 0);
    end == |url| || url[end] != ':' || url[..end] in ["http", "https", "mailto", "tel", "sms", "blob", "app"]
    || IsPoints(url)
  }

  // Where the scheme ends, if there is one: at the first of these.
  function SchemeEnd(url: string, i: nat): (r: nat)
    requires i <= |url|
    ensures i <= r <= |url|
    decreases |url| - i
  {
    if i == |url| || url[i] in ":/?#" then i else SchemeEnd(url, i + 1)
  }

  // The address, or none when it is not safe.
  function SafeUrl(url: string): (r: string)
    ensures IsSafeUrl(r)
  {
    if IsSafeUrl(url) then url else ""
  }

  // The address, for this element. In an <img> a picture in SVG runs nothing.
  function AddressFor(element: string, url: string): string { if element == "img" && Strings.StartsWith(url, "data:image/") then url else SafeUrl(url) }

  // ---------------------------------------------------------------- as text

  function EscapeChar(c: char): string {
    match c
    case '<' => "&lt;"
    case '>' => "&gt;"
    case '&' => "&amp;"
    case '"' => "&quot;"
    case _ => [c]
  }

  // Text that a page shows as it is, between elements and in the quotes of an attribute.
  function Escape(text: string): (r: string)
    ensures forall c <- r :: c !in "<>\""
  {
    if text == "" then "" else Escape(text[..|text| - 1]) + EscapeChar(text[|text| - 1])
  } by method {
    var all := new Buffer<char>();
    for i := 0 to |text|
      invariant all.Valid() && fresh(all.Own())
      invariant all.all == Escape(text[..i])
    {
      assert text[..i + 1][..i] == text[..i];
      var next := EscapeChar(text[i]);
      if |next| == 1 { all.Put(next[0]); } else { all.PutAll(next); }
    }
    assert text[..|text|] == text;
    r := all.Contents();
  }

  // What a browser reads.
  ghost function Unescape(text: string): string {
    if text == "" then ""
    else if text[0] != '&' then [text[0]] + Unescape(text[1..])
    else if "&lt;" <= text then "<" + Unescape(text[4..])
    else if "&gt;" <= text then ">" + Unescape(text[4..])
    else if "&amp;" <= text then "&" + Unescape(text[5..])
    else if "&quot;" <= text then "\"" + Unescape(text[6..])
    else [text[0]] + Unescape(text[1..])
  }

  lemma UnescapeFirst(c: char, rest: string)
    ensures Unescape(EscapeChar(c) + rest) == [c] + Unescape(rest)
  {
    var all := EscapeChar(c) + rest;
    assert all[|EscapeChar(c)|..] == rest;
    match c
    case '<' => assert all[0] == '&' && "&lt;" <= all;
    case '>' => assert all[0] == '&' && all[1] == 'g' && "&gt;" <= all;
    case '&' => assert all[0] == '&' && all[1] == 'a' && "&amp;" <= all;
    case '"' => assert all[0] == '&' && all[1] == 'q' && "&quot;" <= all;
    case _ => assert all[0] == c && all[1..] == rest;
  }

  lemma UnescapeAll(text: string, rest: string)
    ensures Unescape(Escape(text) + rest) == text + Unescape(rest)
  {
    if text == "" {
      assert Escape(text) + rest == rest;
    } else {
      var front, last := text[..|text| - 1], text[|text| - 1];
      assert Escape(text) + rest == Escape(front) + (EscapeChar(last) + rest);
      UnescapeAll(front, EscapeChar(last) + rest);
      UnescapeFirst(last, rest);
      assert text + Unescape(rest) == front + ([last] + Unescape(rest));
    }
  }

  // The browser reads what the program wrote.
  lemma EscapeRight(text: string)
    ensures Unescape(Escape(text)) == text
  {
    UnescapeAll(text, "");
    assert Escape(text) + "" == Escape(text);
  }

  // Elements that have no end and nothing in them.
  const Alone := ["area", "br", "col", "hr", "img", "input", "source", "track", "wbr"]

  function AttributeText(element: string, a: Attribute): string {
    if !IsName(a.name) then ""
    else match a
      case Attribute(name, value) => " " + name + "=\"" + Escape(if IsAddress(name) then AddressFor(element, value) else value) + "\""
      case Flag(name, on) => if on then " " + name else ""
      case Property(name, value) => if name == "checked" then (if value == "" then "" else " checked") else if name == "value" then " value=\"" + Escape(value) + "\"" else ""
      case Style(_, _) => ""   // see Render
  }

  // The page as HTML, with the CSS that its elements have. Elements whose names are not names are left out.
  method Render<D>(node: Node<D>) returns (html: string) {
    var out := new Buffer<char>();
    var styles := Write(node, out, []);
    html := out.Contents();
    var css := "";
    for i := 0 to |styles| { css := css + Css.TextOf(styles[i], Selector(i)); }
    if css != "" { html := "<style>" + css + "</style>" + html; }
  }

  function PlaceOf(all: seq<string>, text: string, i: nat): Option<nat>
    requires i <= |all|
    decreases |all| - i
  {
    if i == |all| then None else if all[i] == text then Some(i) else PlaceOf(all, text, i + 1)
  }

  function Selector(i: nat): string { "[data-look=\"" + Format.Nat(i) + "\"]" }

  method Write<D>(node: Node<D>, out: Buffer<char>, styles: seq<string>) returns (all: seq<string>)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own()))
    decreases node
  {
    all := styles;
    if node.Text? { out.PutAll(Escape(node.text)); return; }
    if !IsName(node.name) { return; }
    out.PutAll("<" + node.name);
    for i := 0 to |node.attributes|
      invariant out.Valid() && fresh(out.Own() - old(out.Own()))
    {
      var a := node.attributes[i];
      if a.Style? {
        var at := PlaceOf(all, a.text, 0);
        out.PutAll(" data-look=\"" + Format.Nat(if at.Some? then at.value else |all|) + "\"");
        if at.None? { all := all + [a.text]; }
      } else {
        out.PutAll(AttributeText(node.name, a));
      }
    }
    out.PutAll(">");
    if node.name in Alone { return; }
    for i := 0 to |node.children|
      invariant out.Valid() && fresh(out.Own() - old(out.Own()))
    {
      all := Write(node.children[i], out, all);
    }
    out.PutAll("</" + node.name + ">");
  }

  // What can be read on the page.
  function Words<D>(node: Node<D>): string {
    match node
    case Text(text) => text
    case Tag(_, _, _, _, children) => WordsOf(children)
  }

  function WordsOf<D>(nodes: seq<Node<D>>): string {
    if nodes == [] then "" else
      var first, rest := Words(nodes[0]), WordsOf(nodes[1..]);
      if first == "" then rest else if rest == "" then first else first + " " + rest
  }
}
