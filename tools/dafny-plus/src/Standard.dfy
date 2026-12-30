// The part of Dafny's standard library that a program uses. Dafny reads and checks all of it for each command, which takes longer than most
// programs do; so the commands of dafny-plus that prove nothing new about it get these modules only, as they are written there.
module ToolStandard {
  import opened Std.Wrappers
  import opened Plus.Buffers
  import Plus.Text

  // `name` is without "Std.": Arithmetic.Mul. `text` begins with "module" and ends with the bracket that closes it.
  datatype Part = Part(name: string, text: string)

  predicate IsInName(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "_.'?" }

  // The name at the beginning of `line`.
  function NameAt(line: string): string { line[..Text.SkipWhile(line, 0, IsInName)] }

  // What comes after `mark` in `line`, or "".
  function Behind(line: string, mark: string): string {
    var at := Text.Find(line, mark);
    if at.Some? && at.value + |mark| <= |line| then line[at.value + |mark|..] else ""
  }

  // Each module begins and ends at the start of a line. None: this is not how Dafny 4.11 writes it.
  method Parts(library: string) returns (r: Option<seq<Part>>) {
    var lines := Text.Lines(library);
    var parts := new Buffer<Part>();
    var from: nat := 0;
    var name := "";
    for i := 0 to |lines|
      invariant from <= i && parts.Valid() && fresh(parts.Own())
    {
      var line := lines[i];
      if name == "" {
        if Text.Contains(line, "module ") && Text.EndsWith(line, "{") && !Text.StartsWith(line, " ") {
          name := NameAt(Behind(line, " Std."));
          // One that stands for another in some languages: too much to know here.
          if name == "" || Text.Contains(line, " replaces ") || Text.StartsWith(line, "replaceable ") { return None; }
          from := i;
        } else if line != "" && !Text.StartsWith(line, "//") && !Text.StartsWith(line, "@") {
          return None;
        }
      } else if line == "}" {
        parts.Put(Part(name, Text.Join(lines[from..i + 1], "\n") + "\n"));
        name := "";
      }
    }
    var all := parts.Contents();
    return if name == "" then Some(all) else None;
  }

  // "A.B.C": "A.B.C", "A.B" and "A".
  function Prefixes(name: string): seq<string> {
    var names := Text.Split(name, '.');
    seq(|names|, i requires 0 <= i < |names| => Text.Join(names[..|names| - i], "."))
  }

  // What a part takes from others: import opened A.B, import X = A.B, refines A.B.
  method Taken(part: Part) returns (names: seq<string>) {
    var lines := Text.Lines(part.text);
    var all := new Buffer<string>();
    for i := 0 to |lines|
      invariant all.Valid() && fresh(all.Own())
    {
      var line := Text.Trim(lines[i]);
      if Text.StartsWith(line, "import ") {
        var rest := if Text.Contains(line, " = ") then Behind(line, " = ") else if Text.Contains(line, " opened ") then Behind(line, " opened ") else Behind(line, "import ");
        all.Put(NameAt(rest));
      }
      if Text.Contains(line, " refines ") { all.Put(NameAt(Behind(line, " refines "))); }
    }
    names := all.Contents();
  }

  // The modules that a text names, as Std.A.B.
  method Named(text: string) returns (names: seq<string>) {
    var all := new Buffer<string>();
    var i := Text.Find(text, "Std.");
    while i.Some? && i.value + 4 <= |text|
      invariant all.Valid() && fresh(all.Own())
      decreases |text| - (if i.Some? then i.value else |text|)
    {
      var from := i.value + 4;
      var end := Text.SkipWhile(text, from, IsInName);
      if from <= end <= |text| { all.Put(text[from..end]); }
      i := Text.Find(text, "Std.", from);
      if i.Some? && i.value < from { break; }
    }
    names := all.Contents();
  }

  // The modules of `library` for these programs, and those that they need themselves. None: something here is unusual, and Dafny should
  // read all of its library.
  method For(library: string, programs: seq<string>) returns (r: Option<string>)
    decreases *
  {
    var parts :- Parts(library);
    var known: map<string, Part> := map[];
    for i := 0 to |parts| { known := known[parts[i].name := parts[i]]; }
    var todo: seq<string> := [];
    for i := 0 to |programs| {
      var names := Named(programs[i]);
      for j := 0 to |names| {
        var found := FirstOf(Prefixes(names[j]), known);
        if found.None? { return None; }
        todo := todo + [found.value];
      }
    }
    var used := Closure(known, todo);
    var out := new Buffer<string>();
    for i := 0 to |parts|
      invariant out.Valid() && fresh(out.Own())
    {
      if parts[i].name in used { out.Put(parts[i].text); }
    }
    var texts := out.Contents();
    return Some(Text.Join(texts, "\n"));
  }

  // The names in `known` that these need, and those that they need themselves.
  method Closure(known: map<string, Part>, first: seq<string>) returns (used: set<string>)
    decreases *
  {
    var todo := first;
    used := {};
    while todo != []
      decreases *
    {
      var name := todo[0];
      todo := todo[1..];
      if name in used || name !in known { continue; }
      used := used + {name};
      var taken := Taken(known[name]);
      // A name counts from the module and from each one around it: all that fit are taken.
      var around := Prefixes(name);
      for i := 0 to |taken| {
        var ends := Prefixes(taken[i]);
        for j := 0 to |ends| {
          todo := todo + [ends[j]];
          for k := 0 to |around| { todo := todo + [around[k] + "." + ends[j]]; }
        }
      }
    }
  }

  // The files that have the module `first`, and those with what it needs. A browser gets nothing of the others, and Dafny could not say all of
  // them in JavaScript. None: there is no such module.
  method FilesFor(files: seq<string>, texts: seq<string>, first: string) returns (r: Option<seq<string>>)
    requires |files| == |texts|
    decreases *
  {
    var known: map<string, Part> := map[];
    var named: seq<seq<string>> := [];
    for i := 0 to |files|
      invariant |named| == i
    {
      var lines := Text.Lines(texts[i]);
      var names := [];
      for j := 0 to |lines| {
        var line := Text.Trim(lines[j]);
        if Text.StartsWith(line, "module ") || Text.StartsWith(line, "abstract module ") {
          var rest := Text.TrimStart(Behind(line, "module "));
          if Text.StartsWith(rest, "{:") { rest := Text.TrimStart(Behind(rest, "} ")); }   // {:options ...}
          var name := NameAt(rest);
          names := names + [name];
          known := known[name := Part(name, texts[i])];
        }
      }
      named := named + [names];
    }
    var start := FirstOf(Prefixes(first), known);
    if start.None? { return None; }
    var used := Closure(known, [start.value]);
    var all := [];
    for i := 0 to |files| { if exists name <- named[i] :: name in used { all := all + [files[i]]; } }
    return Some(all);
  }

  function FirstOf(names: seq<string>, known: map<string, Part>): Option<string> {
    if |names| == 0 then None else if names[0] in known then Some(names[0]) else FirstOf(names[1..], known)
  }
}
