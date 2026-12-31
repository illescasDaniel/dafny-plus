// What a document is made of, and what both readers need.
module Plus.MarkdownText {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Plain = Text
  import Toml

  type Source = Toml.Source

  datatype Inline =
    | Text(text: string)
    | Code(text: string)
    | Emphasis(inside: seq<Inline>)
    | Strong(inside: seq<Inline>)
    | Struck(inside: seq<Inline>)
    | Link(url: string, title: string, inside: seq<Inline>)
    | Image(url: string, title: string, words: string)
    // A line that ends with two spaces or a backslash.
    | Break

  datatype Side = Usual | Left | Center | Right

  // T is what a paragraph has in it: first the text, then what the text means.
  datatype BlockOf<T> =
    | Paragraph(inside: T)
    | Heading(level: nat, inside: T)
    | CodeBlock(language: string, code: string)
    | Quote(blocks: seq<BlockOf<T>>)
    // `isTight`: there are no empty lines between the items, so their paragraphs need no space around them.
    | Bullets(items: seq<seq<BlockOf<T>>>, isTight: bool)
    | Numbered(first: nat, items: seq<seq<BlockOf<T>>>, isTight: bool)
    | Table(sides: seq<Side>, head: seq<T>, rows: seq<seq<T>>)
    | Rule

  type Block = BlockOf<seq<Inline>>
  type RawBlock = BlockOf<string>

  // [name]: url "title"
  type References = map<string, (string, string)>

  function Each<A, B>(items: seq<A>, f: A --> B): (r: seq<B>)
    requires forall item | item in items :: f.requires(item)
  { seq(|items|, k requires 0 <= k < |items| => f(items[k])) }

  // Up to a space, which may have been written as &#32;.
  function FirstWord(text: string): (r: string)
    ensures r <= text && forall c <- r :: !IsSpace(c)
  { text[..Plain.SkipWhile(text, 0, c => !IsSpace(c))] }

  function Flat<T>(items: seq<seq<T>>, i: nat := 0, done: seq<T> := []): seq<T>
    requires i <= |items|
    decreases |items| - i
  { if i == |items| then done else Flat(items, i + 1, done + items[i]) }

  function WordsOf(x: Inline): string {
    match x
    case Text(t) => t
    case Code(t) => t
    case Emphasis(inside) => Plain.Join(Each(inside, (y: Inline) requires y in inside => WordsOf(y)), "")
    case Strong(inside) => Plain.Join(Each(inside, (y: Inline) requires y in inside => WordsOf(y)), "")
    case Struck(inside) => Plain.Join(Each(inside, (y: Inline) requires y in inside => WordsOf(y)), "")
    case Link(_, _, inside) => Plain.Join(Each(inside, (y: Inline) requires y in inside => WordsOf(y)), "")
    case Image(_, _, words) => words
    case Break => "\n"
  }

  function Words(inside: seq<Inline>): string { Plain.Join(Each(inside, WordsOf), "") }

  // How far blocks and words in each other are looked at. The reader makes no more than about 100 of each.
  const MaxNested: nat := 220

  // Also those in quotes and lists.
  function Headings(blocks: seq<Block>, depth: nat := MaxNested): seq<(nat, string)>
    decreases depth
  {
    if depth == 0 then []
    else Flat(Each(blocks, (x: Block) =>
      match x
      case Heading(level, inside) => [(level, Words(inside))]
      case Quote(inside) => Headings(inside, depth - 1)
      case Bullets(items, _) => Flat(Each(items, (item: seq<Block>) => Headings(item, depth - 1)))
      case Numbered(_, items, _) => Flat(Each(items, (item: seq<Block>) => Headings(item, depth - 1)))
      case _ => []))
  }

  // ---------------------------------------------------------------- characters

  predicate Is(s: Source, i: uint32, c: char) { i < |s| as uint32 && s[i] == c }

  predicate IsBlank(c: char) { c == ' ' || c == '\t' }

  predicate IsSpace(c: char) { c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\U{B}' || c == '\U{C}' }

  // Also the spaces of other alphabets.
  predicate IsAnySpace(c: char) { IsSpace(c) || c == '\U{A0}' || c == '\U{1680}' || '\U{2000}' <= c <= '\U{200A}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' }

  predicate IsAsciiPunctuation(c: char) { '!' <= c <= '/' || ':' <= c <= '@' || '[' <= c <= '`' || '{' <= c <= '~' }

  // The blocks of Unicode that have punctuation and symbols, and not each character by itself.
  predicate IsPunctuation(c: char) {
    if c <= '\U{7F}' then IsAsciiPunctuation(c)
    else if c <= '\U{FF}' then ('\U{A1}' <= c <= '\U{BF}' && c !in "\U{AA}\U{AD}\U{B2}\U{B3}\U{B5}\U{B9}\U{BA}\U{BC}\U{BD}\U{BE}") || c == '\U{D7}' || c == '\U{F7}'
    else
      '\U{2010}' <= c <= '\U{2027}' || '\U{2030}' <= c <= '\U{205E}' || '\U{20A0}' <= c <= '\U{20C0}' || ('\U{2190}' <= c <= '\U{245F}') || ('\U{249C}' <= c <= '\U{24E9}')
      || '\U{2500}' <= c <= '\U{2775}' || '\U{2794}' <= c <= '\U{2BFF}' || '\U{3001}' <= c <= '\U{3003}' || '\U{3008}' <= c <= '\U{3020}' || '\U{FF01}' <= c <= '\U{FF0F}'
      || '\U{FF1A}' <= c <= '\U{FF20}' || '\U{FF3B}' <= c <= '\U{FF40}' || '\U{FF5B}' <= c <= '\U{FF65}' || c == '\U{37E}' || c == '\U{387}' || c == '\U{60C}' || c == '\U{61B}' || c == '\U{61F}'
      || '\U{1F000}' <= c <= '\U{1FAFF}'
  }

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' }

  predicate IsDigit(c: char) { '0' <= c <= '9' }

  function SkipBlanks(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end && (r < end ==> !IsBlank(s[r]))
    decreases end - i
  { if i < end && IsBlank(s[i]) then SkipBlanks(s, i + 1, end) else i }

  function SkipSpaces(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end && (r < end ==> !IsSpace(s[r]))
    decreases end - i
  { if i < end && IsSpace(s[i]) then SkipSpaces(s, i + 1, end) else i }

  // Without the spaces before `end`.
  function TrimBack(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
    decreases end
  { if i < end && IsSpace(s[end - 1]) then TrimBack(s, i, end - 1) else end }

  // The end of the characters that are c.
  function RunEnd(s: Source, i: uint32, end: uint32, c: char): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end && (r < end ==> s[r] != c)
    decreases end - i
  { if i < end && s[i] == c then RunEnd(s, i + 1, end, c) else i }

  // ---------------------------------------------------------------- &amp; and backslashes

  function DigitsEnd(s: Source, i: uint32, end: uint32, isHex: bool): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
    ensures forall k: uint32 | i <= k < r :: Digit(s[k], isHex).Some?
    decreases end - i
  { if i < end && Digit(s[i], isHex).Some? then DigitsEnd(s, i + 1, end, isHex) else i }

  function Digit(c: char, isHex: bool): (r: Option<uint32>)
    ensures r.Some? ==> r.value < 16
  {
    if IsDigit(c) then Some(c as uint32 - '0' as uint32)
    else if isHex && 'a' <= c <= 'f' then Some(c as uint32 - 'a' as uint32 + 10)
    else if isHex && 'A' <= c <= 'F' then Some(c as uint32 - 'A' as uint32 + 10)
    else None
  }

  function Number(s: Source, i: uint32, end: uint32, isHex: bool, done: uint32): (r: uint32)
    requires i <= end && end as int <= |s| && end - i <= 7 && done < 0x100_0000
    decreases end - i
  {
    if i == end || done > 0xF_FFFF then (if i == end then done else 0x110000)
    else match Digit(s[i], isHex) case Some(d) => Number(s, i + 1, end, isHex, done * (if isHex then 16 else 10) + d) case None => done
  }

  // The character behind an & and how far it goes; None: it is only an &.
  function EntityAt(s: Source, i: uint32, end: uint32): (r: Option<(string, uint32)>)
    requires i < end && end as int <= |s| && s[i] == '&'
    ensures r.Some? ==> i < r.value.1 <= end
  {
    if end - i >= 4 && s[i + 1] == '#' then
      var isHex := s[i + 2] == 'x' || s[i + 2] == 'X';
      var from := if isHex then i + 3 else i + 2;
      var to := DigitsEnd(s, from, end, isHex);
      if from == to || to - from > (if isHex then 6 else 7) || to == end || s[to] != ';' then None
      else var code := Number(s, from, to, isHex, 0); Some(([if code == 0 || code >= 0x110000 || 0xD800 <= code < 0xE000 then '\U{FFFD}' else code as char], to + 1))
    else
      var to := NameEnd(s, i + 1, end);
      if to == end || s[to] != ';' || to - i > 10 then None else var c := Named(s[i + 1..to]); if c == "" then None else Some((c, to + 1))
  }

  function NameEnd(s: Source, i: uint32, end: uint32): (r: uint32)
    requires i <= end && end as int <= |s|
    ensures i <= r <= end
    decreases end - i
  { if i < end && (IsLetter(s[i]) || IsDigit(s[i])) then NameEnd(s, i + 1, end) else i }

  // The names that people use, of the 2125 that HTML has. "": none of them.
  function Named(name: string): string {
    match name
    case "amp" => "&"
    case "lt" => "<"
    case "gt" => ">"
    case "quot" => "\""
    case "apos" => "'"
    case "nbsp" => "\U{A0}"
    case "copy" => "\U{A9}"
    case "reg" => "\U{AE}"
    case "trade" => "\U{2122}"
    case "hellip" => "\U{2026}"
    case "mdash" => "\U{2014}"
    case "ndash" => "\U{2013}"
    case "lsquo" => "\U{2018}"
    case "rsquo" => "\U{2019}"
    case "sbquo" => "\U{201A}"
    case "ldquo" => "\U{201C}"
    case "rdquo" => "\U{201D}"
    case "bdquo" => "\U{201E}"
    case "laquo" => "\U{AB}"
    case "raquo" => "\U{BB}"
    case "lsaquo" => "\U{2039}"
    case "rsaquo" => "\U{203A}"
    case "bull" => "\U{2022}"
    case "middot" => "\U{B7}"
    case "sect" => "\U{A7}"
    case "para" => "\U{B6}"
    case "dagger" => "\U{2020}"
    case "deg" => "\U{B0}"
    case "plusmn" => "\U{B1}"
    case "times" => "\U{D7}"
    case "divide" => "\U{F7}"
    case "minus" => "\U{2212}"
    case "frac12" => "\U{BD}"
    case "frac14" => "\U{BC}"
    case "frac34" => "\U{BE}"
    case "sup1" => "\U{B9}"
    case "sup2" => "\U{B2}"
    case "sup3" => "\U{B3}"
    case "micro" => "\U{B5}"
    case "infin" => "\U{221E}"
    case "ne" => "\U{2260}"
    case "le" => "\U{2264}"
    case "ge" => "\U{2265}"
    case "asymp" => "\U{2248}"
    case "radic" => "\U{221A}"
    case "sum" => "\U{2211}"
    case "forall" => "\U{2200}"
    case "exist" => "\U{2203}"
    case "isin" => "\U{2208}"
    case "and" => "\U{2227}"
    case "or" => "\U{2228}"
    case "larr" => "\U{2190}"
    case "uarr" => "\U{2191}"
    case "rarr" => "\U{2192}"
    case "darr" => "\U{2193}"
    case "harr" => "\U{2194}"
    case "rArr" => "\U{21D2}"
    case "hArr" => "\U{21D4}"
    case "euro" => "\U{20AC}"
    case "pound" => "\U{A3}"
    case "yen" => "\U{A5}"
    case "cent" => "\U{A2}"
    case "iexcl" => "\U{A1}"
    case "iquest" => "\U{BF}"
    case "ordf" => "\U{AA}"
    case "ordm" => "\U{BA}"
    case "shy" => "\U{AD}"
    case "ensp" => "\U{2002}"
    case "emsp" => "\U{2003}"
    case "thinsp" => "\U{2009}"
    case "zwnj" => "\U{200C}"
    case "zwj" => "\U{200D}"
    case "auml" => "\U{E4}"
    case "ouml" => "\U{F6}"
    case "uuml" => "\U{FC}"
    case "Auml" => "\U{C4}"
    case "Ouml" => "\U{D6}"
    case "Uuml" => "\U{DC}"
    case "szlig" => "\U{DF}"
    case "eacute" => "\U{E9}"
    case "Eacute" => "\U{C9}"
    case "egrave" => "\U{E8}"
    case "aacute" => "\U{E1}"
    case "Aacute" => "\U{C1}"
    case "agrave" => "\U{E0}"
    case "iacute" => "\U{ED}"
    case "Iacute" => "\U{CD}"
    case "oacute" => "\U{F3}"
    case "Oacute" => "\U{D3}"
    case "uacute" => "\U{FA}"
    case "Uacute" => "\U{DA}"
    case "ntilde" => "\U{F1}"
    case "Ntilde" => "\U{D1}"
    case "ccedil" => "\U{E7}"
    case "Ccedil" => "\U{C7}"
    case _ => ""
  }

  // A part of the text with its \* and &amp; as what they mean.
  function Unescaped(s: Source, i: uint32, end: uint32, start: uint32, done: string): string
    requires start <= i <= end && end as int <= |s|
    decreases end - i
  {
    if i == end then done + s[start..end]
    else if s[i] == '\\' && i + 1 < end && IsAsciiPunctuation(s[i + 1]) then Unescaped(s, i + 2, end, i + 1, done + s[start..i])
    else if s[i] == '&' then
      (match EntityAt(s, i, end)
       case Some((c, next)) => Unescaped(s, next, end, next, done + s[start..i] + c)
       case None => Unescaped(s, i + 1, end, start, done))
    else Unescaped(s, i + 1, end, start, done)
  }

  // ---------------------------------------------------------------- links: [words](url "title") and [name]: url "title"

  const MaxLabel: uint32 := 999

  // Names of references are the same when only the case and the spaces differ.
  function Label(s: Source, i: uint32, end: uint32): string
    requires i <= end && end as int <= |s|
  {
    var from := SkipSpaces(s, i, end);
    LabelFrom(s, from, TrimBack(s, from, end), "")
  }

  function LabelFrom(s: Source, i: uint32, end: uint32, done: string): string
    requires i <= end && end as int <= |s|
    decreases end - i
  { if i == end then done else if IsSpace(s[i]) then LabelFrom(s, SkipSpaces(s, i + 1, end), end, done + " ") else LabelFrom(s, i + 1, end, done + Small(s[i])) }

  // Letters of Latin, Greek and Cyrillic.
  function Small(c: char): string {
    if c <= '\U{7F}' then (if 'A' <= c <= 'Z' then [(c as uint32 + 32) as char] else [c])
    else if ('\U{C0}' <= c <= '\U{DE}' && c != '\U{D7}') || ('\U{391}' <= c <= '\U{3A9}' && c != '\U{3A2}') || '\U{410}' <= c <= '\U{42F}' then [(c as uint32 + 32) as char]
    else if '\U{400}' <= c <= '\U{40F}' then [(c as uint32 + 80) as char]
    else if '\U{100}' <= c <= '\U{137}' && c != '\U{130}' && c != '\U{131}' && c as uint32 % 2 == 0 then [(c as uint32 + 1) as char]
    else if c == '\U{DF}' || c == '\U{1E9E}' then "ss"
    else if c == '\U{3C2}' then "\U{3C3}"
    else [c]
  }

  // The ] of a name that begins at i, behind the [.
  function LabelEnd(s: Source, i: uint32, from: uint32): (r: Option<uint32>)
    requires from <= i && i as int <= |s|
    ensures r.Some? ==> i <= r.value && Is(s, r.value, ']')
    decreases |s| - i as int
  {
    if i >= |s| as uint32 || s[i] == '[' || i - from > MaxLabel then None
    else if s[i] == ']' then Some(i)
    else if s[i] == '\\' && i + 1 < |s| as uint32 then LabelEnd(s, i + 2, from)
    else LabelEnd(s, i + 1, from)
  }

  // <url with spaces> or url.
  function UrlAt(s: Source, i: uint32): (r: Option<(string, uint32)>)
    requires i as int <= |s|
    ensures r.Some? ==> i <= r.value.1 && r.value.1 as int <= |s|
  {
    if Is(s, i, '<') then
      (match PointyEnd(s, i + 1) case Some(end) => Some((Unescaped(s, i + 1, end, i + 1, ""), end + 1)) case None => None)
    else
      match BareEnd(s, i, 0)
      case Some(end) => Some((Unescaped(s, i, end, i, ""), end))
      case None => None
  }

  function PointyEnd(s: Source, i: uint32): (r: Option<uint32>)
    requires i as int <= |s|
    ensures r.Some? ==> i <= r.value && Is(s, r.value, '>')
    decreases |s| - i as int
  {
    if i >= |s| as uint32 || s[i] == '\n' || s[i] == '<' then None
    else if s[i] == '>' then Some(i)
    else if s[i] == '\\' && i + 1 < |s| as uint32 && s[i + 1] != '\n' then PointyEnd(s, i + 2)
    else PointyEnd(s, i + 1)
  }

  // Parentheses in it have to be in pairs.
  function BareEnd(s: Source, i: uint32, open: uint32): (r: Option<uint32>)
    requires i as int <= |s| && open <= 32
    ensures r.Some? ==> i <= r.value && r.value as int <= |s|
    decreases |s| - i as int
  {
    if i >= |s| as uint32 || s[i] <= ' ' || s[i] == '\U{7F}' then (if open == 0 then Some(i) else None)
    else if s[i] == '\\' && i + 1 < |s| as uint32 && IsAsciiPunctuation(s[i + 1]) then BareEnd(s, i + 2, open)
    else if s[i] == '(' then (if open == 32 then None else BareEnd(s, i + 1, open + 1))
    else if s[i] == ')' then (if open == 0 then Some(i) else BareEnd(s, i + 1, open - 1))
    else BareEnd(s, i + 1, open)
  }

  // "title", 'title' or (title).
  function TitleAt(s: Source, i: uint32): (r: Option<(string, uint32)>)
    requires i as int <= |s|
    ensures r.Some? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    if !Is(s, i, '"') && !Is(s, i, '\'') && !Is(s, i, '(') then None
    else match TitleEnd(s, i + 1, if s[i] == '(' then ')' else s[i]) case Some(end) => Some((Unescaped(s, i + 1, end, i + 1, ""), end + 1)) case None => None
  }

  function TitleEnd(s: Source, i: uint32, close: char): (r: Option<uint32>)
    requires i as int <= |s|
    ensures r.Some? ==> i <= r.value && r.value as int < |s|
    decreases |s| - i as int
  {
    if i >= |s| as uint32 || (close == ')' && s[i] == '(') then None
    else if s[i] == close then Some(i)
    else if s[i] == '\\' && i + 1 < |s| as uint32 then TitleEnd(s, i + 2, close)
    else TitleEnd(s, i + 1, close)
  }
}
