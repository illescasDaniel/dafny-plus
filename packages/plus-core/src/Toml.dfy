// Plus.Toml: TOML 1.1 (https://toml.io), read into Json, so that a schema can make your own datatype of it, and written from it.
module Plus.Toml {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened Json
  import Date
  import Format
  import Parse_ = Parse
  import Schema
  import Text

  // ---------------------------------------------------------------- tables that are being made

  // Who made a table decides who may add to it: [a.b] makes b, and a too, which may still get a header of its own; a.b = 1 makes a, and only keys next to it add to that.
  datatype Made = Header | Above | Dotted

  // Names in their order, and what they name: with many of them, one is found and changed about as fast as with few. A list of tables grows at its end, the last one.
  // `version` is another one after each change. It comes first and means nothing: a .NET map compares what was there with what is put there, and so sees
  // at once that it is not the same.
  datatype Node =
    | Leaf(value: Json)
    | Table(version: nat, names: seq<string>, all: map<string, Node>, made: Made)
    | Tables(before: seq<Node>, last: Node)

  const Empty := Table(0, [], map[], Header)

  ghost predicate AreDistinct<T>(fields: seq<(string, T)>) { forall i, j | 0 <= i < j < |fields| :: fields[i].0 != fields[j].0 }

  // No object has a name twice.
  ghost predicate HasDistinctNames(json: Json) {
    match json
    case Array(items) => forall i | 0 <= i < |items| :: HasDistinctNames(items[i])
    case Object(fields) => AreDistinct(fields) && forall i | 0 <= i < |fields| :: HasDistinctNames(fields[i].1)
    case _ => true
  }

  ghost predicate IsRight(node: Node) {
    match node
    case Leaf(value) => HasDistinctNames(value)
    case Table(_, names, all, _) => (forall i, j | 0 <= i < j < |names| :: names[i] != names[j]) && (forall name :: name in names <==> name in all) && forall name | name in all :: IsRight(all[name])
    case Tables(before, last) => last.Table? && IsRight(last) && forall i | 0 <= i < |before| :: IsRight(before[i])
  }

  function PlaceOf<T>(fields: seq<(string, T)>, name: string, i: nat := 0): (r: Option<nat>)
    requires i <= |fields| && forall j | 0 <= j < i :: fields[j].0 != name
    ensures r.Some? ==> r.value < |fields| && fields[r.value].0 == name
    ensures r.None? ==> forall j | 0 <= j < |fields| :: fields[j].0 != name
    decreases |fields| - i
  { if i == |fields| then None else if fields[i].0 == name then Some(i) else PlaceOf(fields, name, i + 1) }
  by method {
    if |fields| >= 0x7FFF_FFFF { return if i == |fields| then None else if fields[i].0 == name then Some(i) else PlaceOf(fields, name, i + 1); }
    for j: uint32 := i as uint32 to |fields| as uint32
      invariant forall k | 0 <= k < j as int :: fields[k].0 != name
      invariant PlaceOf(fields, name, i) == PlaceOf(fields, name, j as nat)
    { if fields[j].0 == name { return Some(j as nat); } }
    return None;
  }

  // What is put into a table is right, when what was there is.
  ghost predicate Keeps(change: Option<Node> -> Result<Node, string>) { forall o :: change(o).Success? && (o.Some? ==> IsRight(o.value)) ==> IsRight(change(o).value) }

  ghost predicate WasPut(node: Node, path: seq<string>, change: Option<Node> -> Result<Node, string>) { exists o :: change(o).Success? && At(node, path) == Some(change(o).value) }

  // The table with something else at a path. `change` gets what is there now. `isKey`: the path is that of a.b = 1, and not of [a.b].
  function Change(node: Node, path: seq<string>, k: nat, isKey: bool, change: Option<Node> -> Result<Node, string>): (r: Result<Node, string>)
    requires node.Table? && k < |path| && IsRight(node) && Keeps(change)
    ensures r.Success? ==> r.value.Table? && IsRight(r.value) && r.value.made == node.made && WasPut(r.value, path[k..], change)
    decreases |path| - k, 0
  {
    var name := path[k];
    var there: Option<Node> := if name in node.all then Some(node.all[name]) else None;
    var new_ :- if k + 1 == |path| then change(there) else ChangeIn(there, path, k + 1, isKey, change);
    assert path[k..][0] == path[k] && path[k..][1..] == path[k + 1..];
    assert k + 1 == |path| ==> path[k + 1..] == [] && At(new_, path[k + 1..]) == Some(new_);
    assert WasPut(new_, path[k + 1..], change);
    Success(Table(node.version + 1, if there.Some? then node.names else node.names + [name], node.all[name := new_], node.made))
  }

  function ChangeIn(there: Option<Node>, path: seq<string>, k: nat, isKey: bool, change: Option<Node> -> Result<Node, string>): (r: Result<Node, string>)
    requires 0 < k < |path| && (there.Some? ==> IsRight(there.value)) && Keeps(change)
    ensures r.Success? ==> IsRight(r.value) && WasPut(r.value, path[k..], change)
    decreases |path| - k, 1
  {
    match there
    case None => Change(Table(0, [], map[], if isKey then Dotted else Above), path, k, isKey, change)
    case Some(Leaf(_)) => Failure(Name(path[..k]) + " has a value already")
    case Some(Table(version, names, all, made)) =>
      if !isKey then Change(there.value, path, k, isKey, change)
      else if made == Header then Failure(Name(path[..k]) + " has its own [ ]: its keys go there")
      else Change(Table(version, names, all, Dotted), path, k, isKey, change)
    case Some(Tables(before, last)) =>
      if isKey then Failure(Name(path[..k]) + " is a list")
      else
        var new_ :- Change(last, path, k, isKey, change);
        assert At(Tables(before, new_), path[k..]) == At(new_, path[k..]);
        Success(Tables(before, new_))
  }

  // What is at a path. Of a list of tables it is the last one that a path leads into.
  ghost function At(node: Node, path: seq<string>): Option<Node>
    decreases |path|
  {
    if path == [] then Some(node)
    else
      match node
      case Table(_, _, all, _) => if path[0] in all then At(all[path[0]], path[1..]) else None
      case Tables(_, last) => if last.Table? && path[0] in last.all then At(last.all[path[0]], path[1..]) else None
      case Leaf(_) => None
  }

  function JsonOf(node: Node): (r: Json)
    ensures IsRight(node) ==> HasDistinctNames(r)
  {
    match node
    case Leaf(value) => value
    case Table(_, names, all, _) => Object(seq(|names|, i requires 0 <= i < |names| => (names[i], if names[i] in all then JsonOf(all[names[i]]) else Null)))
    case Tables(before, last) =>
      var items := seq(|before| + 1, i requires 0 <= i <= |before| => JsonOf(if i < |before| then before[i] else last));
      assert IsRight(node) ==> forall i | 0 <= i < |items| :: HasDistinctNames(items[i]) by {
        if IsRight(node) { forall i | 0 <= i < |items| ensures HasDistinctNames(items[i]) { var one := if i < |before| then before[i] else last; assert IsRight(one); assert items[i] == JsonOf(one); } }
      }
      Array(items)
  }

  // a."b c"
  function Name(path: seq<string>): string { if path == [] then "" else WriteKey(path[0]) + (if |path| == 1 then "" else ".") + Name(path[1..]) }

  // ---------------------------------------------------------------- reading

  // Positions are small numbers, which makes reading fast.
  type Source = s: string | |s| < 0x7FFF_FFF0

  datatype Problem = Problem(message: string, at: uint32)

  // What was read, and where it goes on.
  type Read<T> = Result<(T, uint32), Problem>

  // The number of the line in which `at` is. A line ends with \n, with \r\n, or with \r alone, for formats that know that.
  function LineAt(s: string, at: nat): string {
    var before := if at <= |s| then s[..at] else s;
    var n := if '\r' in before then |Text.Split(Text.Replace(Text.Replace(before, "\r\n", "\n"), "\r", "\n"), '\n')| else 1 + Text.Count(before, '\n');
    "line " + Format.Nat(n) + ": "
  }

  function Wrong<T>(message: string, i: uint32): Read<T> { Failure(Problem(message, i)) }

  predicate Is(s: Source, i: uint32, c: char) { i < |s| as uint32 && s[i] == c }

  // Whether these three quotes are there.
  predicate AreThree(s: Source, i: uint32, c: char)
    requires i as int <= |s|
  { |s| as uint32 - i >= 3 && s[i] == c && s[i + 1] == c && s[i + 2] == c }

  function Blanks(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && (s[i] == ' ' || s[i] == '\t') then Blanks(s, i + 1) else i }

  // The end of a line, or of the text. Some systems write \r\n.
  function LineEnd(s: Source, i: uint32): (r: Option<uint32>)
    requires i as int <= |s|
    ensures r.Some? ==> i <= r.value && r.value as int <= |s| && (i as int < |s| ==> i < r.value)
  {
    if i == |s| as uint32 then Some(i)
    else if s[i] == '\n' then Some(i + 1)
    else if s[i] == '\r' && Is(s, i + 1, '\n') then Some(i + 2)
    else None
  }

  // Control characters are not allowed as they are.
  predicate IsShown(c: char) { (' ' <= c && c != '\U{7F}') || c == '\t' }

  function CommentEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && IsShown(s[i]) then CommentEnd(s, i + 1) else i }

  // The rest of a line: blanks, and perhaps a comment.
  function Rest(s: Source, i: uint32): (r: Result<uint32, Problem>)
    requires i as int <= |s|
    ensures r.Success? ==> i <= r.value && r.value as int <= |s| && (i as int < |s| ==> i < r.value)
  {
    var j := Blanks(s, i);
    var k := if Is(s, j, '#') then CommentEnd(s, j) else j;
    match LineEnd(s, k)
    case Some(end) => Success(end)
    case None => Failure(Problem(if k > j then "a comment has a character that is not allowed" else "expected the end of the line", k))
  }

  // Blanks, lines and comments.
  function Space(s: Source, i: uint32): (r: Result<uint32, Problem>)
    requires i as int <= |s|
    ensures r.Success? ==> i <= r.value && r.value as int <= |s| && (r.value as int < |s| ==> s[r.value] != '#')
    decreases |s| - i as int
  {
    var j := Blanks(s, i);
    if j == |s| as uint32 then Success(j)
    else if s[j] == '\n' || s[j] == '\r' || s[j] == '#' then var next :- Rest(s, j); Space(s, next)
    else Success(j)
  }

  // ---- keys

  predicate IsBare(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '_' || c == '-' }

  function BareEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && IsBare(s[i]) then BareEnd(s, i + 1) else i }

  function KeyPart(s: Source, i: uint32): (r: Read<string>)
    requires i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    if Is(s, i, '"') || Is(s, i, '\'') then (if AreThree(s, i, s[i]) then Wrong("a key has no \"\"\"", i) else QuotedAt(s, i))
    else
      var end := BareEnd(s, i);
      if end == i then Wrong("expected a key", i) else Success((s[i..end], end))
  }

  // a.b."c d", with blanks around the dots.
  function KeyAt(s: Source, i: uint32, before: seq<string> := []): (r: Read<seq<string>>)
    requires i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && |r.value.0| > 0
    decreases |s| - i as int
  {
    var (part, end) :- KeyPart(s, i);
    var next := Blanks(s, end);
    if |before| == MaxDepth then Wrong("a key has too many parts", i)
    else if Is(s, next, '.') then KeyAt(s, Blanks(s, next + 1), before + [part]) else Success((before + [part], next))
  }

  // ---- texts

  function QuotedAt(s: Source, i: uint32): (r: Read<string>)
    requires i as int < |s| && (s[i] == '"' || s[i] == '\'')
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    if AreThree(s, i, s[i]) then
      var start := match LineEnd(s, i + 3) case Some(next) => next case None => i + 3;    // a line end right after them does not count
      if s[i] == '"' then EscapedAt(s, start, true, start, "") else PlainAt(s, start, true, start)
    else if s[i] == '"' then EscapedAt(s, i + 1, false, i + 1, "")
    else PlainAt(s, i + 1, false, i + 1)
  }

  // Three quotes end a text of several lines, and up to two more before them belong to it.
  function Quotes(s: Source, i: uint32, c: char): (n: uint32)
    requires i as int <= |s|
    ensures n <= 5 && i as int + n as int <= |s|
  { if !AreThree(s, i, c) then 0 else if !Is(s, i + 3, c) then 3 else if !Is(s, i + 4, c) then 4 else 5 }

  // '...' and '''...''' from `start` on.
  function PlainAt(s: Source, i: uint32, isLong: bool, start: uint32): (r: Read<string>)
    requires start <= i && i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Wrong("a text has no end", start)
    else if s[i] == '\'' && !isLong then Success((s[start..i], i + 1))
    else if s[i] == '\'' && AreThree(s, i, '\'') then var n := Quotes(s, i, '\''); Success((s[start..i + n - 3], i + n))
    else if IsShown(s[i]) then PlainAt(s, i + 1, isLong, start)
    else if isLong && LineEnd(s, i).Some? then PlainAt(s, LineEnd(s, i).value, isLong, start)
    else Wrong(if s[i] == '\n' || s[i] == '\r' then "a text goes over the end of its line: that needs '''" else "a text has a character that is not allowed", i)
  }

  // "..." and """...""": `done` is what was read before `start`.
  function EscapedAt(s: Source, i: uint32, isLong: bool, start: uint32, done: string): (r: Read<string>)
    requires start <= i && i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
    decreases |s| - i as int
  {
    if i == |s| as uint32 then Wrong("a text has no end", start)
    else if s[i] == '"' && !isLong then Success((done + s[start..i], i + 1))
    else if s[i] == '"' && AreThree(s, i, '"') then var n := Quotes(s, i, '"'); Success((done + s[start..i + n - 3], i + n))
    else if s[i] == '\\' then
      var line := if isLong && i + 1 < |s| as uint32 then LineEnd(s, Blanks(s, i + 1)) else None;
      if line.Some? then var next := SkipLines(s, line.value); EscapedAt(s, next, isLong, next, done + s[start..i])
      else
        var (c, next) :- EscapeAt(s, i);
        EscapedAt(s, next, isLong, next, done + s[start..i] + [c])
    else if IsShown(s[i]) then EscapedAt(s, i + 1, isLong, start, done)
    else if isLong && LineEnd(s, i).Some? then EscapedAt(s, LineEnd(s, i).value, isLong, start, done)
    else Wrong(if s[i] == '\n' || s[i] == '\r' then "a text goes over the end of its line: that needs \"\"\"" else "a text has a character that is not allowed", i)
  }

  // After a \ at the end of a line.
  function SkipLines(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  {
    var j := Blanks(s, i);
    match LineEnd(s, j)
    case Some(next) => if j == |s| as uint32 then j else SkipLines(s, next)
    case None => j
  }

  function EscapeAt(s: Source, i: uint32): (r: Read<char>)
    requires i as int < |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    if i + 1 == |s| as uint32 then Wrong("a \\ stands alone", i)
    else
      match s[i + 1]
      case 'n' => Success(('\n', i + 2))
      case 't' => Success(('\t', i + 2))
      case '"' => Success(('"', i + 2))
      case '\\' => Success(('\\', i + 2))
      case 'r' => Success(('\r', i + 2))
      case 'b' => Success(('\U{8}', i + 2))
      case 'f' => Success(('\U{C}', i + 2))
      case 'e' => Success(('\U{1B}', i + 2))
      case 'x' => CodeAt(s, i, 2, i + 2, 0)
      case 'u' => CodeAt(s, i, 4, i + 2, 0)
      case 'U' => CodeAt(s, i, 8, i + 2, 0)
      case c => Wrong("\\" + Text.Printable([c]) + " is not known; a \\ is written \\\\, or the text in ' '", i)
  }

  function HexDigit(c: char): Option<uint32> {
    if '0' <= c <= '9' then Some(c as uint32 - '0' as uint32) else if 'a' <= c <= 'f' then Some(c as uint32 - 'a' as uint32 + 10) else if 'A' <= c <= 'F' then Some(c as uint32 - 'A' as uint32 + 10) else None
  }

  function CodeAt(s: Source, i: uint32, left: uint32, at: uint32, code: uint32): (r: Read<char>)
    requires i < at && at as int <= |s| && left <= 8
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
    decreases left
  {
    if left == 0 then (if code < 0xD800 || 0xE000 <= code < 0x11_0000 then Success((code as char, at)) else Wrong("there is no character with this number", i))
    else if at == |s| as uint32 || HexDigit(s[at]).None? || code >= 0x100_0000 then Wrong("an escape is \\xHH, \\uHHHH or \\UHHHHHHHH", i)
    else CodeAt(s, i, left - 1, at + 1, code * 16 + HexDigit(s[at]).value)
  }

  // ---- numbers, dates and words

  predicate IsWord(c: char) { IsBare(c) || c == '+' || c == '.' || c == ':' }

  function WordEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if i < |s| as uint32 && IsWord(s[i]) then WordEnd(s, i + 1) else i }

  predicate IsDigit(c: char) { '0' <= c <= '9' }
  predicate IsDigitAt(s: Source, i: uint32) { i < |s| as uint32 && IsDigit(s[i]) }

  function WordAt(s: Source, i: uint32): (r: Read<Json>)
    requires i as int < |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && HasDistinctNames(r.value.0)
  {
    var end := WordEnd(s, i);
    if end == i then Wrong("expected a value", i)
    else if s[i] == 't' && s[i..end] == "true" then Success((Bool(true), end))
    else if s[i] == 'f' && s[i..end] == "false" then Success((Bool(false), end))
    else if end - i > 4 && s[i + 2] == ':' then
      var time :- TimeAt(s, i);
      if time.1 == end then Success((String(time.0), end)) else Wrong("a time is 07:32:00", i)
    else if end - i > 9 && s[i + 4] == '-' && s[i + 7] == '-' then DateAt(s, i, end)
    else
      match NumberOf(s[i..end])
      case Some(number) => Success((number, end))
      // The message does not repeat it: it can be a secret whose quotes were forgotten.
      case None => if end - i > 1000 && NumberOf(s[i..i + 1000]).Some? then Wrong("a number has more than 1000 digits", i) else Wrong(if IsDigit(s[i]) || s[i] == '+' || s[i] == '-' then (if s[i..end] in ["+inf", "-inf", "+nan", "-nan"] then s[i..end] + " is no exact number, and those are the only ones here" else "this is not a number")
                         else if s[i..end] in ["inf", "nan"] then s[i..end] + " is no exact number, and those are the only ones here" else "a text needs quotes", i)
  }

  // 1979-05-27, and perhaps T07:32:00.5-07:00. It is kept as text, written as RFC 3339 has it.
  function DateAt(s: Source, i: uint32, end: uint32): (r: Read<Json>)
    requires i < end && end as int <= |s| && end - i > 9
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && r.value.0.String?
  {
    if Date.ParseDate(s[i..i + 10]).Failure? then Wrong("there is no such day, or it is not written as 1979-05-27", i)
    else
      var hasTime := if end == i + 10 then end < |s| as uint32 && s[end] == ' ' && IsDigitAt(s, end + 1) else s[i + 10] == 'T' || s[i + 10] == 't';
      if !hasTime then (if end == i + 10 then Success((String(s[i..end]), end)) else Wrong("a date is 1979-05-27, or 1979-05-27T07:32:00Z", i))
      else
        var (time, after) :- TimeAt(s, i + 11);
        var date := s[i..i + 10] + "T" + time;
        if Is(s, after, 'Z') || Is(s, after, 'z') then Done(s, i, date + "Z", after + 1)
        else if Is(s, after, '+') || Is(s, after, '-') then
          if TwoAt(s, after + 1, 23) && Is(s, after + 3, ':') && TwoAt(s, after + 4, 59) then Done(s, i, date + s[after..after + 6], after + 6) else Wrong("an offset is Z or +02:00", after)
        else Done(s, i, date, after)
  }

  function Done(s: Source, i: uint32, text: string, end: uint32): (r: Read<Json>)
    requires i < end && end as int <= |s|
    ensures r.Success? ==> r.value == (String(text), end)
  { if end < |s| as uint32 && IsWord(s[end]) then Wrong("a date is 1979-05-27, or 1979-05-27T07:32:00Z", i) else Success((String(text), end)) }

  // Two digits, up to `most`.
  predicate TwoAt(s: Source, i: uint32, most: uint32)
    ensures TwoAt(s, i, most) ==> i as int + 2 <= |s|
  { i < 0xFFFF_FFF0 && IsDigitAt(s, i) && IsDigitAt(s, i + 1) && (s[i] as uint32 - '0' as uint32) * 10 + (s[i + 1] as uint32 - '0' as uint32) <= most }

  function DigitsEnd(s: Source, i: uint32): (r: uint32)
    requires i as int <= |s|
    ensures i <= r && r as int <= |s|
    decreases |s| - i as int
  { if IsDigitAt(s, i) then DigitsEnd(s, i + 1) else i }

  // 07:32, 07:32:00 or 07:32:00.25: always written with the seconds.
  function TimeAt(s: Source, i: uint32): (r: Read<string>)
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s|
  {
    if !(TwoAt(s, i, 23) && Is(s, i + 2, ':') && TwoAt(s, i + 3, 59)) then Wrong("a time is 07:32:00", i)
    else if !Is(s, i + 5, ':') then Success((s[i..i + 5] + ":00", i + 5))
    else if !TwoAt(s, i + 6, 60) then Wrong("a time is 07:32:00", i)
    else if !Is(s, i + 8, '.') then Success((s[i..i + 8], i + 8))
    else
      var end := DigitsEnd(s, i + 9);
      if end == i + 9 then Wrong("a time is 07:32:00", i) else Success((s[i..end], end))
  }

  // Digits, and a _ only between two of them.
  predicate AreDigits(w: string, radix: Parse_.Radix) {
    w != "" && w[0] != '_' && w[|w| - 1] != '_' && forall k | 0 <= k < |w| :: (w[k] == '_' && k > 0 && w[k - 1] != '_') || Parse_.IsDigitIn(w[k], radix)
  }

  function ValueOf(w: string, radix: Parse_.Radix): Option<nat> {
    if !AreDigits(w, radix) then None else match Parse_.NatIn(Text.Replace(w, "_", ""), radix) case Success(n) => Some(n) case Failure(_) => None
  }

  // 42, -17, 1_000, 0xff, 0.5, 6.02e23: exactly.
  function NumberOf(w: string): (r: Option<Json>)
    ensures r.Some? ==> r.value.Number?
  {
    if w == "" || |w| > MaxDigits then None
    else if w[0] == '-' then (match SizeOf(w[1..]) case Some(Number(m, e)) => Some(Number(-m, e)) case _ => None)
    else if w[0] == '+' then SizeOf(w[1..])
    else if w[0] == '0' && |w| > 2 && w[1] in "xob" then
      (match ValueOf(w[2..], if w[1] == 'x' then 16 else if w[1] == 'o' then 8 else 2) case Some(n) => Some(Number(n, 0)) case None => None)
    else SizeOf(w)
  }

  function SizeOf(w: string): (r: Option<Json>)
    ensures r.Some? ==> r.value.Number?
  {
    if 0 < |w| < 19 && (w[0] != '0' || |w| == 1) && AllDigits(w, 0) then Some(Number(SmallOf(w, 0, 0) as int, 0))
    else
      var e := Text.SkipWhile(w, 0, c => c != 'e' && c != 'E');
      var dot := Text.SkipWhile(w[..e], 0, c => c != '.');
      var whole, fraction := w[..dot], if dot < e then w[dot + 1..e] else "";
      if !AreDigits(whole, 10) || (whole[0] == '0' && |whole| > 1) || (dot < e && !AreDigits(fraction, 10)) then None
      else
        var power := if e == |w| then Some(0) else PowerOf(w[e + 1..]);
        match (ValueOf(whole + fraction, 10), power)
        case (Some(m), Some(n)) => Some(Number(m, n - |Text.Replace(fraction, "_", "")|))
        case _ => None
  }

  function PowerOf(w: string): Option<int> {
    if w == "" then None
    else if w[0] == '-' then (match ValueOf(w[1..], 10) case Some(n) => Some(-(n as int)) case None => None)
    else match ValueOf(if w[0] == '+' then w[1..] else w, 10) case Some(n) => Some(n as int) case None => None
  }

  predicate AllDigits(w: string, i: uint32)
    requires |w| < 19 && i as int <= |w|
    ensures AllDigits(w, i) ==> forall k | i as int <= k < |w| :: IsDigit(w[k])
    decreases |w| - i as int
  { if i == |w| as uint32 then true else if IsDigit(w[i]) then AllDigits(w, i + 1) else false }

  function SmallOf(w: string, i: uint32, n: uint64): uint64
    requires |w| < 19 && i as int <= |w| && forall k | 0 <= k < |w| :: IsDigit(w[k])
    requires n as int < Tens(i as nat)
    decreases |w| - i as int
  {
    TensGrow(i as nat);
    if i == |w| as uint32 then n
    else
      assert IsDigit(w[i]);
      SmallOf(w, i + 1, n * 10 + (w[i] as uint64 - '0' as uint64))
  }

  ghost function Tens(i: nat): nat { if i == 0 then 1 else 10 * Tens(i - 1) }

  lemma TensGrow(i: nat)
    requires i <= 18
    ensures Tens(i) <= 1_000_000_000_000_000_000 && (i < 18 ==> Tens(i + 1) == 10 * Tens(i) <= 1_000_000_000_000_000_000)
    decreases 18 - i
  { if i < 18 { TensGrow(i + 1); } else { assert Tens(18) == 1_000_000_000_000_000_000 by { assert Tens(6) == 1_000_000; assert Tens(12) == 1_000_000_000_000; } } }

  // ---- values

  // What reads a value at a place. Lists get it as a function, so they are read by a loop: only what is in each other needs the stack.
  // The number: how many tables more than one there are around it, those of a.b.c = [...].
  type Reader = (uint32, nat) --> Read<Json>

  ghost predicate Reads(s: Source, read: Reader) {
    forall i: uint32, more: nat | i as int <= |s| :: read.requires(i, more) && (read(i, more).Success? ==> i < read(i, more).value.1 && read(i, more).value.1 as int <= |s| && HasDistinctNames(read(i, more).value.0))
  }

  function ValueAt(s: Source, i: uint32, depth: nat): (r: Read<Json>)
    requires i as int <= |s|
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && HasDistinctNames(r.value.0)
    decreases depth
  {
    if i == |s| as uint32 then Wrong("expected a value", i)
    else if s[i] == '"' || s[i] == '\'' then var (text, end) :- QuotedAt(s, i); Success((String(text), end))
    else if s[i] == '[' || s[i] == '{' then
      if depth == 0 then Wrong("lists and tables are in each other too often", i)
      else
        var read := (j: uint32, more: nat) requires j as int <= |s| => ValueAt(s, j, if more < depth then depth - 1 - more else 0);
        assert Reads(s, read) by {
          forall j: uint32, more: nat | j as int <= |s| ensures read.requires(j, more) && read(j, more) == ValueAt(s, j, if more < depth then depth - 1 - more else 0) {}
        }
        if s[i] == '[' then ItemsAt(s, i + 1, read, []) else InnerAt(s, i + 1, read, Table(0, [], map[], Dotted))
    else WordAt(s, i)
  }

  // After "[" or a comma.
  function ItemsAt(s: Source, i: uint32, read: Reader, items: seq<Json>): (r: Read<Json>)
    requires i as int <= |s| && Reads(s, read) && forall k | 0 <= k < |items| :: HasDistinctNames(items[k])
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && HasDistinctNames(r.value.0)
    decreases |s| - i as int
  {
    var start :- Space(s, i);
    if Is(s, start, ']') then Success((Array(items), start + 1))
    else
      var (item, end) :- read(start, 0);
      var next :- Space(s, end);
      if Is(s, next, ',') then ItemsAt(s, next + 1, read, items + [item])
      else if Is(s, next, ']') then Success((Array(items + [item]), next + 1))
      else Wrong("expected , or ]", next)
  }

  // After "{" or a comma.
  function InnerAt(s: Source, i: uint32, read: Reader, table: Node): (r: Read<Json>)
    requires i as int <= |s| && Reads(s, read) && table.Table? && IsRight(table)
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && HasDistinctNames(r.value.0)
    decreases |s| - i as int
  {
    var start :- Space(s, i);
    if Is(s, start, '}') then Success((JsonOf(table), start + 1))
    else
      var (more, end) :- EntryAt(s, start, read, table, 0);
      var next :- Space(s, end);
      if Is(s, next, ',') then InnerAt(s, next + 1, read, more)
      else if Is(s, next, '}') then Success((JsonOf(more), next + 1))
      else Wrong("expected , or }", next)
  }

  // key = value, put into the table, which is itself in so many others.
  function EntryAt(s: Source, i: uint32, read: Reader, table: Node, above: nat): (r: Read<Node>)
    requires i as int <= |s| && Reads(s, read) && table.Table? && IsRight(table)
    ensures r.Success? ==> i < r.value.1 && r.value.1 as int <= |s| && r.value.0.Table? && r.value.0.made == table.made && IsRight(r.value.0)
  {
    var (path, end) :- KeyAt(s, i);
    if !Is(s, end, '=') then Wrong("expected = after a key", end)
    else
      var (value, after) :- read(Blanks(s, end + 1), above + |path| - 1);
      match Change(table, path, 0, true, ToValue(path, value))
      case Success(more) => Success((more, after))
      case Failure(message) => Wrong(message, i)
  }

  function ToValue(path: seq<string>, value: Json): Option<Node> -> Result<Node, string> {
    (there: Option<Node>) => if there.Some? then Failure(Name(path) + " has a value already") else Success(Leaf(value))
  }

  // ---- the whole text

  function ToHeader(path: seq<string>): Option<Node> -> Result<Node, string> {
    (there: Option<Node>) =>
      match there
      case None => Success(Empty)
      case Some(Table(version, names, all, Above)) => Success(Table(version + 1, names, all, Header))
      case Some(Tables(_, _)) => Failure(Name(path) + " is a list: its tables have [[ ]]")
      case Some(_) => Failure(Name(path) + " is there already")
  }

  function ToAnother(path: seq<string>): Option<Node> -> Result<Node, string> {
    (there: Option<Node>) =>
      match there
      case None => Success(Tables([], Empty))
      case Some(Tables(before, last)) => Success(Tables(before + [last], Empty))
      case Some(_) => Failure(Name(path) + " is there already, and is no list of tables")
  }

  // In a list of tables it is the last one.
  function Here(there: Option<Node>): (r: Node)
    ensures r.Table? && (there.Some? && IsRight(there.value) ==> IsRight(r))
  {
    match there
    case Some(Table(_, _, _, _)) => there.value
    case Some(Tables(_, last)) => if last.Table? then last else Empty
    case _ => Empty
  }

  function ToHere(here: Node): Option<Node> -> Result<Node, string> {
    (there: Option<Node>) => match there case Some(Tables(before, _)) => Success(Tables(before, here)) case _ => Success(here)
  }

  // The table at the path is kept apart while its keys are read, and then put back.
  function Closed(root: Node, path: seq<string>, here: Node): (r: Result<Node, string>)
    requires root.Table? && here.Table? && IsRight(root) && IsRight(here)
    ensures r.Success? ==> r.value.Table? && IsRight(r.value)
  { if path == [] then Success(here) else Change(root, path, 0, false, ToHere(here)) }

  function Lines(s: Source, i: uint32, read: Reader, root: Node, path: seq<string>, here: Node): (r: Result<Node, Problem>)
    requires i as int <= |s| && Reads(s, read) && root.Table? && here.Table? && IsRight(root) && IsRight(here)
    ensures r.Success? ==> r.value.Table? && IsRight(r.value)
    decreases |s| - i as int
  {
    var start :- Space(s, i);
    if start == |s| as uint32 then (match Closed(root, path, here) case Success(all) => Success(all) case Failure(m) => Failure(Problem(m, i)))
    else if s[start] != '[' then
      var (more, end) :- EntryAt(s, start, read, here, |path|);
      var next :- Rest(s, end);
      Lines(s, next, read, root, path, more)
    else
      var isList := Is(s, start + 1, '[');
      var (name, end) :- KeyAt(s, Blanks(s, if isList then start + 2 else start + 1));
      if !Is(s, end, ']') || (isList && !Is(s, end + 1, ']')) then Failure(Problem(if isList then "expected ]]" else "expected ]", end))
      else
        var next :- Rest(s, if isList then end + 2 else end + 1);
        match Closed(root, path, here)
        case Failure(m) => Failure(Problem(m, start))
        case Success(all) =>
          match Change(all, name, 0, false, if isList then ToAnother(name) else ToHeader(name))
          case Failure(m) => Failure(Problem(m, start))
          case Success(new_) =>
            var there := AtOf(new_, name, 0);
            Lines(s, next, read, new_, name, Here(there))
  }

  function AtOf(node: Node, path: seq<string>, k: nat): (r: Option<Node>)
    requires k <= |path| && IsRight(node)
    ensures r == At(node, path[k..]) && (r.Some? ==> IsRight(r.value))
    decreases |path| - k
  {
    if k == |path| then assert path[k..] == []; Some(node)
    else
      assert path[k..][0] == path[k] && path[k..][1..] == path[k + 1..];
      match node
      case Table(_, _, all, _) => if path[k] in all then AtOf(all[path[k]], path, k + 1) else None
      case Tables(_, last) => assert IsRight(last); if path[k] in last.all then AtOf(last.all[path[k]], path, k + 1) else None
      case Leaf(_) => None
  }

  // The tables of the text as one object. Failure("line 3: expected a value").
  function Parse(s: string): (r: Result<Json, string>)
    ensures r.Success? ==> r.value.Object? && HasDistinctNames(r.value)
  {
    if |s| >= 0x7FFF_FFF0 then Failure("the text is too long")
    else
      var read := (i: uint32, more: nat) requires i as int <= |s| => ValueAt(s, i, if more < MaxDepth then MaxDepth - more else 0);
      assert Reads(s, read) by {
        forall i: uint32, more: nat | i as int <= |s| ensures read.requires(i, more) && read(i, more) == ValueAt(s, i, if more < MaxDepth then MaxDepth - more else 0) {}
      }
      match Lines(s, 0, read, Empty, [], Empty)
      case Success(root) => Success(JsonOf(root))
      case Failure(problem) => Failure("line " + Format.Nat(1 + Text.Count(if problem.at as int <= |s| then s[..problem.at] else s, '\n')) + ": " + problem.message)
  }

  // ---------------------------------------------------------------- writing

  // As few quotes as possible.
  function WriteKey(key: string): string { if key != "" && forall c <- key :: IsBare(c) then key else WriteText(key) }

  function WriteText(text: string): string { Text.Replace(WriteString(text), "\U{7F}", "\\u007F") }

  // The text of an object: first the values of a table, then the tables in it, each with a header. A field that is null is left out, as TOML has none.
  function Write(json: Json): (r: Result<string, string>) {
    if !json.Object? then Failure("TOML is a table, and so an object")
    else
      var text :- WriteTable(json.fields, "", "\n[", "]\n");
      Success(if text != "" && text[0] == '\n' then text[1..] else text)
  }

  predicate AreTables(json: Json) { json.Array? && json.items != [] && forall i | 0 <= i < |json.items| :: json.items[i].Object? }

  function Twice<T>(fields: seq<(string, T)>, i: nat := 0, seen: set<string> := {}): (r: Option<string>)
    requires i <= |fields| && forall name :: name in seen <==> exists j | 0 <= j < i :: fields[j].0 == name
    requires forall j, k | 0 <= j < k < i :: fields[j].0 != fields[k].0
    ensures r.None? <==> AreDistinct(fields)
    decreases |fields| - i
  { if i == |fields| then None else if fields[i].0 in seen then Some(fields[i].0) else Twice(fields, i + 1, seen + {fields[i].0}) }

  // The texts of all of them that have one, or the first failure.
  function Each<T>(items: seq<T>, write: T --> Result<string, string>, i: nat := 0, done: seq<string> := []): (r: Result<seq<string>, string>)
    requires i <= |items| && forall item | item in items :: write.requires(item)
    decreases |items| - i
  { if i == |items| then Success(done) else var text :- write(items[i]); Each(items, write, i + 1, if text == "" then done else done + [text]) }

  // `path` is "" for the whole text.
  function WriteTable(fields: seq<(string, Json)>, path: string, open: string, close: string): Result<string, string>
    decreases fields, 1
  {
    match Twice(fields)
    case Some(name) => Failure(WriteKey(name) + " is there twice")
    case None =>
      var values :- Each(fields, WriteLine);
      var tables :- Each(fields, (field: (string, Json)) requires field in fields => WriteTablesOf(field, path));
      var texts, others := Text.Join(values, ""), Text.Join(tables, "");
      Success((if path == "" || (open == "\n[" && texts == "" && others != "") then "" else open + path + close) + texts + others)
  }

  // key = value, one in each line.
  function WriteLine(field: (string, Json)): Result<string, string> {
    if field.1.Null? || field.1.Object? || AreTables(field.1) then Success("") else var value :- WriteValue(field.1); Success(WriteKey(field.0) + " = " + value + "\n")
  }

  function WriteTablesOf(field: (string, Json), path: string): Result<string, string>
    decreases field, 0
  {
    var name := path + (if path == "" then "" else ".") + WriteKey(field.0);
    match field.1
    case Object(fields) => WriteTable(fields, name, "\n[", "]\n")
    case Array(items) => if !AreTables(field.1) then Success("") else
      var all :- Each(items, (item: Json) requires item in items && item.Object? => WriteTable(item.fields, name, "\n[[", "]]\n"));
      Success(Text.Join(all, ""))
    case _ => Success("")
  }

  // In one line.
  function WriteValue(json: Json): Result<string, string> {
    match json
    case Null => Failure("TOML has no null, so it cannot be in a list")
    case Bool(value) => Success(if value then "true" else "false")
    case Number(mantissa, exponent) => Success(WriteNumber(mantissa, exponent))
    case String(text) => Success(WriteText(text))
    case Array(items) => var parts :- Each(items, (item: Json) requires item in items => WriteValue(item)); Success("[" + Text.Join(parts, ", ") + "]")
    case Object(fields) =>
      match Twice(fields)
      case Some(name) => Failure(WriteKey(name) + " is there twice")
      case None =>
        var parts :- Each(fields, (field: (string, Json)) requires field in fields => if field.1.Null? then Success("") else var value :- WriteValue(field.1); Success(WriteKey(field.0) + " = " + value));
        Success(if parts == [] then "{}" else "{ " + Text.Join(parts, ", ") + " }")
  }

  // ---------------------------------------------------------------- your own datatypes

  // A value of your datatype, or what is wrong: "server.port must be at most 65535".
  function OfText<T>(schema: Schema.Schema<T>, text: string): Result<T, string> {
    var json :- Parse(text);
    schema.read(json).MapFailure(problems => Schema.DescribeReadError(Schema.Invalid(problems)))
  }

  function ToText<T>(schema: Schema.Schema<T>, x: T): Result<string, string> { Write(schema.write(x)) }
}
