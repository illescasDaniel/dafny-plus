// The script of a page: what `dafny translate js` wrote, made small and fast. Of the program, of its packages and of the standard library it
// keeps what the page uses; numbers and texts become those of the browser (see UiRuntime.js of plus-ui); and names get short.
//
// The code that Dafny writes has a few shapes, and this knows those. What it does with them is trusted, like Dafny's own compiler: see DOC-005.
// scripts/page-live.sh compares what programs say here and in .NET.
module ToolScript {
  import opened Std.Wrappers
  import opened Plus.Buffers
  import Plus.Format
  import Plus.Parse
  import Plus.Sort
  import Plus.Text

  // ---------------------------------------------------------------- words

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '_' || c == '$' || c >= '\U{80}' }

  predicate IsName(word: string) { word != "" && IsLetter(word[0]) && !('0' <= word[0] <= '9') }

  predicate IsQuoted(word: string) { word != "" && word[0] in "\"'" }

  // After one of these a slash begins a pattern, and otherwise it divides.
  predicate IsBeforePattern(last: string) { last == "" || last == "return" || last[|last| - 1] in "(,=:[!&|?{};>" }

  // Where the text ends that begins with a quote before `i`.
  method EndOfText(s: string, start: nat, quote: char) returns (i: nat)
    requires start <= |s|
    ensures start <= i <= |s|
  {
    i := start;
    var isSet := false;   // in a set of characters of a pattern a slash is only a slash
    while i < |s| && (s[i] != quote || isSet)
      invariant start <= i <= |s|
    {
      if quote == '/' && s[i] == '[' { isSet := true; } else if s[i] == ']' { isSet := false; }
      i := if s[i] == '\\' && i + 2 <= |s| then i + 2 else i + 1;
    }
    if i < |s| { i := i + 1; }
  }

  // The same for a text in backticks, where ${...} is code again, with texts of its own. `isCode`: we are in that code, whose end is a bracket.
  method EndOfTemplate(s: string, start: nat, isCode: bool) returns (i: nat)
    requires start <= |s|
    ensures start <= i <= |s|
    decreases |s| - start
  {
    i := start;
    while i < |s| && s[i] != (if isCode then '}' else '`')
      invariant start <= i <= |s|
      decreases |s| - i
    {
      if isCode && s[i] in "\"'" { i := EndOfText(s, i + 1, s[i]); }
      else if isCode && s[i] in "`{" { i := EndOfTemplate(s, i + 1, s[i] == '{'); }
      else if !isCode && s[i] == '$' && i + 2 <= |s| && s[i + 1] == '{' { i := EndOfTemplate(s, i + 2, true); }
      else { i := if !isCode && s[i] == '\\' && i + 2 <= |s| then i + 2 else i + 1; }
    }
    if i < |s| { i := i + 1; }
  }

  // Without spaces and comments. The code has to have all its semicolons.
  method Tokens(s: string) returns (tokens: seq<string>) {
    var all := new Buffer<string>();
    var i: nat := 0;
    var last := "";
    while i < |s|
      invariant i <= |s| && all.Valid() && fresh(all.Own())
    {
      var c, start := s[i], i;
      if Text.IsWhitespace(c) { i := i + 1; continue; }
      if Text.At(s, i, "//") { i := Text.SkipWhile(s, i, (c: char) => c != '\n'); if i == start { i := i + 1; } continue; }
      if Text.At(s, i, "/*") {
        var end := Text.Find(s, "*/", i);
        i := if end.Some? && i <= end.value && end.value + 2 <= |s| then end.value + 2 else |s|;
        continue;
      }
      if c == '`' { i := EndOfTemplate(s, i + 1, false); }
      else if c in "\"'" { i := EndOfText(s, i + 1, c); }
      else if c == '/' && IsBeforePattern(last) { i := EndOfText(s, i + 1, c); i := Text.SkipWhile(s, i, (c: char) => IsLetter(c)); }
      else if IsLetter(c) { i := Text.SkipWhile(s, i, (c: char) => IsLetter(c)); if i == start { i := i + 1; } }
      else if c in "-+*%<>=!&|?" { i := Text.SkipWhile(s, i, (c: char) => c in "-+*%<>=!&|?"); if i == start { i := i + 1; } }
      else if Text.At(s, i, "...") && i + 3 <= |s| { i := i + 3; }
      else { i := i + 1; }
      last := s[start..i];
      all.Put(last);
    }
    tokens := all.Contents();
  }

  predicate NeedSpace(a: string, b: string) {
    a != "" && b != "" && var x, y := a[|a| - 1], b[0]; (IsLetter(x) && IsLetter(y)) || (x == y && x in "+-/") || (x == '<' && y in "!/")
  }

  // In a page, "</script" ends the script and "<!--" makes a comment, wherever they are. In a text or pattern they can be written in another way.
  function InPage(token: string): string {
    if token == "" || token[0] !in "\"'`/" then token else Text.Replace(Text.Replace(token, "</", "<\\/"), "<!--", "<!\\x2d-")
  }

  // There is no "</" in what it writes.
  method Write(tokens: seq<string>, out: Buffer<char>)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own()))
  {
    for i := 0 to |tokens|
      invariant out.Valid() && fresh(out.Own() - old(out.Own()))
    {
      if i > 0 && NeedSpace(tokens[i - 1], tokens[i]) { out.Put(' '); }
      var token := InPage(tokens[i]);
      out.PutAll(token);
    }
  }

  // ---------------------------------------------------------------- code with its brackets

  // `ends` has the place of the closing bracket for each opening one, `starts` that of the opening one for each closing one, and both 0 for
  // everything else.
  datatype Code = Code(all: seq<string>, ends: seq<nat>, starts: seq<nat>)
  {
    ghost predicate Valid() { |ends| == |starts| == |all| && forall i | 0 <= i < |all| :: ends[i] == 0 || i < ends[i] < |all| }

    function At(i: nat): string { if i < |all| then all[i] else "" }

    predicate Has(i: nat, words: seq<string>) { i + |words| <= |all| && forall j | 0 <= j < |words| :: all[i + j] == words[j] }

    // Is this the opening bracket of one that closes before `end`?
    predicate Opens(i: nat, end: nat)
      requires Valid()
    {
      i < |all| && ends[i] != 0 && ends[i] < end
    }

    // Where such a word is next, outside of the brackets that open on the way, or `end`.
    method Next(start: nat, end: nat, words: seq<string>) returns (i: nat)
      requires Valid() && start <= end <= |all|
      ensures start <= i <= end
    {
      i := start;
      while i < end && all[i] !in words
        invariant start <= i <= end
        decreases end - i
      {
        i := if Opens(i, end) then ends[i] + 1 else i + 1;
      }
    }
  }

  method Bracketed(tokens: seq<string>) returns (r: Option<Code>)
    ensures r.Some? ==> r.value.Valid() && r.value.all == tokens
  {
    var ends := new nat[|tokens|](_ => 0);
    var starts := new nat[|tokens|](_ => 0);
    var open: seq<nat> := [];
    for i := 0 to |tokens|
      invariant forall k | 0 <= k < |open| :: open[k] < i
      invariant forall j | 0 <= j < |tokens| :: ends[j] == 0 || j < ends[j] < |tokens|
    {
      if tokens[i] in ["(", "[", "{"] { open := open + [i]; }
      else if tokens[i] in [")", "]", "}"] {
        if open == [] { return None; }
        ends[open[|open| - 1]] := i;
        starts[i] := open[|open| - 1];
        open := open[..|open| - 1];
      }
    }
    if open != [] { return None; }
    return Some(Code(tokens, ends[..], starts[..]));
  }

  // ---------------------------------------------------------------- what is in it

  datatype Part = Part(before: seq<string>, name: string, inputs: seq<string>, body: seq<string>)

  // `name` is that of the module and its own: Notes$App. A Value is computed when it is needed first. Raw is from a script by hand, and "" is
  // the name of what each page needs.
  datatype Unit = Function(name: string, part: Part) | Value(name: string, part: Part) | Class(name: string, parts: seq<Part>) | Raw(name: string, code: seq<string>)

  // Where a unit is before it is changed: `module_` and `own` are its names, `start` and `end` its place.
  datatype Found = Found(module_: string, own: string, name: string, before: seq<string>, start: nat, end: nat, isClass: bool)

  // What is between the braces of a class, from `start` to `end`: name ( ... ) { ... }, with `static`, `get` or * before it.
  method PartsOf(c: Code, start: nat, end: nat) returns (parts: seq<(seq<string>, nat)>)
    requires c.Valid() && start <= end <= |c.all|
    ensures forall p <- parts :: start <= p.1 < end
  {
    parts := [];
    var i := start;
    while i < end
      invariant start <= i && forall p <- parts :: start <= p.1 < end
    {
      var from := i;
      while i < end && c.all[i] in ["static", "get", "*", ";"] && c.At(i + 1) != "("
        invariant from <= i
      { i := i + 1; }
      if i >= end { return; }
      var before := Sort.Where(c.all[from..i], (w: string) => w != ";");
      parts := parts + [(before, i)];
      var open := c.Next(i, end, ["{"]);
      i := if c.Opens(open, end) then c.ends[open] + 1 else end;
    }
  }

  // The part whose name is at `i`.
  method PartAt(c: Code, i: nat, before: seq<string>) returns (inputs: (nat, nat), body: (nat, nat))
    requires c.Valid() && i < |c.all|
    ensures inputs.0 <= inputs.1 <= |c.all| && body.0 <= body.1 <= |c.all|
  {
    inputs, body := (0, 0), (0, 0);
    if c.Opens(i + 1, |c.all|) {
      inputs := (i + 2, c.ends[i + 1]);
      if inputs.0 > inputs.1 { inputs := (0, 0); }
      var open := c.ends[i + 1] + 1;
      if c.Opens(open, |c.all|) && open + 1 <= c.ends[open] { body := (open + 1, c.ends[open]); }
    }
  }

  // The units of the modules: let NAME = (function() { ... $module.UNIT = class UNIT { ... } ... })();
  method Look(c: Code) returns (found: seq<Found>, modules: set<string>)
    requires c.Valid()
    ensures forall f <- found :: f.start <= f.end <= |c.all| && (!f.isClass ==> f.start < |c.all|)
  {
    found, modules := [], {};
    var all := new Buffer<Found>();
    var i := 0;
    while i < |c.all|
      invariant all.Valid() && fresh(all.Own())
      invariant forall f <- all.all :: f.start <= f.end <= |c.all| && (!f.isClass ==> f.start < |c.all|)
      decreases |c.all| - i
    {
      if c.At(i) == "let" && c.Has(i + 2, ["=", "(", "function"]) && c.Opens(i + 3, |c.all|) {
        var name, end := c.At(i + 1), c.ends[i + 3];
        modules := modules + {name};
        i := i + 5;
        while i < end
          invariant all.Valid() && fresh(all.Own())
          invariant forall f <- all.all :: f.start <= f.end <= |c.all| && (!f.isClass ==> f.start < |c.all|)
        {
          if c.Has(i, ["$module", "."]) && c.Has(i + 3, ["=", "class"]) {
            var own := c.At(i + 2);
            var open := i + 5;
            while open < end && c.At(open) != "{" { open := open + 1; }
            if c.Opens(open, end) && open + 1 <= c.ends[open] {
              if own == "__default" {
                var parts := PartsOf(c, open + 1, c.ends[open]);
                for p := 0 to |parts|
                  invariant all.Valid() && fresh(all.Own())
                  invariant forall f <- all.all :: f.start <= f.end <= |c.all| && (!f.isClass ==> f.start < |c.all|)
                {
                  var it := c.At(parts[p].1);
                  if it !in ["constructor", "_parentTraits"] { all.Put(Found(name, it, name + "$" + it, parts[p].0, parts[p].1, parts[p].1, false)); }
                }
              } else { all.Put(Found(name, own, name + "$" + own, [], open + 1, c.ends[open], true)); }
              i := c.ends[open];
            }
          }
          i := i + 1;
        }
      }
      i := i + 1;
    }
    found := all.Contents();
  }

  // The declarations of a script by hand: function, class, const and let with one name. Everything else is always needed.
  method Declarations(c: Code) returns (units: seq<Unit>)
    requires c.Valid()
  {
    units := [];
    var i := 0;
    while i < |c.all|
      decreases |c.all| - i
    {
      var word := c.all[i];
      var isValue := word in ["const", "let"];
      var end := c.Next(i, |c.all|, if isValue then [";"] else [";", "{"]);
      if end < |c.all| && c.all[end] == "{" { end := if c.Opens(end, |c.all|) then c.ends[end] else |c.all| - 1; }
      var name := if c.At(i + 1) == "*" then c.At(i + 2) else c.At(i + 1);
      var last := if end < |c.all| then end + 1 else |c.all|;
      units := units + [Raw(if (isValue && c.At(i + 2) in ["=", ";"]) || word in ["function", "class"] then name else "", c.all[i..last])];
      i := last;
    }
  }

  // ---------------------------------------------------------------- numbers, texts and names as this program needs them

  // What is known before the code is changed: `scripts` are the names of the declarations by hand. `fields` says for
  // dtor_X which field that reads, and `tags` for is_X which number that compares with: where all datatypes agree, so that no call is needed.
  // `members` are the names of what the program's own types have: those are never the runtime's.
  datatype Names = Names(modules: set<string>, units: set<string>, values: set<string>, scripts: set<string>,
                         fields: map<string, string> := map[], tags: map<string, string> := map[], members: set<string> := {})

  const Exact := 9007199254740991

  // The number in a text, such as "18446744073709551616".
  function Number(quoted: string): string {
    var digits := if |quoted| >= 2 then quoted[1..|quoted| - 1] else quoted;
    match Parse.Int(digits)
    case Success(n) => if -Exact <= n <= Exact then Format.Int(n) else Format.Int(n) + "n"
    case Failure(_) => digits
  }

  // Is each character of this literal one unit of JavaScript?
  predicate IsPlain(literal: string) {
    (forall c <- literal :: c < '\U{D7FF}') && !Text.Contains(literal, "\\u{") && !Text.Contains(literal, "\\U{")
  }

  // Names of Dafny's runtime that belong to a type of it.
  const Types := ["Seq", "Set", "Map", "MultiSet", "Tuple", "BigRational", "CodePoint"]

  // A.B.C and A.B_C name an extern: A_B$C, if there is a script with it. How many words it takes, and its name.
  function Extern(c: Code, i: nat, names: Names): (nat, string) {
    var a, b, d := c.At(i), c.At(i + 2), c.At(i + 4);
    if c.At(i + 1) != "." then (0, "")
    else if c.At(i + 3) == "." && a + "_" + b + "$" + d in names.scripts then (5, a + "_" + b + "$" + d)
    else match Text.IndexOf(b, '_')
      case Some(k) => if k < |b| && a + "_" + b[..k] + "$" + b[k + 1..] in names.scripts then (3, a + "_" + b[..k] + "$" + b[k + 1..]) else (0, "")
      case None => (0, "")
  }

  // The code from `start` to `end`, changed. `self` is the class that it is in, "" for none.
  method Change(c: Code, start: nat, end: nat, module_: string, self: string, names: Names, out: Buffer<string>)
    requires c.Valid() && start <= end <= |c.all| && out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own()))
    decreases end - start
  {
    var i := start;
    while i < end
      invariant start <= i && out.Valid() && fresh(out.Own() - old(out.Own()))
    {
      var word := c.all[i];
      var open := if word == "new" then i + 2 else i + 1;
      if (word == "BigNumber" || (word == "new" && c.At(i + 1) == "BigNumber")) && c.Opens(open, end) {
        var inner := Inner(c, open, end, module_, self, names);
        i := c.ends[open] + 1;
        if |inner| == 1 && IsQuoted(inner[0]) { inner := [Number(inner[0])]; }
        if |inner| == 1 && c.At(i) != "." { out.Put(inner[0]); } else { out.Put("("); out.PutAll(inner); out.Put(")"); }
      } else if word == "new" && c.Has(i + 1, ["_dafny", ".", "CodePoint"]) && c.Opens(i + 4, end) {
        var inner := Inner(c, i + 4, end, module_, self, names);
        i := c.ends[i + 4] + 1;
        if |inner| == 6 && IsQuoted(inner[0]) && inner[2] == "codePointAt" { out.Put(inner[0]); }
        else { out.PutAll(["_dafny$Char", "("]); out.PutAll(inner); out.Put(")"); }
      } else if word == "_dafny" && c.At(i + 1) == "." {
        i := Runtime(c, i, start, end, module_, self, names, out);
      } else if word == "." && c.Opens(i + 2, end) && c.At(i + 1) !in names.members && Compares(c, i) != "" {
        var inner := Inner(c, i + 2, end, module_, self, names);
        out.PutAll([Compares(c, i), "("]);
        out.PutAll(inner);
        out.Put(")");
        i := c.ends[i + 2] + 1;
      } else if word == "." && c.At(i + 1) == "value" {
        out.PutAll([".", "$v"]);
        i := i + 2;
      } else if word == "." && c.At(i + 1) in names.fields {
        out.PutAll([".", names.fields[c.At(i + 1)]]);
        i := i + 2;
      } else if word == "." && c.At(i + 1) in names.tags && IsAlone(c, i) {
        out.PutAll([".", "$tag", "===", names.tags[c.At(i + 1)]]);
        i := i + 2;
      } else if word == "process" && c.Has(i + 1, [".", "stdout", ".", "write"]) {
        out.Put("_dafny$print");
        i := i + 5;
      } else if word == "Array" && c.At(i + 1) == "(" && (i == 0 || c.At(i - 1) !in [".", "new"]) {
        out.Put("_dafny$Cells");
        i := i + 1;
      } else if IsName(word) && (i == 0 || c.At(i - 1) != ".") {
        var extern_ := Extern(c, i, names);
        if word in names.modules && c.Has(i + 1, [".", "__default", "."]) {
          var name := word + "$" + c.At(i + 4);
          out.Put(name);
          if name in names.values { out.PutAll(["(", ")"]); }
          i := i + 5;
        } else if word in names.modules && c.At(i + 1) == "." && word + "$" + c.At(i + 2) in names.units {
          out.Put(word + "$" + c.At(i + 2));
          i := i + 3;
        } else if extern_.0 > 0 {
          out.Put(extern_.1);
          i := i + extern_.0;
        } else {
          out.Put(if self != "" && word == self && (c.At(i + 1) == "." || (i > 0 && c.At(i - 1) == "new")) then module_ + "$" + self else word);
          i := i + 1;
        }
      } else {
        out.Put(word);
        i := i + 1;
      }
    }
  }

  // What only whole numbers have in the runtime, and what it does there. isLessThan is not here: characters and fractions have it too.
  const Comparisons := map["isEqualTo" := "===", "isLessThanOrEqualTo" := "<=", "isGreaterThan" := ">", "isGreaterThanOrEqualTo" := ">="]

  const Keywords := ["return", "typeof", "void", "delete", "in", "of", "instanceof", "new", "if", "while", "for", "switch", "case", "else", "throw", "yield", "await"]

  // Where it begins what ends before `i`: (x), f(x), a.b(x)[y], a name or a number. `i` when that is not known.
  function Receiver(c: Code, i: nat): (r: nat)
    requires i <= |c.all| == |c.starts|
    ensures r <= i
    decreases i
  {
    if i == 0 then 0
    else
      var last := c.all[i - 1];
      if last in [")", "]"] then
        var open := c.starts[i - 1];
        if open >= i - 1 then i
        else if open > 0 && (c.all[open - 1] in [")", "]"] || (IsName(c.all[open - 1]) && c.all[open - 1] !in Keywords)) then Receiver(c, open)
        else open
      else if last != "" && IsLetter(last[0]) && last !in Keywords then
        if i >= 2 && c.all[i - 2] == "." then Receiver(c, i - 2) else i - 1
      else i
  }

  // Is what is between the brackets from `open` to `close` a whole number for sure: new BigNumber(...), _dafny.ZERO or _dafny.ONE?
  predicate IsWhole(c: Code, open: nat, close: nat) {
    (c.Has(open + 1, ["new", "BigNumber", "("]) && open + 3 < |c.ends| && c.ends[open + 3] + 1 == close)
    || (c.Has(open + 1, ["_dafny", "."]) && c.At(open + 3) in ["ZERO", "ONE"] && open + 4 == close)
  }

  // The dot at `i` calls a comparison of whole numbers, x.isEqualTo(y), where an operator of JavaScript does the same: the runtime has `this === b`
  // there. Which one, or "" when it cannot be written here: it binds less than a call, so what is around it has to bind even less.
  function Compares(c: Code, i: nat): string
    requires c.Valid() && i < |c.all|
  {
    var name, open := c.At(i + 1), i + 2;
    if open >= |c.all| || c.all[open] != "(" || c.ends[open] == 0 then ""
    else
      var close, from := c.ends[open], Receiver(c, i);
      var operator :=
        if name in Comparisons then Comparisons[name]
        else if name != "isLessThan" then ""
        // for (let i = 0; i.isLessThan(n); i = i.plus(1))
        else if i >= 2 && c.all[i - 2] == ";" && c.Has(close + 1, [";", c.all[i - 1], "=", c.all[i - 1], ".", "plus", "("]) then "<"
        else if i >= 1 && c.all[i - 1] == ")" && c.starts[i - 1] < i - 1 && IsWhole(c, c.starts[i - 1], i - 1) then "<"
        else if c.all[open + 1] == "(" && c.ends[open + 1] + 1 == close && IsWhole(c, open + 1, close - 1) then "<"
        else if IsWhole(c, open, close) then "<"
        else "";
      if operator == "" || from == i then ""
      else if from > 0 && c.all[from - 1] !in ["(", ",", "return", "&&", "||", "?", ":", "=", ";", "{", "["] then ""
      else if c.At(close + 1) !in [")", ",", ";", "&&", "||", "?", ":", "]", "}"] then ""
      else operator
  }

  // Is the dot at `i` in (x.is_X) or in ((...).is_X)? There a comparison can take the place of the name.
  predicate IsAlone(c: Code, i: nat)
    requires c.Valid() && i < |c.all|
  {
    c.At(i + 2) == ")" && i > 1 &&
    var before := if c.all[i - 1] == ")" then c.starts[i - 1] else i - 1;
    (c.all[i - 1] == ")" || IsName(c.all[i - 1])) && 0 < before < |c.all| && c.all[before - 1] == "(" && c.ends[before - 1] == i + 2
  }

  // What the parts dtor_X and is_X of all datatypes do.
  method Shortcuts(c: Code, found: seq<Found>) returns (fields: map<string, string>, tags: map<string, string>)
    requires c.Valid() && forall f <- found :: f.start <= f.end <= |c.all|
  {
    fields, tags := map[], map[];
    var others: map<string, string> := map[];
    for i := 0 to |found| {
      if found[i].isClass {
        var parts := PartsOf(c, found[i].start, found[i].end);
        for p := 0 to |parts| {
          var name := c.At(parts[p].1);
          var isField := Text.StartsWith(name, "dtor_");
          if parts[p].0 == ["get"] && (isField || Text.StartsWith(name, "is_")) {
            var _, body := PartAt(c, parts[p].1, []);
            var code := c.all[body.0..body.1];
            var short := if isField && |code| == 5 && code[..3] == ["return", "this", "."] then (if code[3] == "value" then "$v" else code[3])
                         else if !isField && |code| == 7 && code[..5] == ["return", "this", ".", "$tag", "==="] then code[5]
                         else "";
            if name in others && others[name] != short { short := ""; }
            others := others[name := short];
          }
        }
      }
    }
    fields := map name | name in others && others[name] != "" && Text.StartsWith(name, "dtor_") :: others[name];
    tags := map name | name in others && others[name] != "" && Text.StartsWith(name, "is_") :: others[name];
  }

  // What is between the bracket at `open` and its end, changed.
  method Inner(c: Code, open: nat, end: nat, module_: string, self: string, names: Names) returns (r: seq<string>)
    requires c.Valid() && end <= |c.all| && c.Opens(open, end)
    decreases end - open, 0
  {
    var out := new Buffer<string>();
    Change(c, open + 1, c.ends[open], module_, self, names, out);
    r := out.Contents();
  }

  // ((X).length), ((e) => function (i) { return ((e)[i]); })(X) makes the sequence X again. It is what `seq(|x|, i => x[i].node)` becomes, where
  // `node` is all that a datatype has: Dafny leaves such datatypes out.
  predicate IsCopy(t: seq<string>) {
    |t| == 33 && t[..2] == ["(", "("] && t[3..13] == [")", ".", "length", ")", ",", "(", "(", t[10], ")", "=>"] && t[13..15] == ["function", "("]
    && t[16..21] == [")", "{", "return", "(", "("] && t[21..25] == [t[10], ")", "[", t[15]] && t[25..31] == ["]", ")", ";", "}", ")", "("]
    && t[31] == t[2] && t[32] == ")"
  }

  // What begins with `_dafny.` at `i`: writes what it is here, and says where it ends.
  method Runtime(c: Code, i: nat, ghost start: nat, end: nat, module_: string, self: string, names: Names, out: Buffer<string>) returns (next: nat)
    requires c.Valid() && start <= i < end <= |c.all| && out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && next > i
    decreases end - start, 0
  {
    var name, isNew := c.At(i + 2), i > 0 && c.At(i - 1) == "new";
    var isMore := c.At(i + 3) == "." && name in Types && !isNew;
    var member := if isMore then c.At(i + 4) else "";
    if name in ["ZERO", "ONE"] {
      var digit := if name == "ZERO" then "0" else "1";
      if c.At(i + 3) == "." { out.PutAll(["(", digit, ")"]); } else { out.Put(digit); }
      return i + 3;
    }
    if isMore && c.Opens(i + 5, end) && (member == "of" || member == "UnicodeFromString") {
      var inner := Inner(c, i + 5, end, module_, self, names);
      next := c.ends[i + 5] + 1;
      if member == "of" {
        var comma := c.Next(i + 6, c.ends[i + 5], [","]);
        // of(...a.slice(1, 2)): the part is a new array already.
        if |inner| > 7 && inner[0] == "..." && comma == c.ends[i + 5] && "slice" in inner[|inner| - 7..] { out.PutAll(inner[1..]); }
        else { out.Put("["); out.PutAll(inner); out.Put("]"); }
      } else if |inner| == 1 && IsPlain(inner[0]) { out.Put(inner[0]); }
      else { out.PutAll(["[", "..."]); out.PutAll(inner); out.Put("]"); }
      return;
    }
    if isMore && name == "Seq" && member == "Create" && c.Opens(i + 5, end) {
      var inner := Inner(c, i + 5, end, module_, self, names);
      next := c.ends[i + 5] + 1;
      if IsCopy(inner) { out.Put(inner[2]); } else { out.PutAll(["_dafny$Seq$Create", "("]); out.PutAll(inner); out.Put(")"); }
      return;
    }
    // areEqual(X, _dafny.Seq.of()): is the sequence empty? It is an array or a string here.
    if name == "areEqual" && c.Opens(i + 3, end) {
      var close := c.ends[i + 3];
      var empty := if close >= 8 && c.Has(close - 8, [",", "_dafny", ".", "Seq", ".", "of", "(", ")"]) then 8
                   else if close >= 9 && c.Has(close - 9, [",", "_dafny", ".", "Seq", ".", "UnicodeFromString", "(", "\"\"", ")"]) then 9 else 0;
      if empty > 0 && i + 4 < close - empty {
        var comma := c.Next(i + 4, close, [","]);
        if comma == close - empty {
          out.PutAll(["!", "("]);
          Change(c, i + 4, comma, module_, self, names, out);
          out.PutAll([")", ".", "length"]);
          return close + 1;
        }
      }
    }
    if name == "Map" && c.Has(i + 3, [".", "Empty", ".", "slice", "(", ")"]) {
      out.PutAll(["new", "_dafny$Map", "(", ")"]);
      return i + 9;
    }
    out.Put(if isMore then "_dafny$" + name + "$" + member else "_dafny$" + name);
    return if isMore then i + 5 else i + 3;
  }

  // ---------------------------------------------------------------- the units, changed

  method Changed(c: Code, place: (nat, nat), f: Found, names: Names) returns (r: seq<string>)
    requires c.Valid() && place.0 <= place.1 <= |c.all|
  {
    var out := new Buffer<string>();
    Change(c, place.0, place.1, f.module_, if f.isClass then f.own else "", names, out);
    r := out.Contents();
  }

  method UnitOf(c: Code, f: Found, names: Names) returns (r: Unit)
    requires c.Valid() && f.start <= f.end <= |c.all| && (!f.isClass ==> f.start < |c.all|)
  {
    if !f.isClass {
      var inputs, body := PartAt(c, f.start, f.before);
      var a := Changed(c, inputs, f, names);
      var b := Changed(c, body, f, names);
      var part := Part(if "*" in f.before then ["*"] else [], f.own, a, b);
      return if "get" in f.before then Value(f.name, part) else Function(f.name, part);
    }
    var places := PartsOf(c, f.start, f.end);
    var parts := [];
    for i := 0 to |places| {
      var inputs, body := PartAt(c, places[i].1, places[i].0);
      var a := Changed(c, inputs, f, names);
      var b := Changed(c, body, f, names);
      var name := c.At(places[i].1);
      parts := parts + [Once(f.name, Part(places[i].0, if name == "value" then "$v" else name, a, b))];
    }
    return Class(f.name, parts);
  }

  // Of a constructor without fields one value is enough, and it is quickly compared with itself. The same for what describes a type.
  function Once(name: string, part: Part): Part {
    var b := part.body;
    if Text.StartsWith(part.name, "create_") && part.inputs == [] && |b| > 8 && b[..3] == ["let", "$dt", "="] && b[|b| - 4..] == [";", "return", "$dt", ";"]
       && |b| - 4 >= 3
    then part.(body := ["return", name, ".", "$" + part.name, "??="] + b[3..|b| - 4] + [";"])
    else if part.name == "Rtd" && part.inputs == [] && |b| > 3 && b[0] == "return" && b[|b| - 1] == ";" then part.(body := ["return", name, ".", "$Rtd", "??="] + b[1..])
    // The value that a datatype has when nothing is said: each variable for what a method returns begins with it. Seven words are a call of one of
    // the two above.
    else if part.name == "Default" && part.inputs == [] && part.before == ["static"] && |b| > 7 && b[0] == "return" && b[|b| - 1] == ";" && ";" !in b[..|b| - 1]
    then part.(body := ["return", name, ".", "$Default", "??="] + b[1..])
    else part
  }

  // ---------------------------------------------------------------- what the page uses

  // A function, a value, a script, or one method of a class (`part` is its name). It is there when its names are said somewhere that is there.
  datatype Piece = Piece(unit: string, part: string, words: set<string>)

  function WordsIn(tokens: seq<string>): set<string> { set w <- tokens | IsName(w) }

  // The word for "a value of Dafny is written as a text here": what print does, and `+` of a text and a value. Only then is the toString of a
  // datatype needed, which is a tenth of a small page. The runtime says _dafny$toString too, in the toString of its sets and maps: that does not count.
  const Writes := "toString$"

  // The toString that Dafny writes for a datatype, and not a function of somebody with that name.
  predicate IsWriter(part: Part) { part.name == "toString" && part.inputs == [] && |part.body| > 5 && part.body[..5] == ["if", "(", "this", ".", "$tag"] }

  function Asked(words: set<string>): set<string> { if "_dafny$toString" in words then words + {Writes} else words }

  function PiecesOf(u: Unit, isRuntime: bool := false): seq<Piece> {
    match u
    case Class(name, parts) =>
      [Piece(name, "", {})] + seq(|parts|, i requires 0 <= i < |parts| =>
        var words := WordsIn(parts[i].inputs + parts[i].body);
        if IsWriter(parts[i]) then Piece(name, Writes, words)
        else Piece(name, if parts[i].name == "constructor" then "" else parts[i].name, Asked(words)))
    case Raw(name, code) => [Piece(name, "", if isRuntime then WordsIn(code) else Asked(WordsIn(code)))]
    case _ => [Piece(u.name, "", Asked(WordsIn(u.part.inputs + u.part.body)))]
  }

  // All words of what the page uses, when it starts with `first`.
  method Used(units: seq<Unit>, first: string, runtime: nat := 0) returns (words: set<string>) {
    var all := new Buffer<Piece>();
    for i := 0 to |units|
      invariant all.Valid() && fresh(all.Own())
    { all.PutAll(PiecesOf(units[i], i < runtime)); }
    var left := all.Contents();
    words := {first, ""};
    while true
      decreases |left|
    {
      var next := new Buffer<Piece>();
      var now := new Buffer<Piece>();
      for i := 0 to |left|
        invariant next.Valid() && fresh(next.Own()) && now.Valid() && fresh(now.Own()) && next.Own() !! now.Own()
        invariant |next.all| + |now.all| == i
      {
        if left[i].unit in words && left[i].part in words { now.Put(left[i]); } else { next.Put(left[i]); }
      }
      var found := now.Contents();
      if found == [] { return; }
      left := next.Contents();
      words := words + (set p <- found, w <- p.words :: w);
    }
  }

  // ---------------------------------------------------------------- short names

  const Letters := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

  // 0 is a, 51 is Z, 52 is aa.
  function Short(n: nat): string {
    if n < |Letters| then [Letters[n]] else Short(n / |Letters| - 1) + [Letters[n % |Letters|]]
  }

  const Reserved := {"do", "if", "in", "of", "as", "is"}

  // Is it a list of names, with `) =>` after it?
  predicate AreInputs(body: seq<string>, i: nat)
    decreases |body| - i
  {
    i + 1 < |body| && if body[i] == ")" then Text.StartsWith(body[i + 1], "=>") else (IsName(body[i]) || body[i] == ",") && AreInputs(body, i + 1)
  }

  // The words of a part that it declares itself: what comes after let and const, inputs, and the names of loops.
  method Declared(inputs: seq<string>, body: seq<string>) returns (names: seq<string>) {
    names := Sort.Where(inputs, (w: string) => IsName(w));
    var isInputs := false;
    for i := 0 to |body| {
      var w := body[i];
      if isInputs && w == ")" { isInputs := false; }
      else if isInputs { if IsName(w) { names := names + [w]; } }
      else if w == "(" && ((i > 0 && body[i - 1] == "function") || AreInputs(body, i + 1)) { isInputs := true; }
      else if IsName(w) && ((i > 0 && body[i - 1] in ["let", "const"]) || (i + 2 < |body| && body[i + 1] == ":" && body[i + 2] in ["{", "for", "while"])) { names := names + [w]; }
    }
    names := Sort.Distinct(names);
  }

  // Is it `let a = ...; let b = ...; return ...;`? Dafny writes a method in another way when there is a call in it: let r; r = ...; return r;
  method IsFunction(c: Code) returns (r: bool)
    requires c.Valid()
  {
    var i := 0;
    while i < |c.all| && c.all[i] == "let" && c.At(i + 2) == "="
      invariant i <= |c.all|
    {
      i := c.Next(i, |c.all|, [";"]);
      if i < |c.all| { i := i + 1; }
    }
    return c.At(i) == "return";
  }

  // No name, or one that means the same everywhere: that of a function of Dafny, or of a value. A name that this does not know can be a variable.
  predicate IsFixed(word: string) { !IsName(word) || IsOfDafny(word) || word in ["true", "false", "null", "undefined", "_dafny", "new"] }

  // The parts of a function that need none of its inputs are the same each time, and then once is enough: a function of Dafny has no effects.
  // So an icon in each row of a table is made once, and it is quickly compared with itself. `once` are the names that these parts get.
  method Constant(body: seq<string>, own: seq<string>, start: nat) returns (r: seq<string>, once: seq<string>) {
    r, once := body, [];
    var brackets := Bracketed(body);
    if brackets.None? { return; }
    var c := brackets.value;
    var isFunction := IsFunction(c);
    if !isFunction { return; }
    var out := new Buffer<string>();
    var i := 0;
    while i < |body|
      invariant out.Valid() && fresh(out.Own())
      decreases |body| - i
    {
      var isMember := c.At(i + 1) == ".";
      var open := if isMember then i + 3 else i + 1;
      if IsOfDafny(body[i]) && (i == 0 || body[i - 1] !in [".", "new"]) && c.At(open) == "(" && c.Opens(open, |body|) && c.ends[open] > open + 1 {
        var end := c.ends[open];
        var isFree := true;
        for k := open to end { if !(IsFixed(body[k]) && body[k] !in own) && body[k - 1] != "." { isFree := false; } }
        if isFree {
          var name := "$" + Format.Nat(start + |once|);
          out.PutAll(["(", name, "??="]);
          out.PutAll(body[i..end + 1]);
          out.Put(")");
          once := once + [name];
          i := end + 1;
          continue;
        }
      }
      out.Put(body[i]);
      i := i + 1;
    }
    r := out.Contents();
  }

  function Renamed(tokens: seq<string>, names: map<string, string>): seq<string> {
    seq(|tokens|, i requires 0 <= i < |tokens| =>
      if tokens[i] in names && (i == 0 || tokens[i - 1] != ".") then names[tokens[i]] else tokens[i])
  }

  // The same part, with short names for what it declares: names that it does not say otherwise.
  method WithShortNames(part: Part, units: map<string, string>) returns (r: Part) {
    var own := Declared(part.inputs, part.body);
    var taken := WordsIn(part.inputs + part.body);
    var names := units;
    var n := 0;
    for i := 0 to |own| {
      var short := Short(n);
      n := n + 1;
      for tries := 0 to 5_000 {
        if short !in taken && short !in Reserved { break; }
        short := Short(n);
        n := n + 1;
      }
      names := names[own[i] := short];
    }
    return part.(inputs := Renamed(part.inputs, names), body := Renamed(part.body, names));
  }

  // ---------------------------------------------------------------- the script

  function Heads(part: Part): seq<string> { ["("] + part.inputs + [")", "{"] + part.body + ["}"] }

  method CodeOf(u: Unit, used: set<string>, names: map<string, string>, start: nat) returns (r: seq<string>, count: nat) {
    count := 0;
    var name := if u.name in names then names[u.name] else u.name;
    match u {
      case Function(_, part) =>
        var own := Declared(part.inputs, part.body);
        var body, once := Constant(part.body, own, start);
        var p := WithShortNames(part.(body := body), names);
        return (if once == [] then [] else ["let"] + Tokenwise(once) + [";"]) + ["function"] + p.before + [name] + Heads(p), |once|;
      case Value(_, part) =>
        var p := WithShortNames(part, names);
        var value := if |p.body| > 2 && p.body[0] == "return" && p.body[|p.body| - 1] == ";" && ";" !in p.body[..|p.body| - 1] then p.body[1..|p.body| - 1]
                     else ["(", "(", ")", "=>", "{"] + p.body + ["}", ")", "(", ")"];
        return ["let", name + "$", ";", "function", name, "(", ")", "{", "return", name + "$", "??=", "("] + value + [")", ";", "}"], 0;
      case Class(_, parts) =>
        r := ["class", name, "{"];
        for i := 0 to |parts| {
          if IsKept(parts[i], used) {
            var p := WithShortNames(parts[i], names);
            r := r + p.before + [p.name] + Heads(p);
          }
        }
        r := r + ["}"];
      case Raw(_, code) => return Renamed(code, names), 0;
    }
  }

  function Tokenwise(names: seq<string>): seq<string> { if names == [] then [] else (if |names| == 1 then names else [names[0], ","] + Tokenwise(names[1..])) }

  predicate IsKept(part: Part, used: set<string>) { part.name == "constructor" || (if IsWriter(part) then Writes in used else part.name in used) }

  function TokensOf(u: Unit, used: set<string>): seq<string> {
    match u
    case Class(_, parts) => AllTokens(Sort.Where(parts, (p: Part) => IsKept(p, used)))
    case Raw(_, code) => code
    case _ => u.part.body
  }

  function AllTokens(parts: seq<Part>): seq<string> { if parts == [] then [] else parts[0].body + AllTokens(parts[1..]) }

  // Is it a name of something in Dafny, such as Notes$App? (Dafny writes rtd$_T for a type that is an input, and _$$_default for a variable
  // whose name is a word of JavaScript, as in Result.GetOr.)
  predicate IsOfDafny(word: string) {
    IsName(word) && !Text.StartsWith(word, "rtd$") && !(Text.StartsWith(word, "_$$_") && '$' !in word[4..]) && match Text.IndexOf(word, '$') case Some(i) => 0 < i < |word| - 1 case None => false
  }

  // What is needed, and in none of the scripts.
  method Missing(units: seq<Unit>, used: set<string>, names: map<string, string>) returns (missing: seq<string>) {
    missing := [];
    for i := 0 to |units| {
      missing := missing + Sort.Where(TokensOf(units[i], used), (w: string) => IsOfDafny(w) && w !in names);
    }
    missing := Sort.Distinct(missing);
  }

  // The names of what the types of the program have.
  method MembersOf(c: Code, found: seq<Found>) returns (names: set<string>)
    requires c.Valid() && forall f <- found :: f.start <= f.end <= |c.all|
  {
    names := {};
    for i := 0 to |found| {
      if found[i].isClass {
        var parts := PartsOf(c, found[i].start, found[i].end);
        names := names + set p <- parts :: c.At(p.1);
      }
    }
  }

  // `code` is what Dafny wrote, `before` and `after` are scripts by hand, and `first` the function that starts the page: Page$Main.
  // `isPlain`: with the long names, to find something in it.
  // JavaScript of a project: nothing of it changes, and its names are its own. In texts and patterns, where these can be, they mean the same.
  function AsItIs(code: string): string {
    "(() => {\"use strict\";\n" + Text.Replace(Text.Replace(Text.Replace(code, "</s", "<\\/s"), "</S", "<\\/S"), "<!--", "<!\\x2d-") + "\n})();\n"
  }

  method Make(code: string, before: string, after: string, first: string, isPlain: bool := false) returns (r: Result<string, string>) {
    var tokens := Tokens(code);
    var program := Bracketed(tokens);
    tokens := Tokens(before);
    var runtime := Bracketed(tokens);
    tokens := Tokens(after);
    var browser := Bracketed(tokens);
    if program.None? || runtime.None? || browser.None? { return Failure("the brackets of a script do not match"); }
    var front := Declarations(runtime.value);
    var back := Declarations(browser.value);
    var found, modules := Look(program.value);
    var fields, tags := Shortcuts(program.value, found);
    var members := MembersOf(program.value, found);
    var names := Names(modules, set f <- found :: f.name, set f <- found | !f.isClass && "get" in f.before :: f.name,
                       set u: Unit <- front + back :: u.name, fields, tags, members);
    var units := new Buffer<Unit>();
    units.PutAll(front);
    for i := 0 to |found|
      invariant units.Valid() && fresh(units.Own())
    {
      // A script by hand can have something instead of code in Dafny: see UiRuntime.js.
      if found[i].name !in names.scripts {
        var u := UnitOf(program.value, found[i], names);
        units.Put(u);
      }
    }
    units.PutAll(back);
    var all := units.Contents();
    var used := Used(all, first, |front|);
    all := Sort.Where(all, (u: Unit) => u.name in used);
    var short: map<string, string> := map[];
    for i := 0 to |all| {
      if '$' in all[i].name { short := short[all[i].name := if isPlain then all[i].name else "$" + Short(i)]; }
    }
    var missing := Missing(all, used, short);
    if missing != [] { return Failure("the page uses what has no code for browsers: " + Text.Replace(Text.Join(missing, ", "), "$", ".")); }
    if first !in short { return Failure("there is no " + first); }
    var out := new Buffer<char>();
    out.PutAll("(()=>{\"use strict\";\n");
    var count: nat := 0;
    for i := 0 to |all|
      invariant out.Valid() && fresh(out.Own())
    {
      var one, more := CodeOf(all[i], used, short, count);
      count := count + more;
      Write(one, out);
      out.Put('\n');
    }
    out.PutAll(short[first] + "();})();\n");
    var text := out.Contents();
    return Success(text);
  }
}
