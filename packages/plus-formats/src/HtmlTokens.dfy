// The first half of reading HTML, as the standard says (https://html.spec.whatwg.org/#tokenization): from a text to tags and texts. Functions, so that lemmas can say what a
// browser reads in a text. What goes on inside a <script> or a <title> depends on the element, so HtmlTree asks for it with RawEnd and ScriptEnd.
module Plus.HtmlTokens {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Toml
  import HtmlCharacters

  type Source = Toml.Source

  datatype Token =
    | Characters(text: string)
    | Start(name: string, attributes: seq<(string, string)>, isClosed: bool)      // isClosed: <br/>
    | End(name: string)
    | Comment(text: string)
    | Doctype(kind: Option<string>, public: Option<string>, system: Option<string>, isWrong: bool)
    | Nothing

  // An element has at most so many; what is more is left out, as each is compared with those before it.
  const MaxAttributes: uint32 := 250

  predicate IsSpace(c: char) { c == ' ' || c == '\n' || c == '\t' || c == '\r' || c == '\U{0C}' }

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' }

  predicate IsDigit(c: char) { '0' <= c <= '9' }

  function Lower(c: char): char { if 'A' <= c <= 'Z' then c + ' ' else if c == '\0' then '\U{FFFD}' else c }

  predicate Is(s: Source, i: uint32, c: char) { i < |s| as uint32 && s[i] == c }

  // Whether `t` is at `i`, in letters of any size. `t` has small ones.
  predicate Has(s: Source, i: uint32, t: string, k: uint32 := 0)
    requires |t| < 1000 && k as int <= |t|
    decreases |t| - k as int
  { if k == |t| as uint32 then true else if i >= |s| as uint32 || Lower(s[i]) != t[k] then false else Has(s, i + 1, t, k + 1) }

  // ---------------------------------------------------------------- the next token

  // What begins at `i`, and where it ends. `isForeign`: inside an <svg> or <math>, where <![CDATA[ is known.
  function Next(s: Source, i: uint32, isForeign: bool): (r: (Token, uint32))
    requires i < |s| as uint32
    ensures i < r.1 && r.1 as int <= |s|
  {
    if s[i] != '<' || !IsMarkup(s, i + 1) then var end := TextEnd(s, i + 1); (Characters(Decode(s[i..end], false)), end)
    else if s[i + 1] == '/' then EndTag(s, i)
    else if s[i + 1] == '!' then Declaration(s, i, isForeign)
    else if s[i + 1] == '?' then BogusComment(s, i + 1)
    else
      var name := NameEnd(s, i + 1);
      match Attributes(s, name, [])
      case Some((attributes, isClosed, end)) => (Start(Name(s, i + 1, name), attributes, isClosed), end)
      case None => (Nothing, |s| as uint32)
  }

  // Behind a <. "a < b" and the like are text.
  predicate IsMarkup(s: Source, i: uint32) {
    i < |s| as uint32 && (IsLetter(s[i]) || s[i] == '!' || s[i] == '?' || (s[i] == '/' && i + 1 < |s| as uint32))
  }

  function TextEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == '<' then i else TextEnd(s, i + 1) }

  function EndTag(s: Source, i: uint32): (r: (Token, uint32))
    requires i as int + 2 < |s| && s[i] == '<' && s[i + 1] == '/'
    ensures i < r.1 && r.1 as int <= |s|
  {
    if s[i + 2] == '>' then (Nothing, i + 3)
    else if !IsLetter(s[i + 2]) then BogusComment(s, i + 2)
    else
      var name := NameEnd(s, i + 2);
      match Attributes(s, name, [])
      case Some((_, _, end)) => (End(Name(s, i + 2, name)), end)
      case None => (Nothing, |s| as uint32)
  }

  function BogusComment(s: Source, i: uint32): (r: (Token, uint32))
    requires i as int < |s|
    ensures i <= r.1 && r.1 as int <= |s|
  { var end := Find(s, i, '>'); (Comment(Kept(s[i..end])), if end < |s| as uint32 then end + 1 else end) }

  function Find(s: Source, i: uint32, c: char): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == c then i else Find(s, i + 1, c) }

  // Comments, <!DOCTYPE> and <![CDATA[ ... ]]>.
  function Declaration(s: Source, i: uint32, isForeign: bool): (r: (Token, uint32))
    requires i as int + 1 < |s|
    ensures i < r.1 && r.1 as int <= |s|
  {
    if Is(s, i + 2, '-') && Is(s, i + 3, '-') then
      if Is(s, i + 4, '>') then (Comment(""), i + 5)
      else if Is(s, i + 4, '-') && Is(s, i + 5, '>') then (Comment(""), i + 6)
      else var (end, next) := CommentEnd(s, i + 4); (Comment(Kept(s[i + 4..end])), next)
    else if Has(s, i + 2, "doctype") then DoctypeAt(s, i + 9)
    else if isForeign && i as int + 9 <= |s| && s[i + 2..i + 9] == "[CDATA[" then
      var end := CdataEnd(s, i + 9);
      (Characters(s[i + 9..end]), if end < |s| as uint32 then end + 3 else end)
    else if i as int + 2 == |s| then (Comment(""), i + 2)
    else BogusComment(s, i + 2)
  }

  // Where its text ends, and what comes after it.
  function CommentEnd(s: Source, i: uint32): (r: (uint32, uint32))
    requires i as int <= |s|
    ensures i <= r.0 <= r.1 && r.1 as int <= |s|
    decreases |s| - i as int
  {
    var n := |s| as uint32;
    if i == n then (n, n)
    else if s[i] != '-' then CommentEnd(s, i + 1)
    else if i + 1 == n then (i, n)
    else if s[i + 1] != '-' then CommentEnd(s, i + 1)
    else if i + 2 == n then (i, n)
    else if s[i + 2] == '>' then (i, i + 3)
    else if s[i + 2] == '!' && i + 3 == n then (i, n)
    else if s[i + 2] == '!' && s[i + 3] == '>' then (i, i + 4)
    else CommentEnd(s, i + 1)
  }

  function CdataEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s| && (r as int < |s| ==> r as int + 3 <= |s|)
    decreases |s| - i as int
  { if i == |s| as uint32 || (s[i] == ']' && Is(s, i + 1, ']') && Is(s, i + 2, '>')) then i else CdataEnd(s, i + 1) }

  // ---------------------------------------------------------------- tags

  // Of a tag, up to a space, / or >.
  function NameEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == '>' || s[i] == '/' || IsSpace(s[i]) then i else NameEnd(s, i + 1) }

  function AttributeEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == '=' || s[i] == '>' || s[i] == '/' || IsSpace(s[i]) then i else AttributeEnd(s, i + 1) }

  function Spaces(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && IsSpace(s[i]) then Spaces(s, i + 1) else i }

  // s[from..to] in small letters.
  function Name(s: Source, from: uint32, to: uint32): (r: string)
    requires from as int <= to as int <= |s|
  { seq(to as int - from as int, k requires 0 <= k < to as int - from as int => Lower(s[from as int + k])) }
  by method {
    // Most are in small letters already.
    var i := from;
    while i < to
      invariant from <= i <= to && forall k | from <= k < i :: Lower(s[k]) == s[k]
    {
      if Lower(s[i]) != s[i] {
        var out := new Buffer<char>();
        for k: uint32 := from to to
          invariant out.Valid() && fresh(out.Own()) && out.all == seq(k as int - from as int, j requires 0 <= j < k as int - from as int => Lower(s[from as int + j]))
        { out.Put(Lower(s[k])); }
        r := out.Contents();
        return;
      }
      i := i + 1;
    }
    return s[from..to];
  }

  // From behind the name of a tag to behind its >. None: the text ends before.
  function Attributes(s: Source, i: uint32, found: seq<(string, string)>): (r: Option<(seq<(string, string)>, bool, uint32)>)
    requires i as int <= |s| && Toml.AreDistinct(found) && |found| <= MaxAttributes as int
    ensures r.Some? ==> i < r.value.2 && r.value.2 as int <= |s| && Toml.AreDistinct(r.value.0) && |r.value.0| <= MaxAttributes as int
    decreases |s| - i as int
  {
    if i == |s| as uint32 then None
    else if s[i] == '>' then Some((found, false, i + 1))
    else if s[i] == '/' then (if Is(s, i + 1, '>') then Some((found, true, i + 2)) else Attributes(s, i + 1, found))
    else if IsSpace(s[i]) then Attributes(s, i + 1, found)
    else
      var end := AttributeEnd(s, i + 1);    // a = at the start is a part of the name
      var name := Name(s, i, end);
      var equals := Spaces(s, end);
      if !Is(s, equals, '=') then Attributes(s, equals, With(found, name, ""))
      else
        var start := Spaces(s, equals + 1);
        if start == |s| as uint32 then None
        else if s[start] == '"' || s[start] == '\'' then
          var close := Find(s, start + 1, s[start]);
          if close == |s| as uint32 then None else Attributes(s, close + 1, With(found, name, Value(s, start + 1, close)))
        else var close := BareEnd(s, start); Attributes(s, close, With(found, name, Value(s, start, close)))
  }

  function BareEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == '>' || IsSpace(s[i]) then i else BareEnd(s, i + 1) }

  // Of an attribute.
  function Value(s: Source, from: uint32, to: uint32): (r: string)
    requires from as int <= to as int <= |s|
  { Decode(Kept(s[from..to]), true) }
  by method {
    // Most are as they stand.
    r := s[from..to];
    for i: uint32 := from to to
      invariant forall k | 0 <= k < i as int - from as int :: r[k] != '&' && r[k] != '\0'
    { if s[i] == '&' || s[i] == '\0' { return Decode(Kept(r), true); } }
    assert Kept(r) == r;
  }

  // The first one with a name counts.
  function With(found: seq<(string, string)>, name: string, value: string): (r: seq<(string, string)>)
    requires Toml.AreDistinct(found) && |found| <= MaxAttributes as int
    ensures Toml.AreDistinct(r) && |r| <= MaxAttributes as int
  { if |found| as uint32 == MaxAttributes || Toml.PlaceOf(found, name).Some? then found else found + [(name, value)] }

  // ---------------------------------------------------------------- texts

  // \0 is U+FFFD in most places.
  function Kept(text: string): string { seq(|text|, k requires 0 <= k < |text| => if text[k] == '\0' then '\U{FFFD}' else text[k]) }
  by method {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i as int :: text[k] != '\0'
    { if text[i] == '\0' { return seq(|text|, k requires 0 <= k < |text| => if text[k] == '\0' then '\U{FFFD}' else text[k]); } }
    assert text == seq(|text|, k requires 0 <= k < |text| => if text[k] == '\0' then '\U{FFFD}' else text[k]);
    return text;
  }

  // With characters for &amp; and the like.
  function Decode(text: string, inAttribute: bool): (r: string)
    requires |text| < 0x7FFF_FFF0
    ensures '&' !in text ==> r == text
  { DecodeFrom(text, 0, 0, "", inAttribute) }

  function DecodeFrom(s: Source, start: uint32, i: uint32, done: string, inAttribute: bool): (r: string)
    requires start <= i && i as int <= |s|
    ensures '&' !in s[i..] ==> r == done + s[start..]
    decreases |s| - i as int
  {
    if i == |s| as uint32 then (if start == 0 && done == "" then assert s[0..] == s; s else done + s[start..])
    else if s[i] != '&' then assert s[i..] == [s[i]] + s[i + 1..]; DecodeFrom(s, start, i + 1, done, inAttribute)
    else
      assert s[i] in s[i..];
      match Reference(s, i, inAttribute)
      case Some((characters, end)) => DecodeFrom(s, end, end, done + s[start..i] + characters, inAttribute)
      case None => DecodeFrom(s, start, i + 1, done, inAttribute)
  }

  // &lt; &#60; &#x3C; and so on: the characters, and where it goes on.
  function Reference(s: Source, i: uint32, inAttribute: bool): (r: Option<(string, uint32)>)
    requires Is(s, i, '&')
    ensures r.Some? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    var n := |s| as uint32;
    if i + 1 == n then None
    else if s[i + 1] == '#' then
      if i + 2 < n && (s[i + 2] == 'x' || s[i + 2] == 'X') then Number(s, i + 3, 16, 0, false) else Number(s, i + 2, 10, 0, false)
    else
      var end := WordEnd(s, i + 1, i + 40);
      if end == i + 1 then None
      else
        var name := s[i + 1..end];
        var known := if Is(s, end, ';') then Common(name) else None;
        match known
        case Some(characters) => Some((characters, end + 1))
        case None =>
          match OldPart(name, if |name| < 6 then |name| else 6)
          case None => None
          case Some(k) =>
            // For the sake of old addresses, ?a=1&copy=2 stays in an attribute.
            var next := i + 1 + k as uint32;
            if inAttribute && next < n && (s[next] == '=' || IsLetter(s[next]) || IsDigit(s[next])) then None
            else match HtmlCharacters.Named(name[..k]) case Some(characters) => Some((characters, next)) case None => None
  }

  function Common(name: string): Option<string>
    requires forall c <- name :: HtmlCharacters.IsNamed(c)
  {
    if name == "amp" then Some("&") else if name == "lt" then Some("<") else if name == "gt" then Some(">") else if name == "quot" then Some("\"") else HtmlCharacters.Named(name)
  }

  // The longest one that is known without a semicolon.
  function OldPart(name: string, k: nat): (r: Option<nat>)
    requires k <= |name| && k <= 6 && forall c <- name :: HtmlCharacters.IsNamed(c)
    ensures r.Some? ==> 2 <= r.value <= |name| && r.value <= k
    decreases k
  { if k < 2 then None else if HtmlCharacters.IsOld(name[..k]) then Some(k) else OldPart(name, k - 1) }

  function WordEnd(s: Source, i: uint32, most: uint32): (r: uint32)
    requires i as int <= |s| && i <= most
    ensures i <= r <= most && r as int <= |s| && forall k | i <= k < r :: HtmlCharacters.IsNamed(s[k])
    decreases |s| - i as int
  { if i < |s| as uint32 && i < most && (IsLetter(s[i]) || IsDigit(s[i])) then WordEnd(s, i + 1, most) else i }

  function Number(s: Source, i: uint32, base: uint32, code: uint32, hasDigit: bool): (r: Option<(string, uint32)>)
    requires (base == 10 || base == 16) && code <= 0x11_0000 && i as int <= |s| + 1
    ensures r.Some? ==> i <= r.value.1 && r.value.1 as int <= |s|
    ensures r.Some? && !hasDigit ==> i < r.value.1
    decreases |s| + 1 - i as int
  {
    var digit := if i < |s| as uint32 then Toml.HexDigit(s[i]) else None;
    if digit.Some? && digit.value < base then Number(s, i + 1, base, if code * base + digit.value >= 0x11_0000 then 0x11_0000 else code * base + digit.value, true)
    else if !hasDigit || i as int > |s| then None
    else Some(([Character(code)], if Is(s, i, ';') then i + 1 else i))
  }

  // Numbers from 128 to 159 are those of Windows, as in very old pages.
  function Character(code: uint32): char {
    if code == 0 || code >= 0x11_0000 || 0xD800 <= code < 0xE000 then '\U{FFFD}'
    else if 0x80 <= code < 0xA0 then
      var windows := "\U{20AC}\U{81}\U{201A}\U{192}\U{201E}\U{2026}\U{2020}\U{2021}\U{2C6}\U{2030}\U{160}\U{2039}\U{152}\U{8D}\U{17D}\U{8F}\U{90}\U{2018}\U{2019}\U{201C}\U{201D}\U{2022}\U{2013}\U{2014}\U{2DC}\U{2122}\U{161}\U{203A}\U{153}\U{9D}\U{17E}\U{178}";
      windows[code - 0x80]
    else code as char
  }

  // ---------------------------------------------------------------- inside <title>, <style>, <script>

  // Where </name begins, for the one element that is open.
  function RawEnd(s: Source, i: uint32, name: string): (r: uint32)
    requires i as int <= |s| && |name| < 1000
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || (s[i] == '<' && IsEndOf(s, i, name)) then i else RawEnd(s, i + 1, name) }

  predicate IsEndOf(s: Source, i: uint32, name: string)
    requires i as int < |s| && |name| < 1000
  { Is(s, i + 1, '/') && Has(s, i + 2, name) && IsAtEnd(s, i + 2 + |name| as uint32) }

  predicate IsAtEnd(s: Source, i: uint32) { i < |s| as uint32 && (s[i] == '>' || s[i] == '/' || IsSpace(s[i])) }

  datatype InScript = Usual | InComment | InInner    // <!-- in a script, and <script> in that

  function ScriptEnd(s: Source, i: uint32, state: InScript := Usual): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then i
    else if s[i] == '<' then
      if IsEndOf(s, i, "script") then (if state == InInner then ScriptEnd(s, i + 1, InComment) else i)
      else if state == InComment && Has(s, i + 1, "script") && IsAtEnd(s, i + 7) then ScriptEnd(s, i + 1, InInner)
      else if state == Usual && Is(s, i + 1, '!') && Is(s, i + 2, '-') && Is(s, i + 3, '-') then ScriptEnd(s, i + 2, InComment)
      else ScriptEnd(s, i + 1, state)
    else if state != Usual && s[i] == '-' && Is(s, i + 1, '-') && Is(s, i + 2, '>') then ScriptEnd(s, i + 3, Usual)
    else ScriptEnd(s, i + 1, state)
  }

  // ---------------------------------------------------------------- <!DOCTYPE>

  // `i` is behind the word.
  function DoctypeAt(s: Source, i: uint32): (r: (Token, uint32))
    requires i as int <= |s|
    ensures i <= r.1 && r.1 as int <= |s|
  {
    var n := |s| as uint32;
    var start := Spaces(s, i);
    if start == n then (Doctype(None, None, None, true), n)
    else if s[start] == '>' then (Doctype(None, None, None, true), start + 1)
    else
      var end := WordOfDoctypeEnd(s, start);
      var name := Some(Name(s, start, end));
      var i := Spaces(s, end);
      if i == n then (Doctype(name, None, None, true), n)
      else if s[i] == '>' then (Doctype(name, None, None, false), i + 1)
      else if Has(s, i, "public") then
        var i := Spaces(s, i + 6);
        match Quoted(s, i)
        case None => (Doctype(name, None, None, true), Behind(s, i))
        case Some((public, isClosed, i)) =>
          if !isClosed then (Doctype(name, Some(public), None, true), if i < n then i + 1 else n)
          else
            var i := Spaces(s, i);
            if Is(s, i, '>') then (Doctype(name, Some(public), None, false), i + 1) else SystemOf(s, i, name, Some(public))
      else if Has(s, i, "system") then SystemOf(s, Spaces(s, i + 6), name, None)
      else (Doctype(name, None, None, true), Behind(s, i))
  }

  function SystemOf(s: Source, i: uint32, name: Option<string>, public: Option<string>): (r: (Token, uint32))
    requires i as int <= |s|
    ensures i <= r.1 && r.1 as int <= |s|
  {
    match Quoted(s, i)
    case None => (Doctype(name, public, None, true), Behind(s, i))
    case Some((system, isClosed, end)) =>
      if !isClosed then (Doctype(name, public, Some(system), true), if end < |s| as uint32 then end + 1 else end)
      else var i := Spaces(s, end); (Doctype(name, public, Some(system), i == |s| as uint32), Behind(s, i))
  }

  function Behind(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
  { var end := Find(s, i, '>'); if end < |s| as uint32 then end + 1 else end }

  // A text in quotes. It is not closed when a > or the end comes first.
  function Quoted(s: Source, i: uint32): (r: Option<(string, bool, uint32)>)
    requires i as int <= |s|
    ensures r.Some? ==> i <= r.value.2 && r.value.2 as int <= |s|
  {
    if !Is(s, i, '"') && !Is(s, i, '\'') then None
    else
      var end := QuoteEnd(s, i + 1, s[i]);
      if Is(s, end, s[i]) then Some((Kept(s[i + 1..end]), true, end + 1)) else Some((Kept(s[i + 1..end]), false, end))
  }

  function QuoteEnd(s: Source, i: uint32, quote: char): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == quote || s[i] == '>' then i else QuoteEnd(s, i + 1, quote) }

  function WordOfDoctypeEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i == |s| as uint32 || s[i] == '>' || IsSpace(s[i]) then i else WordOfDoctypeEnd(s, i + 1) }
}
