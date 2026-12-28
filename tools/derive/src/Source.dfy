// What a Dafny file says about its annotated datatypes. Only as much of the language as that needs: Dafny itself reads the
// file as well, and says what is wrong with the rest.
module DeriveSource {
  import opened Std.Wrappers
  import Plus.Text
  import Plus.Format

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
    while end < |text| && text[end] != '"'
      invariant start <= end <= |text|
    {
      end := if !verbatim && text[end] == '\\' && end + 2 <= |text| then end + 2 else end + 1;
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

  // `space` is the module that it is in, "" for none.
  datatype Declaration = Declaration(
    space: string, name: string, generic: bool, notes: seq<Note>, constructors: seq<Constructor>, line: nat)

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

  // The arguments of a note, up to its "}": split at the commas that are in no bracket. `start` is where this one starts.
  function {:tailrecursion} ReadArguments(p: Place, start: nat, depth: nat, done: seq<string>): (r: Found<seq<string>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left()
  {
    if p.Ends() then Wrong(p, "a note that starts with {: does not end")
    else
      var text := p.Now().text;
      var here := if start <= p.Now().from <= |p.text| then p.text[start..p.Now().from] else "";
      if text == "}" && depth == 0 then
        Success((if Text.Trim(here) == "" && done == [] then [] else done + [Text.Trim(here)], p.Next()))
      else if text == "," && depth == 0 then ReadArguments(p.Next(), p.Now().to, depth, done + [Text.Trim(here)])
      else
        var deeper := if text in ["(", "[", "{", "{:"] then depth + 1 else if text in [")", "]", "}"] && depth > 0 then depth - 1 else depth;
        ReadArguments(p.Next(), start, deeper, done)
  }

  function ReadNotes(p: Place): (r: Found<seq<Note>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() <= p.Left()
    decreases p.Left()
  {
    if !p.Is("{:") || p.Ends() then Success(([], p))
    else
      var (name, q) :- ReadWord(p.Next());
      var (arguments, end) :- ReadArguments(q, p.Next().Now().to, 0, []);
      var (rest, after) :- ReadNotes(end);
      Success(([Note(name, arguments, p.Now().line)] + rest, after))
  }

  function ReadFields(p: Place): (r: Found<seq<Field>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() < p.Left()
    decreases p.Left()
  {
    var (notes, q) :- ReadNotes(p);
    var (name, colon) :- ReadWord(q);
    if name == "ghost" then Wrong(q, "a ghost field is not there when the program runs")
    else if !colon.Is(":") then Wrong(colon, "every field needs a name: name: type")
    else
      var typed :- Skip(colon, ":");
      var (kind, end) :- ReadType(typed);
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

  // From the word after `datatype`. None when it is not annotated; the place is then after the notes.
  function ReadDatatype(p: Place, space: string): (r: Found<Option<Declaration>>)
    requires p.Valid()
    ensures r.Success? ==> r.value.1.Valid() && r.value.1.Left() <= p.Left()
  {
    var (notes, q) :- ReadNotes(p);
    if !IsAnnotated(notes) then Success((None, q))
    else
      var (name, after) :- ReadWord(q);
      if !after.Is("=") then
        Success((Some(Declaration(space, name, true, notes, [], q.Now().line)), after))
      else
        var body :- Skip(after, "=");
        var (constructors, end) :- ReadConstructors(if body.Is("|") then body.Next() else body);
        Success((Some(Declaration(space, name, false, notes, constructors, q.Now().line)), end))
  }

  // The annotated datatypes of a file, in order.
  method Read(text: string) returns (r: Result<seq<Declaration>, Error>) {
    var tokens := Tokens(text);
    var p, found := Place(text, tokens, 0), [];
    // The modules around this place, with the number of brackets that are open inside of each.
    var spaces: seq<(string, nat)>, depth := [], 0;
    while !p.Ends()
      invariant p.Valid()
      decreases p.Left()
    {
      var word := p.Now().text;
      var next := p.Next();
      if word == "module" && p.Now().kind.Word? {
        var notes := ReadNotes(next);
        if notes.Failure? { return Failure(notes.error); }
        var name := ReadName(notes.value.1);
        if name.Failure? { return Failure(name.error); }
        spaces := spaces + [(if |spaces| == 0 then name.value.0 else spaces[|spaces| - 1].0 + "." + name.value.0, depth)];
        next := name.value.1;
      } else if word == "datatype" && p.Now().kind.Word? {
        var read := ReadDatatype(next, if |spaces| == 0 then "" else spaces[|spaces| - 1].0);
        if read.Failure? { return Failure(read.error); }
        if read.value.0.Some? { found := found + [read.value.0.value]; }
        next := read.value.1;
      } else if word == "{" || word == "{:" {
        depth := depth + 1;
      } else if word == "}" && depth > 0 {
        depth := depth - 1;
        if |spaces| > 0 && spaces[|spaces| - 1].1 >= depth { spaces := spaces[..|spaces| - 1]; }
      }
      p := next;
    }
    return Success(found);
  }
}
