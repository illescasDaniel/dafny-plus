// What Dafny means when it cannot read a file. At `datatype Note = Note(label: string)` it says "closeparen expected", and points at the place before the word that is wrong.
module ToolHints {
  import opened DeriveSource
  import opened Std.Wrappers
  import Files = Plus.Files
  import Near = ToolNames
  import Path = Plus.Path
  import Plus.Format
  import Plus.Parse
  import Plus.Sort
  import Plus.Text

  // Words of the language that look like good names.
  const Reserved := ["abstract", "allocated", "as", "assert", "assume", "break", "by", "calc", "case", "class", "constructor", "continue", "decreases", "ensures", "exists", "expect",
                     "export", "extends", "forall", "fresh", "function", "ghost", "hide", "import", "in", "invariant", "is", "iterator", "label", "lemma", "map", "match", "method",
                     "modifies", "module", "new", "newtype", "old", "opened", "predicate", "print", "provides", "reads", "refines", "requires", "reveal", "reveals", "seq", "set",
                     "static", "then", "trait", "type", "unchanged", "while", "witness", "yield"]

  datatype Place = Place(file: string, line: nat)

  // "/a/Notes.dfy(3,17): Error: closeparen expected"
  function PlaceOf(said: string): Option<Place> {
    var parts := Text.Split(said, '(');
    if |parts| < 2 || !Text.EndsWith(parts[0], ".dfy") then None
    else
      var numbers := Text.SplitBy(parts[1], c => c == ',' || c == ')');
      if |numbers| < 3 || !Text.StartsWith(numbers[2], ": Error: ") then None
      else match Parse.Nat(numbers[0]) case Success(line) => if line == 0 then None else Some(Place.Place(parts[0], line)) case Failure(_) => None
  }

  // The reserved words that stand where a name belongs, in a line of a file: something is said about them, or they are one of several.
  method Names(line: string) returns (names: seq<string>) {
    var tokens := Tokens(line);
    names := [];
    for i := 0 to |tokens| {
      var isCompared := i + 2 < |tokens| && tokens[i + 1].text == "=" && tokens[i + 2].text == "=";      // `calc == {`, and not `label = 1` or `label => 1`
      var isName := (i + 1 < |tokens| && tokens[i + 1].text in [":", ",", ")", "=", "."] && !isCompared) || (i > 0 && tokens[i - 1].text in ["var", "const"]);
      if tokens[i].text in Reserved && isName { names := names + [tokens[i].text]; }
    }
    names := Sort.Distinct(names);
  }

  // "/a/Notes.dfy(4,20): Error: unresolved identifier: NoteSchema": `derive` makes it, in another module. "": nothing of the kind.
  function DerivedHint(line: string): string {
    var before := ": Error: unresolved identifier: ";
    match Text.Find(line, before)
    case None => ""
    case Some(at) =>
      var name := line[at + |before|..];
      if Text.EndsWith(name, "Schema") && name != "Schema" then name + " is made by `derive`: the module that uses it needs `import opened XDerived`, where X is the module with the type" else ""
  }

  // "Internal error occurred during verification: Pipe is broken." What Dafny says of a proof whose solver is gone; it looks like an error at the place of that proof.
  function SolverHint(line: string): string {
    if Text.Contains(line, "Internal error occurred during verification: ") && (Text.Contains(line, "Pipe is broken") || Text.Contains(line, "Broken pipe"))
    then "this is no error in your code: something stopped the solver, most likely the system, as there was too little memory. Prove less at the same time, with DAFNY_PLUS_PROOFS=1 or `-- --cores:1`"
    else ""
  }

  // ---------------------------------------------------------------- names that nobody has declared

  datatype Missing =
    | Value(name: string)                  // also the name of a module before a dot
    | TypeName(name: string)
    | Member(name: string, owner: string, isCase: bool := false)    // isCase: in a match, where Some? is Some
    | Parameter(name: string)
    | Module(path: Near.Name)

  // What is between the two in a line; "" without them. After the last part comes the end of the line.
  function Between(line: string, before: string, after: string): string {
    match Text.Find(line, before)
    case None => ""
    case Some(at) =>
      var rest := line[at + |before|..];
      if after == "" then rest else match Text.Find(rest, after) case None => "" case Some(end) => rest[..end]
  }

  // What Dafny 4.11 says: "member 'lefft' does not exist in datatype 'Pair'", "module Textt does not exist (position 1 in path Plus.Textt)".
  function MissingIn(line: string): Option<Missing> {
    var value, parameter := Between(line, ": Error: unresolved identifier: ", ""), Between(line, ": Error: the binding named '", "' does not correspond to any formal parameter");
    var typeName := Between(line, ": Error: Type or type parameter is not declared in this scope: ", " (");
    var typeThere := Between(Between(line, ": Error: module '", ""), "' does not declare a type '", "'");
    var member := Between(line, ": Error: member '", "' does not exist in ");
    var constructorName := Between(line, ": Error: member ", " does not exist in type ");
    var module_ := Between(line, ": Error: module ", " does not exist");
    if value != "" then Some(Value(value))
    else if parameter != "" then Some(Parameter(parameter))
    else if typeName != "" then Some(TypeName(typeName))
    else if typeThere != "" then Some(TypeName(typeThere))
    else if member != "" then Some(Member(member, Between(Between(line, "' does not exist in ", ""), "'", "'")))
    else if constructorName != "" then
      var path := Text.Split(Text.Split(Between(line, " does not exist in type ", ""), '<')[0], '.');
      Some(Member(constructorName, path[|path| - 1], true))
    else if module_ != "" then
      var path := Between(line, " in path ", ")");
      Some(Module(if path == "" then [module_] else Text.Split(path, '.')))
    else None
  }

  // Types of Dafny's own library. Their files are not among those of the project, which can have a type with the same name.
  const OfDafny := ["Option", "Result", "Outcome"]

  // How a name is written at a place: `before` is the word before its dot, "." when that is more than a word, and "" without a dot.
  datatype Use = Use(space: Near.Name, before: string, after: string)

  // The same for all places in the line, as the column that Dafny says is not worth a second way to count.
  method UseOf(source: Near.Source, line: nat, name: string) returns (use: Option<Use>) {
    use := None;
    var tokens := source.tokens;
    for i := 0 to |tokens| {
      if tokens[i].line != line || tokens[i].text != name { continue; }
      var before := if i == 0 || tokens[i - 1].text != "." then ""
                    else if i == 1 || !tokens[i - 2].kind.Word? || (i > 2 && tokens[i - 3].text == ".") then "." else tokens[i - 2].text;
      var found := Use(Near.SpaceAt(source, i), before, if i + 1 < |tokens| then tokens[i + 1].text else "");
      if use.Some? && use != Some(found) { return None; }
      use := Some(found);
    }
  }

  // The function that gets `name := ...`: in F(a, name := 3) it is F.
  method CalledWith(source: Near.Source, line: nat, name: string) returns (called: string) {
    called := "";
    var tokens := source.tokens;
    for i := 0 to |tokens| {
      if tokens[i].line != line || tokens[i].text != name || i + 2 >= |tokens| || tokens[i + 1].text != ":" || tokens[i + 2].text != "=" { continue; }
      var open, depth: int := i, 0;
      while open > 0 && depth <= 0 {
        open := open - 1;
        depth := depth + if tokens[open].text in Near.Opening then 1 else if tokens[open].text in Near.Closing then -1 else 0;
      }
      if open == 0 || tokens[open].text != "(" || !tokens[open - 1].kind.Word? || tokens[open - 1].line != line || called !in ["", tokens[open - 1].text] { return ""; }
      called := tokens[open - 1].text;
    }
  }

  // What is declared in the files of the project and of its packages. `known` is only complete for the types and modules that were asked for.
  datatype All = All(known: seq<Near.Known>, modules: seq<Near.Name>, closed: seq<Near.Name>)

  // `spaces`: the last names of the modules that matter; `types`: the names of the types. To read everything would take seconds.
  method ReadAll(files: seq<string>, spaces: seq<string>, types: seq<string>) returns (all: All) {
    var known, modules, closed := [], [], [];
    for i := 0 to |files| {
      var read := Files.ReadText(files[i]);
      var text := read.GetOr("");
      var heads := Near.Heads(text);
      if (exists head <- heads :: head.0 != [] && head.0[|head.0| - 1] in spaces) || (exists name <- types :: Text.Contains(text, name)) {
        var source := Near.Read(files[i], text);
        known := known + source.known;
        closed := closed + source.closed;
        for k := 0 to |source.spaces| { if source.spaces[k].1 != [] { modules := modules + [source.spaces[k].1]; } }
      } else {
        for k := 0 to |heads| { if heads[k].1 && heads[k].0 != [] { modules := modules + [heads[k].0]; } }
      }
    }
    return All(known, Sort.Distinct(modules), closed);
  }

  // A lemma has a long name with many words in it, and is only meant when it is nearly the same.
  function ChoicesIn(all: All, space: Near.Name, areTypes: bool, name: string, before: string): seq<Near.Choice> {
    var there := if space in all.closed then [] else Sort.Where(all.known, (known: Near.Known) =>
      known.space == space && known.kind.Type? == areTypes && (known.kind.Lemma? ==> Near.Distance(name, known.name).GetOr(3) < 3));
    seq(|there|, i requires 0 <= i < |there| => Near.Choice(there[i].name, before + there[i].name))
  }

  // What can be said without a module: what is declared here, and what comes with the imports. Of an import that is not opened only the same name counts.
  function ChoicesHere(all: All, space: Near.Name, areTypes: bool, name: string, imports: seq<Near.Import>): seq<Near.Choice> {
    if |imports| == 0 then ChoicesIn(all, space, areTypes, name, "")
    else
      var module_ := if imports[0].space == space then Near.Resolved(space, imports[0].target, all.modules) else None;
      var there := if module_.None? then [] else ChoicesIn(all, module_.value, areTypes, name, if imports[0].isOpened then "" else imports[0].name + ".");
      ChoicesHere(all, space, areTypes, name, imports[1..])
      + if module_.Some? && !imports[0].isOpened then Sort.Where(there, (choice: Near.Choice) => Near.Distance(name, choice.name) == Some(0)) else there
  }

  // "": nothing is near, or it is not sure what was meant.
  method Said(start: string, name: string, choices: seq<Near.Choice>, file: string := "") returns (hint: string) {
    var near := Near.Nearest(name, choices);
    if near == [] || exists choice <- choices :: choice.name == name && choice.shown == name { return ""; }
    var page := if Text.EndsWith(file, ".dfy") then file[..|file| - 4] + ".md" else "";
    var hasPage := Files.Exists(page);
    return start + ". Nearest: " + Text.Join(near, ", ") + (if page != "" && hasPage then ". All names: " + page else "");
  }

  function CasesIn(inside: seq<string>): seq<string> {
    var cases := Sort.Where(inside, (name: string) => Text.EndsWith(name, "?"));
    seq(|cases|, i requires 0 <= i < |cases| => if cases[i] == "" then "" else cases[i][..|cases[i]| - 1])
  }

  method NearHint(ask: Ask, all: All) returns (hint: string) {
    var source, line := ask.source, ask.line;
    match ask.missing {
      case Member(name, owner, isCase) =>
        var owners := Sort.Where(all.known, (known: Near.Known) => known.kind.Type? && known.name == owner);
        if |owners| != 1 || owner in OfDafny { return ""; }
        var inside := if isCase then CasesIn(owners[0].inside) else owners[0].inside;
        hint := Said(owner + " has no " + name, name, seq(|inside|, i requires 0 <= i < |inside| => Near.Choice(inside[i], inside[i])), owners[0].file);
      case Module(path) =>
        // Dafny only had the files that were needed, and may say that the first name is not there.
        var at := 0;
        while at < |path| && exists name <- all.modules :: path[..at + 1] <= name { at := at + 1; }
        if at >= |path| { return ""; }
        var use := UseOf(source, line, path[at]);
        if use.None? { return ""; }
        // From a module one can see those next to it and those around it; and from everywhere one can name all of them in full.
        var there := Sort.Where(all.modules, (name: Near.Name) => name != [] && name != use.value.space
          && (if at > 0 then name[..|name| - 1] == path[..at] else name[..|name| - 1] <= use.value.space || name[|name| - 1] == path[at]));
        hint := Said("There is no module " + Text.Join(path[..at + 1], "."), path[at],
                     seq(|there|, i requires 0 <= i < |there| => Near.Choice(if there[i] == [] then "" else there[i][|there[i]| - 1], Text.Join(there[i], "."))));
      case Parameter(name) =>
        var called := CalledWith(source, line, name);
        if called == "" { return ""; }
        var use := UseOf(source, line, called);
        if use.None? { return ""; }
        var space := use.value.space;
        if use.value.before != "" {
          var module_ := Near.Meant(source.imports, space, use.value.before, all.modules);
          if module_.None? { return ""; }
          space := module_.value;
        }
        var those := Sort.Where(all.known, (known: Near.Known) => known.space == space && known.name == called && !known.kind.Type?);
        if |those| != 1 { return ""; }
        var inside := those[0].inside;
        hint := Said(called + " has no parameter " + name, name, seq(|inside|, i requires 0 <= i < |inside| => Near.Choice(inside[i], inside[i])), those[0].file);
      case Value(name) => hint := ScopeHint(name, false, source, line, all);
      case TypeName(name) => hint := ScopeHint(name, true, source, line, all);
    }
  }

  method ScopeHint(name: string, isType: bool, source: Near.Source, line: nat, all: All) returns (hint: string) {
    var found := UseOf(source, line, name);
    if found.None? { return ""; }
    var use := found.value;
    if use.before != "" {
      // Text.IndexOf, where Text is a module. Anything else before the dot has a message of its own.
      var module_ := Near.Meant(source.imports, use.space, use.before, all.modules);
      if module_.None? { return ""; }
      var choices := ChoicesIn(all, module_.value, isType || use.after == ".", name, use.before + ".");
      var file := Sort.Where(all.known, (known: Near.Known) => known.space == module_.value);
      hint := Said(use.before + " has no " + name, name, choices, if file == [] then "" else file[0].file);
    } else if use.after == "." {
      var there := Sort.Where(all.modules, (path: Near.Name) => path != [] && path[|path| - 1] == name && path != use.space);
      if |there| == 1 { return name + " is not imported: `import " + Text.Join(there[0], ".") + "`"; }
      var imports := Sort.Where(source.imports, (it: Near.Import) => it.space == use.space);
      hint := Said("There is no " + name + " here", name, seq(|imports|, i requires 0 <= i < |imports| => Near.Choice(imports[i].name, imports[i].name))
                   + ChoicesHere(all, use.space, true, name, source.imports));
    } else if isType || use.after == "(" {
      hint := Said("There is no " + name + " here", name, ChoicesHere(all, use.space, isType, name, source.imports));
    } else {
      // A variable: this does not know those.
      hint := "";
    }
  }

  // ---------------------------------------------------------------- all hints

  // A name that is missing, and the file and line that say it.
  datatype Ask = Ask(missing: Missing, source: Near.Source, line: nat)

  // The last names of the modules in which the name can be, or which have that name.
  method SpacesFor(ask: Ask) returns (names: seq<string>) {
    names := if ask.missing.Module? then ask.missing.path else [];
    if ask.missing.Member? || ask.missing.Module? { return; }
    if ask.missing.Value? { names := [ask.missing.name]; }
    for i := 0 to |ask.source.imports| {
      var target := ask.source.imports[i].target;
      if target != [] { names := names + [target[|target| - 1]]; }
    }
    for i := 0 to |ask.source.spaces| {
      var space := ask.source.spaces[i].1;
      if space != [] { names := names + [space[|space| - 1]]; }
    }
  }

  // What to add to what Dafny said. `files`: all that the project has. They are only read when a name is missing.
  method Hints(said: string, files: seq<string>) returns (hints: seq<string>) {
    hints := [];
    var lines := Text.Lines(said);
    var asks: seq<Ask>, spaces, types := [], [], [];
    for i := 0 to |lines| {
      var hint := DerivedHint(lines[i]) + SolverHint(lines[i]);
      if hint != "" && hint !in hints { hints := hints + [hint]; }
      var missing, place := MissingIn(lines[i]), PlaceOf(lines[i]);
      if hint != "" || missing.None? || place.None? || files == [] { continue; }
      var source;
      if |asks| > 0 && asks[|asks| - 1].source.file == place.value.file { source := asks[|asks| - 1].source; }
      else { var text := Files.ReadText(place.value.file); source := Near.Read(place.value.file, text.GetOr("")); }
      var ask := Ask(missing.value, source, place.value.line);
      var more := SpacesFor(ask);
      asks, spaces, types := asks + [ask], spaces + more, types + if missing.value.Member? then [missing.value.owner] else [];
    }
    if asks != [] {
      var all := ReadAll(files, Sort.Distinct(spaces), Sort.Distinct(types));
      for i := 0 to |asks| {
        var hint := NearHint(asks[i], all);
        if hint != "" && hint !in hints { hints := hints + [hint]; }
      }
    }
    if !Text.Contains(said, "parse errors detected") { return; }
    for i := 0 to |lines| {
      var place := PlaceOf(lines[i]);
      if place.None? { continue; }
      var text := Files.ReadText(place.value.file);
      var all := Text.Lines(text.GetOr(""));
      if |all| < place.value.line { continue; }
      var names := Names(all[place.value.line - 1]);
      for k := 0 to |names| {
        var hint := Path.FileName(place.value.file) + ":" + Format.Nat(place.value.line) + ": `" + names[k] + "` is a word of Dafny and cannot be a name";
        if hint !in hints { hints := hints + [hint]; }
      }
    }
  }
}
