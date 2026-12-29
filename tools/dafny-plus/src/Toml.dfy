// lemmata.toml is in TOML, https://toml.io/en/v1.0.0. This reads what a project file has: tables, keys with dots and quotes, texts of all
// four kinds, and tables in { }. Lists, also those of [[ ]], are read and left out, as nothing here needs one; numbers and dates stay as they are written.
module ToolToml {
  import opened Std.Wrappers
  import Plus.Format
  import Plus.Parse
  import Plus.Text

  datatype Value = Quoted(text: string) | Word(text: string) | List

  // { path = "../a" } of x in [dependencies] is dependencies, x, path. `line` is where the value begins, from 1.
  datatype Entry = Entry(path: seq<string>, value: Value, line: nat)

  // What is wrong with the text, and where.
  datatype Problem = Problem(message: string, at: nat)

  // What is there from a place on, and where it ends.
  type Found<T> = Result<(T, nat), Problem>

  function Wrong<T>(s: string, i: nat, message: string): Found<T> { Failure(Problem(message, i)) }

  function LineOf(s: string, i: nat): nat { 1 + Text.Count(if i <= |s| then s[..i] else s, '\n') }

  // All entries of the text, in order, or a message with the number of the line.
  method Read(s: string) returns (r: Result<seq<Entry>, string>) {
    var entries, table := [], [];
    var seen: set<seq<string>> := {};     // the keys that have a value
    var lists: set<seq<string>> := {};    // the names of [[ ]]: what is below them is left out, like other lists
    var i := Space(s, 0);
    while i < |s|
      invariant i <= |s|
      decreases |s| - i
    {
      var isTable := s[i] == '[';
      var isList := isTable && Text.At(s, i, "[[");
      var key := ReadKey(s, Blanks(s, if isList then i + 2 else if isTable then i + 1 else i));
      if key.Failure? { return Failure(Describe(s, key.error)); }
      var (path, after) := key.value;
      if isTable {
        var close := if isList then "]]" else "]";
        if !Text.At(s, after, close) { return Failure(Describe(s, Problem("expected " + close, after))); }
        table, after := path, after + |close|;
        if isList { lists := lists + {path}; }
      } else {
        var read := ReadEntry(s, after, table + path);
        if read.Failure? { return Failure(Describe(s, read.error)); }
        after := read.value.1;
        if !exists list <- lists :: list <= table {
          for k := 0 to |read.value.0| {
            var entry := read.value.0[k];
            if entry.path in seen { return Failure("line " + Format.Nat(entry.line) + ": " + Text.Join(entry.path, ".") + " has a value already"); }
            seen := seen + {entry.path};
          }
          entries := entries + read.value.0;
        }
      }
      var next := Blanks(s, after);
      if next < |s| && s[next] !in "\n#" { return Failure(Describe(s, Problem("expected the end of the line", next))); }
      i := Space(s, next);
    }
    return Success(entries);
  }

  function Describe(s: string, problem: Problem): string { "line " + Format.Nat(LineOf(s, problem.at)) + ": " + problem.message }

  // ---------------------------------------------------------------- space

  // Over blanks of the same line.
  function Blanks(s: string, i: nat): (end: nat)
    requires i <= |s|
    ensures i <= end <= |s|
  {
    Text.SkipWhile(s, i, c => c in " \t\r")
  }

  // Over blanks, comments and the ends of lines.
  function Space(s: string, i: nat): (end: nat)
    requires i <= |s|
    ensures i <= end <= |s|
    decreases |s| - i
  {
    var next := Text.SkipWhile(s, i, c => c in " \t\r\n");
    if next < |s| && s[next] == '#' then
      var line := Text.SkipWhile(s, next + 1, c => c != '\n');
      Space(s, line)
    else next
  }

  // ---------------------------------------------------------------- keys

  predicate IsBare(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "-_" }

  // a.b."c d", and the blanks after it.
  function ReadKey(s: string, i: nat): (r: Found<seq<string>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i
  {
    var (name, end) :- if i < |s| && s[i] in "\"'" then ReadText(s, i)
                       else
                         var end := Text.SkipWhile(s, i, IsBare);
                         if end == i then Wrong(s, i, "expected a name") else Success((s[i..end], end));
    var dot := Blanks(s, end);
    if dot < |s| && s[dot] == '.' then
      var (rest, after) :- ReadKey(s, Blanks(s, dot + 1));
      Success(([name] + rest, after))
    else Success(([name], dot))
  }

  // ---------------------------------------------------------------- texts

  // From the quotes on.
  function ReadText(s: string, i: nat): (r: Found<string>)
    requires i < |s| && s[i] in "\"'"
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    var quote := s[i];
    var isLong := Text.At(s, i, [quote, quote, quote]);
    if !isLong then Rest(s, i, i + 1, [quote], quote == '"', "")
    else   // a text of several lines begins after the first end of a line
      Rest(s, i, if Text.At(s, i + 3, "\r\n") then i + 5 else if Text.At(s, i + 3, "\n") then i + 4 else i + 3, [quote, quote, quote], quote == '"', "")
  }

  // Up to `close`. `done` is what there is of the text that begins at `first`.
  function {:tailrecursion} Rest(s: string, first: nat, i: nat, close: string, escapes: bool, done: string): (r: Found<string>)
    requires first < i <= |s| && |close| > 0
    ensures r.Success? ==> first < r.value.1 <= |s|
    decreases |s| - i
  {
    if i == |s| || (s[i] == '\n' && |close| == 1) then Wrong(s, first, "this text does not end")
    else if Text.At(s, i, close) then
      // """a"""" ends with a quote.
      if |close| == 3 && i + 3 < |s| && s[i + 3] == close[0] then Rest(s, first, i + 1, close, escapes, done + [s[i]])
      else Success((done, i + |close|))
    else if s[i] != '\\' || !escapes then Rest(s, first, i + 1, close, escapes, done + [s[i]])
    else
      var after := Blanks(s, i + 1);
      if |close| == 3 && after < |s| && s[after] == '\n' then Rest(s, first, Text.SkipWhile(s, after, c => c in " \t\r\n"), close, escapes, done)
      else match Escape(s, i)
        case Success((c, end)) => Rest(s, first, end, close, escapes, done + [c])
        case Failure(problem) => Failure(problem)
  }

  // From the backslash on.
  function Escape(s: string, i: nat): (r: Found<char>)
    requires i < |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    var letter := if i + 1 < |s| then s[i + 1] else ' ';
    var size := if letter == 'u' then 4 else if letter == 'U' then 8 else 0;
    if size > 0 && i + 2 + size <= |s| then
      match Parse.NatIn(s[i + 2..i + 2 + size], 16)
      case Success(code) => if code < 0xD800 || 0xE000 <= code < 0x11_0000 then Success((code as char, i + 2 + size)) else Wrong(s, i, "there is no such character")
      case Failure(_) => Wrong(s, i, "there is no such character")
    else
      match letter
      case 'b' => Success(('\U{8}', i + 2))
      case 't' => Success(('\t', i + 2))
      case 'n' => Success(('\n', i + 2))
      case 'f' => Success(('\U{c}', i + 2))
      case 'r' => Success(('\r', i + 2))
      case '"' => Success(('"', i + 2))
      case '\\' => Success(('\\', i + 2))
      case _ => Wrong(s, i, "a backslash is written \\\\, or the text goes between single quotes")
  }

  // ---------------------------------------------------------------- values

  // From the = on, for this key.
  function ReadEntry(s: string, i: nat, path: seq<string>): (r: Found<seq<Entry>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 1
  {
    if i == |s| || s[i] != '=' then Wrong(s, i, "expected =") else ReadValue(s, Blanks(s, i + 1), path)
  }

  function ReadValue(s: string, i: nat, path: seq<string>): (r: Found<seq<Entry>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 0
  {
    if i == |s| then Wrong(s, i, "expected a value")
    else if s[i] in "\"'" then
      var (text, end) :- ReadText(s, i);
      Success(([Entry(path, Quoted(text), LineOf(s, i))], end))
    else if s[i] == '[' then
      var (_, end) :- ReadItems(s, Space(s, i + 1), path);
      Success(([Entry(path, List, LineOf(s, i))], end))
    else if s[i] == '{' then ReadFields(s, Space(s, i + 1), path)
    else
      var end := Text.SkipWhile(s, i, c => c !in ",]}#\n");
      var word := Text.Trim(s[i..end]);
      if word == "" then Wrong(s, i, "expected a value") else Success(([Entry(path, Word(word), LineOf(s, i))], end))
  }

  // The values of a list, up to its ].
  function ReadItems(s: string, i: nat, path: seq<string>): (r: Found<()>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 1
  {
    if i < |s| && s[i] == ']' then Success(((), i + 1))
    else
      var (_, end) :- ReadValue(s, i, path);
      var next := Space(s, end);
      if next < |s| && s[next] == ',' then ReadItems(s, Space(s, next + 1), path)
      else if next < |s| && s[next] == ']' then Success(((), next + 1))
      else Wrong(s, next, "expected ]")
  }

  // The fields of { a = 1, b = 2 }, up to its }.
  function ReadFields(s: string, i: nat, path: seq<string>): (r: Found<seq<Entry>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 1
  {
    if i < |s| && s[i] == '}' then Success(([], i + 1))
    else
      var (key, after) :- ReadKey(s, i);
      var (entries, end) :- ReadEntry(s, after, path + key);
      var next := Space(s, end);
      if next < |s| && s[next] == ',' then
        var (rest, last) :- ReadFields(s, Space(s, next + 1), path);
        Success((entries + rest, last))
      else if next < |s| && s[next] == '}' then Success((entries, next + 1))
      else Wrong(s, next, "expected }")
  }
}
