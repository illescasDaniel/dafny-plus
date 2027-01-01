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
  predicate IsSafeName(name: string) {
    name != "" && (forall c <- name :: IsNameChar(c)) && !('0' <= name[0] <= '9') && name[0] != '-'
    && !(|name| > 1 && name[0] in "oO" && name[1] in "nN") && !IsRefused(name)
  }

  // That is what it means. It is written with the usual names first because of proofs: Dafny sees at once that a name in a view is one of those, but
  // needs most of a second to look at the letters of one. A drawing with 17 of them took half a minute.
  predicate IsName(name: string)
    ensures IsName(name) <==> IsSafeName(name)
  {
    UsualIsSafe(name);
    IsUsual(name) || IsSafeName(name)
  } by method {
    UsualIsSafe(name);
    return IsSafeName(name);
  }

  ghost predicate Usual1(name: string) {
    || name == "accept" || name == "alt" || name == "autocomplete" || name == "autofocus" || name == "autoplay" || name == "cols"
    || name == "colspan" || name == "content" || name == "controls" || name == "datetime" || name == "dir" || name == "disabled"
  }

  ghost predicate Usual2(name: string) {
    || name == "download" || name == "enctype" || name == "for" || name == "form" || name == "height" || name == "hidden"
    || name == "id" || name == "inputmode" || name == "lang" || name == "list" || name == "loading" || name == "loop"
  }

  ghost predicate Usual3(name: string) {
    || name == "max" || name == "maxlength" || name == "method" || name == "min" || name == "minlength" || name == "multiple"
    || name == "muted" || name == "name" || name == "open" || name == "pattern" || name == "placeholder" || name == "readonly"
  }

  ghost predicate Usual4(name: string) {
    || name == "rel" || name == "required" || name == "role" || name == "rows" || name == "rowspan" || name == "scope"
    || name == "selected" || name == "sizes" || name == "span" || name == "spellcheck" || name == "srcset" || name == "start"
  }

  ghost predicate Usual5(name: string) {
    || name == "step" || name == "tabindex" || name == "target" || name == "title" || name == "translate" || name == "type"
    || name == "value" || name == "width" || name == "wrap"
  }

  ghost predicate Usual6(name: string) {
    || name == "aria-busy" || name == "aria-checked" || name == "aria-controls" || name == "aria-current" || name == "aria-describedby" || name == "aria-disabled"
    || name == "aria-expanded" || name == "aria-haspopup" || name == "aria-hidden" || name == "aria-invalid" || name == "aria-label" || name == "aria-labelledby"
  }

  ghost predicate Usual7(name: string) {
    || name == "aria-live" || name == "aria-modal" || name == "aria-pressed" || name == "aria-selected" || name == "aria-valuemax" || name == "aria-valuemin"
    || name == "aria-valuenow"
  }

  ghost predicate Usual8(name: string) {
    || name == "clip-path" || name == "cx" || name == "cy" || name == "d" || name == "dx" || name == "dy"
    || name == "fill" || name == "fill-opacity" || name == "fill-rule" || name == "gradientTransform" || name == "gradientUnits" || name == "mask"
  }

  ghost predicate Usual9(name: string) {
    || name == "offset" || name == "opacity" || name == "points" || name == "preserveAspectRatio" || name == "r" || name == "rx"
    || name == "ry" || name == "stop-color" || name == "stop-opacity" || name == "stroke" || name == "stroke-dasharray" || name == "stroke-dashoffset"
  }

  ghost predicate Usual10(name: string) {
    || name == "stroke-linecap" || name == "stroke-linejoin" || name == "stroke-width" || name == "text-anchor" || name == "transform" || name == "viewBox"
    || name == "x" || name == "x1" || name == "x2" || name == "y" || name == "y1" || name == "y2"
  }

  ghost predicate Usual11(name: string) {
    || name == "circle" || name == "clipPath" || name == "defs" || name == "ellipse" || name == "g" || name == "line"
    || name == "linearGradient" || name == "path" || name == "polygon" || name == "polyline" || name == "radialGradient" || name == "rect"
  }

  ghost predicate Usual12(name: string) {
    || name == "stop" || name == "svg" || name == "text" || name == "tspan"
  }

  ghost predicate IsUsual(name: string) {
    Usual1(name) || Usual2(name) || Usual3(name) || Usual4(name) || Usual5(name) || Usual6(name) || Usual7(name) || Usual8(name) || Usual9(name) || Usual10(name) || Usual11(name) || Usual12(name)
  }

  lemma UsualIsSafe(name: string)
    ensures IsUsual(name) ==> IsSafeName(name)
  {
    Safe1(name); Safe2(name); Safe3(name); Safe4(name); Safe5(name); Safe6(name); Safe7(name); Safe8(name); Safe9(name); Safe10(name); Safe11(name); Safe12(name);
  }

  // One name after the other, which takes a moment. All at once Dafny does not find it.
  lemma {:isolate_assertions} Safe1(name: string) ensures Usual1(name) ==> IsSafeName(name) {
    assert IsSafeName("accept"); assert IsSafeName("alt"); assert IsSafeName("autocomplete"); assert IsSafeName("autofocus"); assert IsSafeName("autoplay"); assert IsSafeName("cols");
    assert IsSafeName("colspan"); assert IsSafeName("content"); assert IsSafeName("controls"); assert IsSafeName("datetime"); assert IsSafeName("dir"); assert IsSafeName("disabled");
  }
  lemma {:isolate_assertions} Safe2(name: string) ensures Usual2(name) ==> IsSafeName(name) {
    assert IsSafeName("download"); assert IsSafeName("enctype"); assert IsSafeName("for"); assert IsSafeName("form"); assert IsSafeName("height"); assert IsSafeName("hidden");
    assert IsSafeName("id"); assert IsSafeName("inputmode"); assert IsSafeName("lang"); assert IsSafeName("list"); assert IsSafeName("loading"); assert IsSafeName("loop");
  }
  lemma {:isolate_assertions} Safe3(name: string) ensures Usual3(name) ==> IsSafeName(name) {
    assert IsSafeName("max"); assert IsSafeName("maxlength"); assert IsSafeName("method"); assert IsSafeName("min"); assert IsSafeName("minlength"); assert IsSafeName("multiple");
    assert IsSafeName("muted"); assert IsSafeName("name"); assert IsSafeName("open"); assert IsSafeName("pattern"); assert IsSafeName("placeholder"); assert IsSafeName("readonly");
  }
  lemma {:isolate_assertions} Safe4(name: string) ensures Usual4(name) ==> IsSafeName(name) {
    assert IsSafeName("rel"); assert IsSafeName("required"); assert IsSafeName("role"); assert IsSafeName("rows"); assert IsSafeName("rowspan"); assert IsSafeName("scope");
    assert IsSafeName("selected"); assert IsSafeName("sizes"); assert IsSafeName("span"); assert IsSafeName("spellcheck"); assert IsSafeName("srcset"); assert IsSafeName("start");
  }
  lemma {:isolate_assertions} Safe5(name: string) ensures Usual5(name) ==> IsSafeName(name) {
    assert IsSafeName("step"); assert IsSafeName("tabindex"); assert IsSafeName("target"); assert IsSafeName("title"); assert IsSafeName("translate"); assert IsSafeName("type");
    assert IsSafeName("value"); assert IsSafeName("width"); assert IsSafeName("wrap");
  }
  lemma {:isolate_assertions} Safe6(name: string) ensures Usual6(name) ==> IsSafeName(name) {
    assert IsSafeName("aria-busy"); assert IsSafeName("aria-checked"); assert IsSafeName("aria-controls"); assert IsSafeName("aria-current"); assert IsSafeName("aria-describedby"); assert IsSafeName("aria-disabled");
    assert IsSafeName("aria-expanded"); assert IsSafeName("aria-haspopup"); assert IsSafeName("aria-hidden"); assert IsSafeName("aria-invalid"); assert IsSafeName("aria-label"); assert IsSafeName("aria-labelledby");
  }
  lemma {:isolate_assertions} Safe7(name: string) ensures Usual7(name) ==> IsSafeName(name) {
    assert IsSafeName("aria-live"); assert IsSafeName("aria-modal"); assert IsSafeName("aria-pressed"); assert IsSafeName("aria-selected"); assert IsSafeName("aria-valuemax"); assert IsSafeName("aria-valuemin");
    assert IsSafeName("aria-valuenow");
  }
  lemma {:isolate_assertions} Safe8(name: string) ensures Usual8(name) ==> IsSafeName(name) {
    assert IsSafeName("clip-path"); assert IsSafeName("cx"); assert IsSafeName("cy"); assert IsSafeName("d"); assert IsSafeName("dx"); assert IsSafeName("dy");
    assert IsSafeName("fill"); assert IsSafeName("fill-opacity"); assert IsSafeName("fill-rule"); assert IsSafeName("gradientTransform"); assert IsSafeName("gradientUnits"); assert IsSafeName("mask");
  }
  lemma {:isolate_assertions} Safe9(name: string) ensures Usual9(name) ==> IsSafeName(name) {
    assert IsSafeName("offset"); assert IsSafeName("opacity"); assert IsSafeName("points"); assert IsSafeName("preserveAspectRatio"); assert IsSafeName("r"); assert IsSafeName("rx");
    assert IsSafeName("ry"); assert IsSafeName("stop-color"); assert IsSafeName("stop-opacity"); assert IsSafeName("stroke"); assert IsSafeName("stroke-dasharray"); assert IsSafeName("stroke-dashoffset");
  }
  lemma {:isolate_assertions} Safe10(name: string) ensures Usual10(name) ==> IsSafeName(name) {
    assert IsSafeName("stroke-linecap"); assert IsSafeName("stroke-linejoin"); assert IsSafeName("stroke-width"); assert IsSafeName("text-anchor"); assert IsSafeName("transform"); assert IsSafeName("viewBox");
    assert IsSafeName("x"); assert IsSafeName("x1"); assert IsSafeName("x2"); assert IsSafeName("y"); assert IsSafeName("y1"); assert IsSafeName("y2");
  }
  lemma {:isolate_assertions} Safe11(name: string) ensures Usual11(name) ==> IsSafeName(name) {
    assert IsSafeName("circle"); assert IsSafeName("clipPath"); assert IsSafeName("defs"); assert IsSafeName("ellipse"); assert IsSafeName("g"); assert IsSafeName("line");
    assert IsSafeName("linearGradient"); assert IsSafeName("path"); assert IsSafeName("polygon"); assert IsSafeName("polyline"); assert IsSafeName("radialGradient"); assert IsSafeName("rect");
  }
  lemma {:isolate_assertions} Safe12(name: string) ensures Usual12(name) ==> IsSafeName(name) {
    assert IsSafeName("stop"); assert IsSafeName("svg"); assert IsSafeName("text"); assert IsSafeName("tspan");
  }

  // A picture of points in the address itself. Not one in SVG, which can have a script when it is shown in a frame.
  predicate IsPoints(url: string) {
    exists kind <- ["png", "jpeg", "gif", "webp", "avif"] :: Strings.StartsWith(url, "data:image/" + kind + ";") || Strings.StartsWith(url, "data:image/" + kind + ",")
  }

  // An address that a click cannot make into a script: one without a scheme, or with one of these.
  predicate IsSafeUrl(url: string) {
    var end := SchemeEnd(url, 0);
    end == |url| || url[end] != ':' || Strings.ToLowerAscii(url[..end]) in ["http", "https", "mailto", "tel", "sms", "blob", "app"]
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

  lemma {:fuel Unescape, 0, 0} UnescapeAll(text: string, rest: string)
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
