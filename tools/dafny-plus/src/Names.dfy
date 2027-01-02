// The names that files declare, and the nearest ones to a name that nobody has declared. People guess names, and programs that write programs do so more often.
module ToolNames {
  import opened DeriveSource
  import opened Std.Wrappers
  import Files = Plus.Files
  import Needed = ToolNeeded
  import Plus.Sort
  import Plus.Text

  type Name = Needed.Name

  // In the module `space`. `inside`: of a type its fields, questions (`Some?`) and functions; of anything else the names of its parameters.
  datatype Known = Known(space: Name, name: string, kind: Kind, inside: seq<string>, file: string)
  datatype Kind = Type | Lemma | Value

  datatype Import = Import(space: Name, name: string, target: Name, isOpened: bool)

  // `spaces`: which module the tokens from here on are in. `closed`: modules with an `export`, which may hide names.
  datatype Source = Source(file: string, tokens: seq<Token>, spaces: seq<(nat, Name)>, known: seq<Known>, imports: seq<Import>, closed: seq<Name>)

  // ---------------------------------------------------------------- what a file declares

  // What a brace belongs to.
  datatype Inside = Module(space: Name) | Members | Other

  const Types := ["datatype", "codatatype", "type", "newtype", "class", "trait"]
  const Others := ["function", "predicate", "method", "lemma", "const", "var", "constructor"]

  method Read(file: string, text: string) returns (source: Source) {
    var tokens := Tokens(text);
    var spaces: seq<(nat, Name)>, closed: seq<Name> := [(0, [])], [];
    var known, imports := [], [];
    var around: seq<Inside>, next := [Module([])], Other;      // next: what the next brace belongs to
    for i := 0 to |tokens|
      invariant |around| > 0
    {
      var text, here := tokens[i].text, around[|around| - 1];
      if !tokens[i].kind.Word? {
        if text in ["{", "{:"] {
          around := around + [if text == "{" then next else Other];
          if text == "{" && next.Module? { spaces := spaces + [(i, next.space)]; }
        } else if text == "}" && |around| > 1 {
          around := around[..|around| - 1];
          if here.Module? { spaces := spaces + [(i, Around(around))]; }
        }
        continue;
      }
      if here.Other? || (i > 0 && tokens[i - 1].text == "by") { continue; }
      var space, at := Around(around), Needed.AfterNote(tokens, i + 1);
      var name := Needed.NameFrom(tokens, at);
      if text == "module" { next := Module(space + name); }
      else if text == "export" { closed := closed + [space]; }
      else if text == "import" {
        var isOpened := name == ["opened"];
        var start := if isOpened then at + 1 else at;
        var own := Needed.NameFrom(tokens, start);
        var after := start + 2 * |own|;      // behind what follows the name
        var target := if 0 < after <= |tokens| && tokens[after - 1].text in ["=", ":"] then Needed.NameFrom(tokens, after) else own;
        if own != [] && target != [] { imports := imports + [Import(space, own[|own| - 1], target, isOpened)]; }
      } else if text in Types && |name| == 1 {
        next := Members;
        var made, inside := [], [];
        if text in ["datatype", "codatatype"] { made, inside := Constructors(tokens, at + 1, space, file); }
        known := known + [Known(space, name[0], Kind.Type, inside, file)] + made;
      } else if text in Others && (text != "var" || here.Members?) {
        next := Other;
        if |name| != 1 { continue; }
        if here.Members? {
          var k := LastType(known);
          if k.Some? { known := known[k.value := known[k.value].(inside := known[k.value].inside + name)]; }
        } else {
          var parameters, _ := Parameters(tokens, at + 1);
          known := known + [Known(space, name[0], if text == "lemma" then Lemma else Value, parameters, file)];
        }
      }
    }
    return Source(file, tokens, spaces, known, imports, closed);
  }

  // The modules that begin in a text, each with whether it is for sure not in another one. Much quicker than Read.
  method Heads(text: string) returns (heads: seq<(Name, bool)>) {
    heads := [];
    var at := 0;
    while at < |text|
      decreases |text| - at
    {
      var start := Text.Find(text, "module ", at);
      if start.None? { return; }
      var end := Text.Find(text, "\n", start.value).GetOr(|text|);
      var tokens := Tokens(text[start.value..end]);
      heads := heads + [(Needed.NameFrom(tokens, Needed.AfterNote(tokens, 1)), start.value == 0 || text[start.value - 1] == '\n')];
      at := end + 1;
    }
  }

  function Around(around: seq<Inside>): Name {
    if |around| == 0 then [] else if around[|around| - 1].Module? then around[|around| - 1].space else Around(around[..|around| - 1])
  }

  function LastType(known: seq<Known>): (r: Option<nat>)
    ensures r.Some? ==> r.value < |known|
  {
    if |known| == 0 then None else if known[|known| - 1].kind.Type? then Some(|known| - 1) else LastType(known[..|known| - 1])
  }

  // Of `datatype T<X> = A(a: nat) | B`, from behind the T: A and B, and what a T has.
  method Constructors(tokens: seq<Token>, start: nat, space: Name, file: string) returns (made: seq<Known>, inside: seq<string>) {
    var i := start;
    while i < |tokens| && tokens[i].text !in ["=", "{"] { i := i + 1; }
    made, inside := [], [];
    while i < |tokens| && tokens[i].text in ["=", "|"]
      decreases |tokens| - i
    {
      var at := Needed.AfterNote(tokens, i + 1);
      if at < |tokens| && tokens[at].text == "|" { at := at + 1; }          // the one before the first
      if at < |tokens| && tokens[at].text == "ghost" { at := at + 1; }
      if at <= i || at >= |tokens| || !tokens[at].kind.Word? { return; }
      var fields, end := Parameters(tokens, at + 1);
      made := made + [Known(space, tokens[at].text, Value, fields, file)];
      inside := inside + [tokens[at].text + "?"] + fields;
      i := end;
    }
  }

  // Of `<X>(a: nat, b: set<X> := {})`: a and b, and the place behind it.
  method Parameters(tokens: seq<Token>, start: nat) returns (names: seq<string>, end: nat)
    ensures end >= start
  {
    names, end := [], start;
    if end < |tokens| && tokens[end].text == "<" { end := EndOf(tokens, end); }
    if end >= |tokens| || tokens[end].text != "(" { return names, start; }
    var first := end;
    end := EndOf(tokens, first);
    var depth: int := 0;
    for i := first to if end < |tokens| then end else |tokens| {
      var text := tokens[i].text;
      depth := depth + if text in Opening then 1 else if text in Closing then -1 else 0;
      if depth == 1 && tokens[i].kind.Word? && i + 2 < |tokens| && tokens[i + 1].text == ":" && tokens[i + 2].text != "=" { names := names + [text]; }
    }
  }

  const Opening := ["(", "[", "{", "{:"]
  const Closing := [")", "]", "}"]

  // Behind the bracket that closes this one.
  method EndOf(tokens: seq<Token>, start: nat) returns (end: nat)
    requires start < |tokens|
    ensures start < end
  {
    var isAngle, depth: int := tokens[start].text == "<", 1;
    end := start + 1;
    while end < |tokens| && depth > 0
      invariant start < end
    {
      var text := tokens[end].text;
      depth := depth + if text in Opening || (isAngle && text == "<") then 1 else if text in Closing || (isAngle && text == ">") then -1 else 0;
      end := end + 1;
    }
  }

  // ---------------------------------------------------------------- which names are near

  // Does `a` become `b` with at most `most` letters more, less or other ones?
  predicate IsTypo(a: string, b: string, most: nat)
    decreases |a| + |b|
  {
    if |a| == 0 || |b| == 0 then |a| + |b| <= most
    else if a[0] == b[0] then IsTypo(a[1..], b[1..], most)
    else most > 0 && (IsTypo(a[1..], b[1..], most - 1) || IsTypo(a[1..], b, most - 1) || IsTypo(a, b[1..], most - 1))
  }

  // ToLowerAscii is to, lower and ascii.
  function Words(name: string, word: string := ""): seq<string>
    decreases |name|
  {
    var done := if word == "" then [] else [word];
    if |name| == 0 then done
    else if name[0] == '_' then done + Words(name[1..])
    else
      var isNew := 'A' <= name[0] <= 'Z' && word != "" && (|name| == 1 || !('A' <= name[1] <= 'Z'));
      var small := [Text.ToLowerAsciiChar(name[0])];
      if isNew then done + Words(name[1..], small) else Words(name[1..], word + small)
  }

  predicate IsPart(part: seq<string>, all: seq<string>) { |part| <= |all| && (part <= all || IsPart(part, all[1..])) }

  // How far it is from what was wanted. 0: only capital letters differ; 1 and 2: a slip of the pen; more: a part of it. None: nobody has meant this one.
  function Distance(wanted: string, name: string): Option<nat> {
    var a, b := Text.ToLowerAscii(wanted), Text.ToLowerAscii(name);
    var most := if |a| < 5 then 0 else if |a| < 9 then 1 else 2;
    if a == b then Some(0)
    else if most > 0 && IsTypo(a, b, 1) then Some(1)
    else if most > 1 && IsTypo(a, b, 2) then Some(2)
    else
      var (few, many) := if |a| < |b| then (Words(wanted), Words(name)) else (Words(name), Words(wanted));
      if |a| > 2 && |b| > 2 && |few| < |many| && IsPart(few, many) then Some(2 + |many| - |few|) else None
  }

  // A name, and how it is written where it was wanted.
  datatype Choice = Choice(name: string, shown: string)

  // At most three, the nearest first. When one differs only in its capital letters, it is that one.
  function Nearest(wanted: string, choices: seq<Choice>): (near: seq<string>)
    ensures |near| <= 3
    ensures forall shown <- near :: IsNear(wanted, choices, shown)
  {
    var close, nearer := Sort.Where(choices, (choice: Choice) => Distance(wanted, choice.name).Some?), Nearer(wanted);
    var sorted := Sort.Sorted(close, nearer);
    assert forall choice <- sorted :: choice in choices && Distance(wanted, choice.name).Some? by {
      Sort.SortedIsPermutation(close, nearer);
      assert forall choice <- sorted :: choice in multiset(sorted);
    }
    var all := seq(|sorted|, i requires 0 <= i < |sorted| => sorted[i].shown);
    assert forall shown <- all :: IsNear(wanted, choices, shown) by {
      forall shown <- all ensures IsNear(wanted, choices, shown) { var i :| 0 <= i < |sorted| && all[i] == shown; assert sorted[i] in choices; }
    }
    var shown := Sort.Distinct(all);
    if |sorted| > 0 && Distance(wanted, sorted[0].name) == Some(0) then [all[0]] else if |shown| > 3 then shown[..3] else shown
  }

  ghost predicate IsNear(wanted: string, choices: seq<Choice>, shown: string) {
    exists choice <- choices :: choice.shown == shown && Distance(wanted, choice.name).Some?
  }

  function Nearer(wanted: string): (Choice, Choice) -> bool {
    (a: Choice, b: Choice) => Distance(wanted, a.name).GetOr(0) <= Distance(wanted, b.name).GetOr(0)
  }

  // ---------------------------------------------------------------- where a name is meant

  // The module around a token.
  function SpaceAt(source: Source, token: nat, last: nat := |source.spaces|): Name
    requires last <= |source.spaces|
    decreases last
  {
    if last == 0 then [] else if source.spaces[last - 1].0 <= token then source.spaces[last - 1].1 else SpaceAt(source, token, last - 1)
  }

  // `import Text` in Plus.Words is Plus.Text, or else Text.
  function Resolved(space: Name, target: Name, modules: seq<Name>): (r: Option<Name>)
    ensures r.Some? ==> r.value in modules
  {
    if space + target in modules then Some(space + target) else if space == [] then None else Resolved(space[..|space| - 1], target, modules)
  }

  // The module that `name` stands for in `space`.
  function Meant(imports: seq<Import>, space: Name, name: string, modules: seq<Name>): (r: Option<Name>)
    ensures r.Some? ==> r.value in modules
  {
    if |imports| == 0 then (if space + [name] in modules then Some(space + [name]) else None)
    else if imports[0].space == space && imports[0].name == name then Resolved(space, imports[0].target, modules)
    else Meant(imports[1..], space, name, modules)
  }
}
