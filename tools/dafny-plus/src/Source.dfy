// What a Dafny file says about its annotated datatypes, functions with {:call}, and scenarios. Only as much of the language as that needs: Dafny itself reads the
// file as well, and says what is wrong with the rest.
module DeriveSource {
  import opened Std.Wrappers
  import Plus.Text

  datatype Error = Error(line: nat, message: string)

  // ---------------------------------------------------------------- words

  datatype Kind = Word | Literal | Sign | End

  // `from` and `to` are its place in the text; the first line is 1.
  datatype Token = Token(kind: Kind, text: string, line: nat, from: nat, to: nat)

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '_' || c == '?' }

  // Every token is somewhere in the text.
  ghost predicate Within(tokens: seq<Token>, text: string) {
    forall t <- tokens :: t.from <= t.to <= |text|
  }

  // Without spaces and comments. Ends with an End.
  method Tokens(text: string) returns (tokens: seq<Token>)
    ensures |tokens| > 0 && Within(tokens, text)
  {
    tokens := [];
    var i: nat, line: nat := 0, 1;
    while i < |text|
      invariant i <= |text| && Within(tokens, text)
    {
      var c, start, first := text[i], i, line;
      if Text.IsWhitespace(c) {
        i := i + 1;
      } else if Text.At(text, i, "//") {
        i := Text.SkipWhile(text, i, (c: char) => c != '\n');
        if i == start { i := i + 1; }
      } else if Text.At(text, i, "/*") {
        i := EndOfComment(text, i);
      } else {
        var kind := Sign;
        if IsLetter(c) {
          kind := Word;
          i := Text.SkipWhile(text, i, (c: char) => IsLetter(c) || c == '\'');
          if i == start { i := i + 1; }
        } else if c == '"' {
          kind := Literal;
          i := EndOfText(text, i + 1, false);
        } else if Text.At(text, i, "@\"") {
          kind := Literal;
          i := EndOfText(text, i + 2, true);
        } else if c == '\'' {
          kind := Literal;
          i := EndOfChar(text, i);
        } else if Text.At(text, i, "{:") {
          i := i + 2;
        } else {
          i := i + 1;
        }
        tokens := tokens + [Token(kind, text[start..i], first, start, i)];
      }
      line := line + Text.Count(text[start..i], '\n');
    }
    tokens := tokens + [Token(End, "the end of the file", line, |text|, |text|)];
  }

  // Comments can be inside of comments.
  method EndOfComment(text: string, start: nat) returns (end: nat)
    requires Text.At(text, start, "/*") && start < |text|
    ensures start < end <= |text|
  {
    var depth := 1;
    end := if start + 2 <= |text| then start + 2 else |text|;
    while end < |text| && depth > 0
      invariant start < end <= |text|
    {
      if Text.At(text, end, "/*") && end + 2 <= |text| {
        depth, end := depth + 1, end + 2;
      } else if Text.At(text, end, "*/") && end + 2 <= |text| {
        depth, end := depth - 1, end + 2;
      } else {
        end := end + 1;
      }
    }
  }

  // After the quote that ends the text that starts here.
  method EndOfText(text: string, start: nat, verbatim: bool) returns (end: nat)
    requires start <= |text|
    ensures start <= end <= |text|
  {
    end := start;
    // In a verbatim text, two quotes are a quote and a backslash is only that.
    while end < |text| && (text[end] != '"' || (verbatim && Text.At(text, end, "\"\"")))
      invariant start <= end <= |text|
    {
      end := if (if verbatim then text[end] == '"' else text[end] == '\\') && end + 2 <= |text| then end + 2 else end + 1;
    }
    if end < |text| { end := end + 1; }
  }

  method EndOfChar(text: string, start: nat) returns (end: nat)
    requires start < |text|
    ensures start < end <= |text|
  {
    end := if start + 1 < |text| && text[start + 1] == '\\' && start + 3 <= |text| then start + 3 else start + 1;
    end := Text.SkipWhile(text, end, (c: char) => c != '\'' && c != '\n');
    if end < |text| { end := end + 1; }
  }

  // ---------------------------------------------------------------- what is read

  // {:name argument, argument}. An argument is Dafny, as it is in the file.
  datatype Note = Note(name: string, arguments: seq<string>, line: nat)

  datatype Type = Type(name: string, arguments: seq<Type>)

  datatype Field = Field(name: string, kind: Type, notes: seq<Note>, line: nat)

  datatype Constructor = Constructor(name: string, fields: seq<Field>, notes: seq<Note>)

  // `space` is the module that it is in, "" for none. `imports` are the modules that this one opens, as they are written there; `others` those that it
  // imports without opening them.
  // A function with {:call} or {:scenario} is one with an `answer`: its type, and one constructor for the parameters. A method with {:site} has only a name.
  datatype Declaration = Declaration(
    space: string, imports: seq<string>, name: string, notes: seq<Note>, constructors: seq<Constructor>, line: nat, answer: Option<Type> := None,
    others: seq<string> := [])

  function Find(notes: seq<Note>, name: string): Option<Note> {
    if |notes| == 0 then None else if notes[0].name == name then Some(notes[0]) else Find(notes[1..], name)
  }

  predicate Has(notes: seq<Note>, name: string) { Find(notes, name).Some? }

  // ---------------------------------------------------------------- reading

  // A place among the tokens. It never goes beyond the End.
  datatype Place = Place(text: string, tokens: seq<Token>, at: nat)
  {
    ghost predicate Valid() { at < |tokens| && Within(tokens, text) }
    ghost function Left(): nat { if at < |tokens| then |tokens| - at else 0 }
    function Now(): Token requires Valid() { tokens[at] }
    function Next(): (p: Place)
      requires Valid()
      ensures p.Valid() && p.Left() <= Left() && (at + 1 < |tokens| ==> p.Left() < Left())
    {
      if at + 1 < |tokens| then this.(at := at + 1) else this
    }
    predicate Is(text: string) requires Valid() { Now().text == text && !Now().kind.End? }
    predicate Ends() requires Valid() { Now().kind.End? || at + 1 == |tokens| }
  }

  type Found<T> = Result<(T, Place), Error>

  function Wrong<T>(p: Place, message: string): Found<T> requires p.Valid() { Failure(Error(p.Now().line, message)) }

  function Unexpected<T>(p: Place, wanted: string): Found<T> requires p.Valid() {
    Wrong(p, "expected " + wanted + ", not " + p.Now().text)
  }

  // After this sign or word.
  function Skip(p: Place, text: string): (r: Result<Place, Error>)
    requires p.Valid()
    ensures r.Success? ==> r.value.Valid() && r.value.Left() < p.Left()
  {
    if p.Is(text) && !p.Ends() then Success(p.Next())
    else Failure(Error(p.Now().line, "expected " + text + ", not " + p.Now().text))
  }

  function ReadWord(p: Place): (r: Found<string>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
  {
    if p.Now().kind.Word? && !p.Ends() then Success((p.Now().text, p.Next())) else Unexpected(p, "a name")
  }

  // Std.Wrappers.Option is one name.
  function ReadName(p: Place): (r: Found<string>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left()
  {
    var (first, q) :- ReadWord(p);
    if !q.Is(".") || q.Ends() then Success((first, q))
    else
      var (rest, end) :- ReadName(q.Next());
      Success((first + "." + rest, end))
  }

  function ReadType(p: Place): (r: Found<Type>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left(), 0
  {
    if p.Is("(") && !p.Ends() && p.Next().Is(")") && !p.Next().Ends() then Success((Type("()", []), p.Next().Next())) else
    var _ :- (if p.Is("(") then Failure(Error(p.Now().line, "derive does not read tuples and functions here: use a datatype, or a type with a name")) else Success(()));
    var (name, q) :- ReadName(p);
    if !q.Is("<") || q.Ends() then Success((Type(name, []), q))
    else
      var (arguments, end) :- ReadTypes(q.Next());
      var after :- Skip(end, ">");
      Success((Type(name, arguments), after))
  }

  function ReadTypes(p: Place): (r: Found<seq<Type>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left(), 1
  {
    var (first, q) :- ReadType(p);
    if !q.Is(",") || q.Ends() then Success(([first], q))
    else
      var (rest, end) :- ReadTypes(q.Next());
      Success(([first] + rest, end))
  }

  // The arguments of a note, up to its "}": split at the commas that are in no bracket. `here` is what there is of this one,
  // without comments, and `last` is where it ends. The note started in line `first`.
  function {:tailrecursion} ReadArguments(p: Place, first: nat, here: string, last: nat, depth: nat, done: seq<string>)
    : (r: Found<seq<string>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left()
  {
    var text := p.Now().text;
    if p.Ends() || (depth == 0 && text in [")", "]"]) then Failure(Error(first, "the note that starts here with {: does not end"))
    else
      if text == "}" && depth == 0 then
        Success((if here == "" && done == [] then [] else done + [here], p.Next()))
      else if text == "," && depth == 0 then ReadArguments(p.Next(), first, "", p.Now().to, depth, done + [here])
      else
        var deeper := if text in ["(", "[", "{", "{:"] then depth + 1 else if text in [")", "]", "}"] && depth > 0 then depth - 1 else depth;
        var space := if here != "" && last < p.Now().from then " " else "";
        ReadArguments(p.Next(), first, here + space + text, p.Now().to, deeper, done)
  }

  function ReadNotes(p: Place): (r: Found<seq<Note>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() <= p.Left()
    decreases p.Left()
  {
    if !p.Is("{:") || p.Ends() then Success(([], p))
    else
      var (name, q) :- ReadWord(p.Next());
      var (arguments, end) :- ReadArguments(q, p.Now().line, "", p.Next().Now().to, 0, []);
      var (rest, after) :- ReadNotes(end);
      Success(([Note(name, arguments, p.Now().line)] + rest, after))
  }

  // After the value that a field has when it is left out: up to the , or ) that ends the field.
  function SkipValue(p: Place, depth: nat): (r: Result<Place, Error>)
    requires p.Valid()
    ensures r.Success? ==> r.value.Valid() && r.value.Left() <= p.Left()
    decreases p.Left()
  {
    var text := p.Now().text;
    if p.Ends() then Failure(Error(p.Now().line, "expected ), not " + text))
    else if depth == 0 && text in [",", ")"] then Success(p)
    else
      SkipValue(p.Next(), if text in ["(", "[", "{", "{:"] then depth + 1 else if text in [")", "]", "}"] && depth > 0 then depth - 1 else depth)
  }

  function ReadFields(p: Place): (r: Found<seq<Field>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left()
  {
    var (notes, q) :- ReadNotes(p);
    var (name, colon) :- ReadWord(q);
    if name == "ghost" then Wrong(q, "a ghost field is not there when the program runs: write this one by hand")
    else if name == "nameonly" then Wrong(q, "nameonly is not supported here: write this one by hand")
    else if !colon.Is(":") then Wrong(colon, "every field needs a name: name: type")
    else
      var typed :- Skip(colon, ":");
      var (kind, last) :- ReadType(typed);
      var end :- if last.Is(":") && !last.Ends() then SkipValue(last.Next(), 0) else Success(last);
      var field := Field(name, kind, notes, q.Now().line);
      if end.Is(",") && !end.Ends() then
        var (rest, after) :- ReadFields(end.Next());
        Success(([field] + rest, after))
      else
        var after :- Skip(end, ")");
        Success(([field], after))
  }

  function ReadConstructors(p: Place): (r: Found<seq<Constructor>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left()
  {
    var (notes, q) :- ReadNotes(p);
    var (name, after) :- ReadWord(q);
    var (fields, end) :- if !after.Is("(") || after.Ends() then Success(([], after))
                         else if after.Next().Is(")") && !after.Next().Ends() then Success(([], after.Next().Next()))
                         else ReadFields(after.Next());
    if end.Is("|") && !end.Ends() then
      var (rest, last) :- ReadConstructors(end.Next());
      Success(([Constructor(name, fields, notes)] + rest, last))
    else Success(([Constructor(name, fields, notes)], end))
  }

  predicate IsAnnotated(notes: seq<Note>) { Has(notes, "json") || Has(notes, "table") }

  // Notes that nobody but derive has. Where it does not look they would do nothing, and nobody would say so.
  const Own := ["call", "json", "table", "tag", "changes", "between", "most", "decimals", "generated", "references", "initially", "stored",
                "scenario", "cases", "site"]

  function Only(notes: seq<Note>, names: seq<string>): seq<Note> {
    if |notes| == 0 then [] else (if notes[0].name in names then [notes[0]] else []) + Only(notes[1..], names)
  }

  function NotHere(notes: seq<Note>): Result<(), Error> {
    if |notes| == 0 then Success(())
    else if Text.ToLowerAscii(notes[0].name) in Own then
      Failure(Error(notes[0].line, "{:" + notes[0].name + "} does nothing here: it is for "
        + match Text.ToLowerAscii(notes[0].name)
          case "call" => "a function"
          case "scenario" => "a function that returns a Scenario"
          case "cases" => "a function with {:scenario}"
          case "site" => "a method that returns a Site"
          case _ => "a datatype with {:json} or {:table}"))
    else NotHere(notes[1..])
  }

  // From the word after `datatype`. None when it is not annotated; the place is then after the notes.
  function ReadDatatype(p: Place, space: string): (r: Found<Option<Declaration>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() <= p.Left()
  {
    var (notes, q) :- ReadNotes(p);
    if !IsAnnotated(notes) then
      var _ :- NotHere(notes);
      Success((None, q))
    else
      var (name, after) :- ReadWord(q);
      if !after.Is("=") then
        Wrong(q, name + " has type parameters, a type for its size, or a trait: write this one by hand")
      else
        var body :- Skip(after, "=");
        var (constructors, end) :- ReadConstructors(if body.Is("|") then body.Next() else body);
        Success((Some(Declaration(space, [], name, notes, constructors, q.Now().line)), end))
  }

  // From the notes of a function with {:call} or {:scenario}, up to its type.
  function ReadCall(p: Place, space: string): (r: Found<Declaration>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
  {
    var (notes, q) :- ReadNotes(p);
    var (name, after) :- ReadWord(q);
    if !after.Is("(") || after.Ends() then Wrong(q, name + " has type parameters, which are not known where it is called")
    else
      var inside := after.Next();
      var (fields, end) :- if inside.Is(")") && !inside.Ends() then Success(([], inside.Next())) else ReadFields(inside);
      var colon :- Skip(end, ":");
      // A result with a name: (task: Task<nat>).
      var (kind, last) :- if colon.Is("(") && !colon.Ends() then
                            var (_, named) :- ReadWord(colon.Next());
                            var typed :- Skip(named, ":");
                            var (kind, close) :- ReadType(typed);
                            var last :- Skip(close, ")");
                            Success((kind, last))
                          else ReadType(colon);
      Success((Declaration(space, [], name, notes, [Constructor(name, fields, [])], q.Now().line, Some(kind)), last))
  }

  // From the word after `import`: the import again.
  function ReadImport(p: Place): (r: Found<string>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() <= p.Left()
  {
    var opened_, start := p.Is("opened") && !p.Ends(), if p.Is("opened") then p.Next() else p;
    var what := if opened_ then "import opened " else "import ";
    var (name, q) :- ReadName(start);
    if !q.Is("=") || q.Ends() then Success((what + name, q))
    else
      var (other, end) :- ReadName(q.Next());
      Success((what + name + " = " + other, end))
  }

  predicate IsOpened(line: string) { Text.StartsWith(line, "import opened ") }

  function ImportsOf(all: seq<(string, string)>, space: string, areOpened: bool): seq<string> {
    if |all| == 0 then []
    else (if all[0].0 == space && IsOpened(all[0].1) == areOpened then [all[0].1] else []) + ImportsOf(all[1..], space, areOpened)
  }

  // The parts of a list that is written out: ["1", "f(2, 3)"] of "[1, f(2, 3)]". None for a list that is made in another way.
  method Items(list: string) returns (items: Option<seq<string>>) {
    if |list| < 2 || list[0] != '[' || list[|list| - 1] != ']' { return None; }
    var tokens := Tokens(list[1..|list| - 1] + "}");
    var p := Place(list[1..|list| - 1] + "}", tokens, 0);
    return match ReadArguments(p, 1, "", 0, 0, []) case Success((all, end)) => (if end.Now().kind.End? then Some(all) else None) case Failure(_) => None;
  }

  // The annotated datatypes, functions and methods of a file, in order.
  method Read(text: string) returns (r: Result<seq<Declaration>, Error>) {
    var tokens := Tokens(text);
    var p, found := Place(text, tokens, 0), [];
    // The modules around this place, with the number of brackets that are open inside of each.
    var spaces: seq<(string, nat)>, depth := [], 0;
    var imports: seq<(string, string)> := [];
    while !p.Ends()
      invariant p.Valid()
      decreases p.Left()
    {
      var word := p.Now().text;
      var next := p.Next();
      var space := if |spaces| == 0 then "" else spaces[|spaces| - 1].0;
      if word == "module" && p.Now().kind.Word? {
        var notes := ReadNotes(next);
        if notes.Failure? { return Failure(notes.error); }
        var _ :- NotHere(notes.value.0);
        var name := ReadName(notes.value.1);
        if name.Failure? { return Failure(name.error); }
        spaces := spaces + [(if space == "" then name.value.0 else space + "." + name.value.0, depth)];
        next := name.value.1;
      } else if word == "datatype" && p.Now().kind.Word? {
        var read := ReadDatatype(next, space);
        if read.Failure? { return Failure(read.error); }
        if read.value.0.Some? { found := found + [read.value.0.value]; }
        next := read.value.1;
      } else if word == "function" && p.Now().kind.Word? {
        var notes := ReadNotes(next);
        if notes.Failure? { return Failure(notes.error); }
        if Has(notes.value.0, "call") || Has(notes.value.0, "scenario") {
          var read := ReadCall(next, space);
          if read.Failure? { return Failure(read.error); }
          found := found + [read.value.0];
          next := read.value.1;
        } else {
          var _ :- NotHere(Only(notes.value.0, ["cases", "site"]));
        }
      } else if word == "method" && p.Now().kind.Word? {
        var notes := ReadNotes(next);
        if notes.Failure? { return Failure(notes.error); }
        if Has(notes.value.0, "site") {
          var name := ReadWord(notes.value.1);
          if name.Failure? { return Failure(name.error); }
          found := found + [Declaration(space, [], name.value.0, notes.value.0, [], p.Now().line)];
          next := name.value.1;
        }
      } else if word == "import" && p.Now().kind.Word? {
        var read := ReadImport(next);
        if read.Failure? { return Failure(read.error); }
        imports := imports + [(space, read.value.0)];
        next := read.value.1;
      } else if word == "{:" && p.Now().kind.Sign? {
        var notes := ReadNotes(p);
        if notes.Failure? { return Failure(notes.error); }
        var _ :- NotHere(notes.value.0);
        depth := depth + 1;
      } else if word == "{" {
        depth := depth + 1;
      } else if word == "}" && depth > 0 {
        depth := depth - 1;
        if |spaces| > 0 && spaces[|spaces| - 1].1 >= depth { spaces := spaces[..|spaces| - 1]; }
      }
      p := next;
    }
    return Success(seq(|found|, i requires 0 <= i < |found| => found[i].(
      imports := ImportsOf(imports, found[i].space, true), others := ImportsOf(imports, found[i].space, false))));
  }
}
