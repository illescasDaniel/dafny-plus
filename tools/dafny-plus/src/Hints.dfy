// What Dafny means when it cannot read a file. At `datatype Note = Note(label: string)` it says "closeparen expected", and points at the place before the word that is wrong.
module ToolHints {
  import opened DeriveSource
  import opened Std.Wrappers
  import Files = Plus.Files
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

  // What to add to what Dafny said.
  method Hints(said: string) returns (hints: seq<string>) {
    hints := [];
    var lines := Text.Lines(said);
    for i := 0 to |lines| {
      var hint := DerivedHint(lines[i]);
      if hint != "" && hint !in hints { hints := hints + [hint]; }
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
