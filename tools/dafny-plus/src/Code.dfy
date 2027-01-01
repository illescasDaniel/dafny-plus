// What to write for the annotated datatypes: functions with schemas, constants with tables, and lemmas that both are
// correct. Nothing here has to be trusted: Dafny proves what was written, like any other code.
module DeriveCode {
  import opened Std.Wrappers
  import opened DeriveSource
  import Plus.Text
  import Plus.Format
  import Plus.TypeScript

  type Written = Result<string, Error>

  const MostFields := 10

  // What the notes are for. Dafny ignores a note that it does not know, so a mistake in one has to be found here: every
  // note either does something or is refused.
  const ForDatatypes := ["json", "table", "tag", "changes"]
  const ForJson := ["name", "between", "most", "decimals", "time", "default", "about", "schema"]
  const ForCalls := ["call", "name"]
  const ForOne := ["between", "most", "decimals", "time", "schema"]
  const ForTables := ["column", "key", "generated", "unique", "references", "initially", "stored"]
  // Those without arguments: {:unique false} would be unique.
  const Flags := ["call", "json", "time", "key", "generated", "unique"]
  // Only one of each of these.
  const Exclusive := [["schema", "between", "time", "decimals"], ["schema", "most"], ["generated", "key"]]

  // ---------------------------------------------------------------- small things

  function Line(text: string): string { text + "\n" }

  function Lines(texts: seq<string>): string { Text.Join(texts, "\n") + "\n" }

  function Quoted(text: string): string { "\"" + text + "\"" }

  function LowerFirst(name: string): string {
    if |name| == 0 then name else [Text.ToLowerAsciiChar(name[0])] + name[1..]
  }

  predicate IsCapital(c: char) { 'A' <= c <= 'Z' }

  // tokenHash as token_hash, userID as user_id and HTTPServer as http_server: from this letter on.
  function SnakeCase(name: string, i: nat := 0): string
    decreases |name| - i
  {
    if i >= |name| then ""
    else
      var starts := i > 0 && IsCapital(name[i]) && name[i - 1] != '_'
                    && (!IsCapital(name[i - 1]) || (i + 1 < |name| && 'a' <= name[i + 1] <= 'z'));
      (if starts then "_" else "") + [Text.ToLowerAsciiChar(name[i])] + SnakeCase(name, i + 1)
  }

  // open_tasks and open-tasks as OpenTasks, for a constant.
  function PascalCase(name: string): string {
    var parts := Text.SplitBy(name, (c: char) => !(IsLetter(c)));
    Text.Join(Mapped(Text.Split(Text.Join(parts, "_"), '_'),
                     (part: string) => if |part| == 0 then "" else [Text.ToUpperAsciiChar(part[0])] + part[1..]), "")
  }

  function Mapped<A, B>(items: seq<A>, f: A -> B): seq<B> { seq(|items|, i requires 0 <= i < |items| => f(items[i])) }

  // All of them, or the first error.
  function Each<A, B>(items: seq<A>, f: A -> Result<B, Error>): Result<seq<B>, Error> {
    if |items| == 0 then Success([])
    else
      var first :- f(items[0]);
      var rest :- Each(items[1..], f);
      Success([first] + rest)
  }

  function Checked(ok: bool, line: nat, message: string): Result<(), Error> {
    if ok then Success(()) else Failure(Error(line, message))
  }

  function Known(notes: seq<Note>, names: seq<string>, what: string): Result<(), Error> {
    if |notes| == 0 then Success(())
    else
      var note := notes[0];
      var _ :- Checked(note.name in names, note.line,
                 "{:" + note.name + "} means nothing for " + what + ". " + (if names == [] then "There are no notes for it" else "Known: " + Text.Join(names, ", ")));
      var _ :- Checked(!Has(notes[1..], note.name), note.line, "{:" + note.name + "} is there twice");
      var _ :- Checked(!(note.name in Flags) || note.arguments == [], note.line, "{:" + note.name + "} takes no argument");
      Known(notes[1..], names, what)
  }

  function Among(notes: seq<Note>, names: seq<string>): seq<Note> {
    if |notes| == 0 then [] else (if notes[0].name in names then [notes[0]] else []) + Among(notes[1..], names)
  }

  function Apart(notes: seq<Note>, groups: seq<seq<string>>): Result<(), Error> {
    if |groups| == 0 then Success(())
    else
      var both := Among(notes, groups[0]);
      if |both| > 1 then Failure(Error(both[1].line, "{:" + both[0].name + "} and {:" + both[1].name + "} do not go together"))
      else Apart(notes, groups[1..])
  }

  // Every note of a field does something.
  function CheckField(d: Declaration, f: Field): Result<(), Error> {
    var _ :- Checked(f.name != "" && f.name[0] != '_' && !('0' <= f.name[0] <= '9'), f.line, "derive takes fields whose name begins with a letter, and not " + f.name);
    var json, table := Has(d.notes, "json"), Has(d.notes, "table");
    var other := Among(f.notes, if json then ForTables else ForJson);
    if json != table && |other| > 0 then
      Failure(Error(other[0].line, "{:" + other[0].name + "} does nothing here: it is for " + (if json then "tables, and " else "JSON, and ")
        + d.name + " has no " + if json then "{:table}" else "{:json}"))
    else
      var _ :- Known(f.notes, ForJson + ForTables, "a field");
      Apart(f.notes, Exclusive)
  }

  function Arguments(note: Note, count: nat): Result<seq<string>, Error> {
    var _ :- Checked(|note.arguments| == count, note.line,
               "{:" + note.name + "} takes " + Format.Nat(count) + (if count == 1 then " argument" else " arguments"));
    Success(note.arguments)
  }

  function ArgumentOf(notes: seq<Note>, name: string): Result<Option<string>, Error> {
    match Find(notes, name)
    case None => Success(None)
    case Some(note) =>
      var arguments :- Arguments(note, 1);
      Success(if |arguments| == 1 then Some(arguments[0]) else None)
  }

  // The name in the note, which is a text, or else this one.
  function NameIn(notes: seq<Note>, note: string, name: string): Written {
    var given :- ArgumentOf(notes, note);
    Success(given.GetOr(Quoted(name)))
  }

  predicate IsEnumeration(d: Declaration) { |d.constructors| > 1 && forall c <- d.constructors :: |c.fields| == 0 }

  // Several constructors, and one has fields.
  predicate IsUnion(d: Declaration) { |d.constructors| > 1 && !IsEnumeration(d) }

  function ShortName(name: string): string {
    match Text.LastIndexOf(name, '.')
    case Some(i) => if i < |name| then name[i + 1..] else name
    case None => name
  }

  predicate IsOption(kind: Type) { ShortName(kind.name) == "Option" && |kind.arguments| == 1 }
  predicate IsEdit(kind: Type) { ShortName(kind.name) == "Edit" && |kind.arguments| == 1 }
  predicate IsBytes(kind: Type) {
    (kind.name == "seq" && |kind.arguments| == 1 && ShortName(kind.arguments[0].name) == "uint8") || ShortName(kind.name) == "bytes"
  }

  // ---------------------------------------------------------------- one value

  // code: a schema, or a type of a column. proof: what proves that it is correct. needs: what has to be known for that,
  // because it was made by hand.
  datatype Value = Value(code: string, proof: seq<string>, needs: seq<string>)

  function Simple(code: string): Value { Value(code, [], []) }

  // S.Positive as Positive, under whatever name Plus.Schema is imported.
  function Plain(name: string): string { if Text.EndsWith(name, ".Positive") then "Positive" else name }

  function Between(kind: Type, note: Note): Result<Value, Error> {
    var limits :- Arguments(note, 2);
    var both := Text.Join(limits, ", ");
    match Plain(kind.name)
    case "nat" => Success(Value("S.NatsBetween(" + both + ")", ["S.NatsBetweenIsCorrect(" + both + ");"], []))
    case "int" => Success(Value("S.IntsBetween(" + both + ")", ["S.BetweenIsCorrect(" + both + ", 0, 0);"], []))
    case "Positive" =>
      var _ :- Checked(|limits| == 2 && limits[0] == "1", note.line, "a Positive starts at 1: {:between 1, ...}");
      Success(Value("S.Positives(" + limits[1] + ")", ["S.PositivesIsCorrect(" + limits[1] + ");"], []))
    case "string" => Success(Value("S.StringsBetween(" + both + ")", ["S.BetweenIsCorrect(0, 0, " + both + ");"], []))
    case _ => Failure(Error(note.line, "{:between} is for nat, int, Positive, string, and Option or seq of them, not for " + kind.name))
  }

  const WithoutSchema := [
    "char", "real", "ORDINAL", "object", "array", "byte", "bytes",
    "uint8", "uint16", "uint32", "uint64", "int8", "int16", "int32", "int64", "nat8", "nat16", "nat32", "nat64"]

  // The schema of a value, without what makes it a list or an option.
  // The datatypes of this module with {:json}, each with what the lemma of its schema asks for.
  type Schemas = map<string, seq<string>>

  function PlainSchema(f: Field, kind: Type, known: Schemas): Result<Value, Error> {
    var decimals :- ArgumentOf(f.notes, "decimals");
    if Has(f.notes, "time") then
      var _ :- Checked(kind.name == "int", f.line, "{:time} is for int, in milliseconds since 1970");
      Success(Value("S.Times()", ["S.TimesIsCorrect();"], []))
    else if decimals.Some? then
      var _ :- Checked(kind.name == "int", f.line, "{:decimals} is for int");
      Success(Value("S.Decimals(" + decimals.value + ")", ["S.DecimalsAreCorrect(" + decimals.value + ");"], []))
    else
      match Plain(kind.name)
      case "bool" => Success(Simple("S.Bools()"))
      case "int" => Success(Simple("S.Ints()"))
      case "nat" => Success(Simple("S.Nats()"))
      case "Positive" => Success(Value("S.Positives(S.MostId)", ["S.PositivesIsCorrect(S.MostId);"], []))
      case "string" => Success(Simple("S.Strings()"))
      case name =>
        var _ :- Checked(|kind.arguments| == 0 && !(name in WithoutSchema), f.line,
                         "no schema is known for " + TypeText(kind) + ": say which with {:schema ...}");
        // By convention, for those made by hand as well.
        var code := name + "Schema()";
        Success(if name in known then Value(code, [name + "SchemaIsCorrect();"], known[name])
                else Value(code, [], ["S.Correct(" + code + ")", "forall x :: !" + code + ".write(x).Null?"]))
  }

  // `most` is for this list, and not for lists inside of it.
  function SchemaOf(f: Field, kind: Type, most: Option<string>, known: Schemas): Result<Value, Error>
    decreases kind
  {
    if kind.name == "seq" && |kind.arguments| == 1 then
      var limit := if most.Some? then "Option.Some(" + most.value + ")" else "Option.None";
      var item :- SchemaOf(f, kind.arguments[0], None, known);
      Success(Value("S.ListOf(" + item.code + (if most.Some? then ", " + limit else "") + ")",
                    item.proof + ["S.ListOfIsCorrect(" + item.code + ", " + limit + ");"], item.needs))
    else
      match Find(f.notes, "between")
      case Some(note) => Between(kind, note)
      case None => PlainSchema(f, kind, known)
  }

  // A field of an object. `code` is an argument of ObjectN, `alone` is only its name and schema, without where the value comes from.
  // `proof` is what proves both.
  datatype Part = Part(code: string, alone: string, proof: seq<string>, needs: seq<string>)

  // `from` is where the value comes from: (x: Note) => x.title
  function JsonField(f: Field, from: string, known: Schemas): Result<Part, Error> {
    var name :- NameIn(f.notes, "name", f.name);
    var schema :- ArgumentOf(f.notes, "schema");
    var about :- ArgumentOf(f.notes, "about");
    var default_ :- ArgumentOf(f.notes, "default");
    var optional, edit := IsOption(f.kind), IsEdit(f.kind);
    var _ :- Checked(f.kind.name != "()", f.line, "a field of type () says nothing");
    var kind := if (optional || edit) && |f.kind.arguments| == 1 then f.kind.arguments[0] else f.kind;
    var most :- ArgumentOf(f.notes, "most");
    var _ :- Checked(most.None? || kind.name == "seq", f.line, "{:most} is for seq");
    var _ :- Checked(default_.None? || !(optional || edit), f.line, "{:default} is for a field that always has a value");
    var value :- if schema.None? then SchemaOf(f, kind, most, known)
                 else Success(Value(schema.value, [], ["S.Correct(" + schema.value + ")"]
                   + if optional || edit then ["forall x :: !" + schema.value + ".write(x).Null?"] else []));
    var description := about.GetOr("\"\"");
    var last := if about.Some? then ", " + about.value else "";
    var head := name + ", " + value.code;
    Success(
      if optional then
        Part("S.Optional(" + head + ", " + from + last + ")",
             "S.One(" + name + ", S.OptionOf(" + value.code + "), Option.Some(Option.None), " + description + ")",
             value.proof + ["S.OptionOfIsCorrect(" + value.code + ");",
                            "S.OneIsCorrect(" + name + ", S.OptionOf(" + value.code + "), Option.Some(Option.None), " + description + ");"], value.needs)
      else if edit then
        Part("S.Editable(" + head + ", " + from + last + ")",
             "S.OneEdit(" + head + ", " + description + ")",
             value.proof + ["S.EditableIsCorrect(" + head + ", " + description + ");"], value.needs)
      else if default_.Some? then
        Part("S.Default(" + head + ", " + default_.value + ", " + from + last + ")",
             "S.One(" + head + ", Option.Some(" + default_.value + "), " + description + ")",
             value.proof + ["S.OneIsCorrect(" + head + ", Option.Some(" + default_.value + "), " + description + ");"],
             value.needs)
      else
        Part("S.Required(" + head + ", " + from + last + ")",
             "S.One(" + head + ", Option.None, " + description + ")",
             value.proof + ["S.OneIsCorrect(" + head + ", Option.None, " + description + ");"], value.needs))
  }

  function TypeText(kind: Type): string
    decreases kind
  {
    if |kind.arguments| == 0 then kind.name
    else kind.name + "<" + Text.Join(seq(|kind.arguments|, i requires 0 <= i < |kind.arguments| => TypeText(kind.arguments[i])), ", ") + ">"
  }

  // ---------------------------------------------------------------- schemas

  // Without those that are there already.
  function {:tailrecursion} Distinct(texts: seq<string>, done: seq<string> := []): seq<string> {
    if |texts| == 0 then done else Distinct(texts[1..], if texts[0] in done then done else done + [texts[0]])
  }

  function Requires(needs: seq<string>): string {
    Text.Join(Mapped(Distinct(needs), (need: string) => "    requires " + need + "\n"), "")
  }

  function Indented(lines: seq<string>): string { Text.Join(Mapped(lines, (line: string) => "    " + line + "\n"), "") }

  // (id, text) => Note(id, text); with numbers as names when a field would hide the datatype.
  function Make(d: Declaration, c: Constructor): string {
    var names := if exists f <- c.fields :: f.name == d.name then Text.Join(seq(|c.fields|, i requires 0 <= i < |c.fields| => (if Text.StartsWith(d.name, "a") then "b" else "a") + Format.Nat(i)), ", ") else Names(c.fields);
    "(" + names + ") => " + d.name + "." + c.name + "(" + names + ")"
  }

  function Names(fields: seq<Field>): string { Text.Join(Mapped(fields, (f: Field) => f.name), ", ") }

  function From(d: Declaration): Field -> string { (f: Field) => "(x: " + d.name + ") => x." + f.name }

  function OneConstructor(d: Declaration): Result<Constructor, Error> {
    if |d.constructors| != 1 then
      Failure(Error(d.line, d.name + " has several constructors" + (if IsEnumeration(d) then ", which are only names" else "") + ": a table is for rows"))
    else
      var c := d.constructors[0];
      var _ :- Known(c.notes, [], "the constructor of " + d.name);
      var _ :- Checked(0 < |c.fields| <= MostFields, d.line,
                 d.name + " needs 1 to " + Format.Nat(MostFields) + " fields, and has " + Format.Nat(|c.fields|));
      var _ :- Each(c.fields, (f: Field) => CheckField(d, f));
      Success(c)
  }

  function EnumerationCode(d: Declaration): Written {
    var called :- Each(d.constructors, (c: Constructor) =>
      var _ :- Known(c.notes, ["name"], "a constructor without fields");
      NameIn(c.notes, "name", LowerFirst(c.name)));
    var _ :- Checked(|Distinct(called)| == |called|, d.line, "two constructors of " + d.name + " have the same name in JSON");
    var names := seq(|d.constructors|, i requires 0 <= i < |d.constructors| =>
      "(" + (if i < |called| then called[i] else "") + ", " + d.name + "." + d.constructors[i].name + ")");
    var schema := "S.Choice(" + d.name + "Names)";
    Success(Lines([
      "  const " + d.name + "Names := [" + Text.Join(names, ", ") + "]",
      "",
      "  function " + d.name + "Schema(): S.Schema<" + d.name + "> { " + schema + " }",
      "",
      "  lemma " + d.name + "SchemaIsCorrect()",
      "    ensures S.Correct(" + d.name + "Schema())",
      "  {",
      "    S.ChoiceIsCorrect(" + d.name + "Names);",
      "  }"]))
  }

  function JsonCode(d: Declaration, known: Schemas): Written {
    if IsEnumeration(d) then EnumerationCode(d)
    else if IsUnion(d) then UnionCode(d, known)
    else
      var c :- OneConstructor(d);
      var parts :- Each(c.fields, (f: Field) => JsonField(f, From(d)(f), known));
      var _ :- DifferentNames(d, c.fields, d.name);
      Success(ObjectCode(d.name + "Schema", d.name, d.name, parts, Make(d, c)))
  }

  // The schema of an object, and the lemma that it is correct. `title` is what the outside world calls it, and `make` is its last argument.
  function ObjectCode(name: string, title: string, kind: string, parts: seq<Part>, make: string): string {
    var count := Format.Nat(|parts|);
    var list := "      " + Text.Join([Quoted(title)] + Mapped(parts, (p: Part) => p.code) + [make], ",\n      ") + ")";
    Line("  function " + name + "(): S.Schema<" + kind + "> {")
    + Line("    S.Object" + count + "(\n" + list)
    + Line("  }\n")
    + Line("  lemma " + name + "IsCorrect()") + Requires(Flat(Mapped(parts, (p: Part) => p.needs)))
    + Line("    ensures S.Correct(" + name + "())") + Line("  {")
    + Indented(ProofsOf(parts))
    + Line("    S.Object" + count + "IsCorrect(\n" + list + ";") + Line("  }")
  }

  // One proof for each field, which leaves nothing behind but what it says: all together take too long when there are ten.
  function ProofsOf(parts: seq<Part>): seq<string> {
    Mapped(parts, (p: Part) =>
      Text.Join(["assert S.CorrectFields(" + p.alone + ") by {", "S.SimpleSchemasAreCorrect();"] + p.proof, "\n      ") + "\n    }")
  }

  // Two fields with one name would both read the first of them.
  function DifferentNames(d: Declaration, fields: seq<Field>, what: string): Result<(), Error> {
    var names :- Each(fields, (f: Field) => NameIn(f.notes, "name", f.name));
    Checked(|Distinct(names)| == |names|, d.line, "two fields of " + what + " have the same name in JSON")
  }

  // The names of the types that this one is made of.
  function NamesInTypes(kinds: seq<Type>): seq<string> {
    if |kinds| == 0 then [] else [kinds[0].name] + NamesInTypes(kinds[0].arguments) + NamesInTypes(kinds[1..])
  }

  // The names of the datatypes with {:json} that these fields need a schema of. One in {:schema ...} is written by hand.
  function NamesInFields(fields: seq<Field>): seq<string> {
    NamesInTypes(Mapped(Kept(fields), (f: Field) => f.kind))
  }

  function Kept(fields: seq<Field>): seq<Field> {
    if |fields| == 0 then [] else (if Has(fields[0].notes, "schema") then [] else [fields[0]]) + Kept(fields[1..])
  }

  // All that can be reached from these names, in that many steps.
  function Reached(names: seq<string>, all: seq<Declaration>, steps: nat): seq<string>
    decreases steps
  {
    if steps == 0 then names
    else
      var inside := (d: Declaration) => if d.name in names && Has(d.notes, "json") then NamesInFields(Flat(Mapped(d.constructors, (c: Constructor) => c.fields))) else [];
      var next := Distinct(names + Flat(Mapped(all, inside)));
      if next == names then names else Reached(next, all, steps - 1)
  }

  predicate ContainsItself(d: Declaration, all: seq<Declaration>) {
    Has(d.notes, "json") && d.name in Reached(Distinct(NamesInFields(Flat(Mapped(d.constructors, (c: Constructor) => c.fields)))), all, |all|)
  }

  // What the lemma of each schema of this module asks for. That includes what the schemas inside of it ask for, so it takes as many
  // rounds as they are deep.
  function NeedsOfAll(all: seq<Declaration>, known: Schemas, rounds: nat): Schemas
    decreases rounds
  {
    var next := NeedsOfEach(all, known);
    if rounds == 0 || next == known then next else NeedsOfAll(all, next, rounds - 1)
  }

  function NeedsOfEach(all: seq<Declaration>, known: Schemas): Schemas {
    if |all| == 0 then map[]
    else
      var d, rest := all[0], NeedsOfEach(all[1..], known);
      if !Has(d.notes, "json") then rest
      else
        var fields := Flat(Mapped(d.constructors, (c: Constructor) => c.fields));
        rest[d.name := Distinct(Flat(Mapped(fields, (f: Field) =>
          match JsonField(f, From(d)(f), known) case Success(part) => part.needs case Failure(_) => [])))]
  }

  function Flat<A>(lists: seq<seq<A>>): seq<A> {
    if |lists| == 0 then [] else lists[0] + Flat(lists[1..])
  }

  // ---------------------------------------------------------------- several constructors

  // A type as it is called in what derive writes: Option, S.Edit and S.Positive, however the file names them. Dafny does not find out the
  // type of a pair by itself where its parts are used.
  function TypeCode(kind: Type): string
    decreases kind
  {
    var name := if IsOption(kind) then "Option" else if IsEdit(kind) then "S.Edit" else if ShortName(kind.name) == "Positive" then "S.Positive" else kind.name;
    if |kind.arguments| == 0 then name
    else name + "<" + Text.Join(seq(|kind.arguments|, i requires 0 <= i < |kind.arguments| => TypeCode(kind.arguments[i])), ", ") + ">"
  }

  // Several of anything as pairs in pairs: (a, (b, c)).
  function Paired(texts: seq<string>, open: string): string {
    if |texts| == 0 then "" else if |texts| == 1 then texts[0]
    else open + "(" + texts[0] + ", " + Paired(texts[1..], open) + ")"
  }

  // The parts of such a pair: a.0, a.1.0, a.1.1.
  function Taken(count: nat, from: string): seq<string> {
    if count == 0 then [] else if count == 1 then [from] else [from + ".0"] + Taken(count - 1, from + ".1")
  }

  // S.Both from the inside out: each one needs those inside of it.
  function BothProofs(alone: seq<string>): seq<string> {
    if |alone| < 2 then []
    else BothProofs(alone[1..]) + ["S.BothIsCorrect(" + alone[0] + ", " + Paired(alone[1..], "S.Both") + ");"]
  }

  // What a constructor becomes: a case with the name `name` in JSON, and what proves it. `pattern` is it in a `match`.
  datatype CaseCode = CaseCode(called: string, name: string, pattern: string, code: string, proof: seq<string>, needs: seq<string>)

  function OneCase(d: Declaration, c: Constructor, tag: string, known: Schemas): Result<CaseCode, Error> {
    var _ :- Known(c.notes, ["name", "about"], "a constructor");
    var name :- NameIn(c.notes, "name", LowerFirst(c.name));
    var about :- ArgumentOf(c.notes, "about");
    var test := "x." + c.name + "?";
    var _ :- Each(c.fields, (f: Field) => CheckField(d, f));
    var parts :- Each(c.fields, (f: Field) =>
      var called :- NameIn(f.notes, "name", f.name);
      var _ :- Checked(called != tag, f.line, "a field of " + c.name + " has the name " + tag + ", which says which constructor it is: give one of them another, with {:name ...} or {:tag ...}");
      JsonField(f, From(d)(f), known));
    var _ :- DifferentNames(d, c.fields, c.name);
    var made := d.name + "." + c.name;
    if |parts| == 0 then
      var all := "(" + name + ", " + made + ", (x: " + d.name + ") => " + test + ", " + about.GetOr("\"\"") + ")";
      Success(CaseCode(c.name, name, c.name, "S.JustName" + all, ["S.JustNameIsCorrect" + all + ";"], []))
    else
      var alone := Mapped(parts, (p: Part) => p.alone);
      var all := "(" + name + ", " + Paired(alone, "S.Both") + ",\n      "
                 + "(a: " + Paired(Mapped(c.fields, (f: Field) => TypeCode(f.kind)), "") + ") => " + made + "(" + Text.Join(Taken(|parts|, "a"), ", ") + "),\n      "
                 + "(x: " + d.name + ") => if " + test + " then Option.Some(" + Paired(Mapped(c.fields, (f: Field) => "x." + f.name), "") + ") else Option.None, "
                 + about.GetOr("\"\"") + ")";
      Success(CaseCode(c.name, name, c.name + "(" + Text.Join(Mapped(c.fields, (_: Field) => "_"), ", ") + ")", "S.CaseOf" + all,
                       ProofsOf(parts) + BothProofs(alone) + ["S.CaseIsCorrect" + all + ";"],
                       Flat(Mapped(parts, (p: Part) => p.needs))))
  }

  // A case and its lemma. Each constructor has its own, since one lemma for all takes too long when there are many. No constructor
  // starts with "_", so X__Number is never one of them.
  function CaseAndLemma(d: Declaration, c: CaseCode, tag: string, i: nat): string {
    var name := d.name + "_" + c.called;
    Line("  function " + name + "(): S.Case<" + d.name + "> {\n    " + c.code + "\n  }\n")
    + Line("  lemma " + name + "IsCorrect()") + Requires(c.needs)
    + Line("    ensures S.IsCase(" + name + "(), " + tag + ", " + c.name + ", " + d.name + "__Number, " + Format.Nat(i) + ")") + Line("  {")
    + Indented(Distinct(["S.SimpleSchemasAreCorrect();"] + c.proof)) + Line("  }\n")
  }

  function UnionCode(d: Declaration, known: Schemas): Written {
    var tag :- NameIn(d.notes, "tag", "type");
    var cases :- Each(d.constructors, (c: Constructor) => OneCase(d, c, tag, known));
    var names := Mapped(cases, (c: CaseCode) => c.name);
    var _ :- Checked(|Distinct(names)| == |names|, d.line, "two constructors of " + d.name + " have the same name in JSON");
    var name, all := d.name + "Schema", Quoted(d.name) + ", " + tag + ", " + d.name + "Cases";
    Success(
      Line("  const " + d.name + "Cases: seq<S.Case<" + d.name + ">> := [" + Text.Join(Mapped(cases, (c: CaseCode) => d.name + "_" + c.called + "()"), ", ") + "]\n")
      + Line("  function " + name + "(): S.Schema<" + d.name + "> { S.Union(" + all + ") }\n")
      + Line("  function " + d.name + "__Number(x: " + d.name + "): (i: nat)") + Line("    ensures i < " + Format.Nat(|cases|)) + Line("  {") + Line("    match x")
      + Lines(seq(|cases|, i requires 0 <= i < |cases| => "    case " + cases[i].pattern + " => " + Format.Nat(i))) + Line("  }\n")
      + Text.Join(seq(|cases|, i requires 0 <= i < |cases| => CaseAndLemma(d, cases[i], tag, i)), "")
      + Line("  lemma " + name + "IsCorrect()") + Requires(Flat(Mapped(cases, (c: CaseCode) => c.needs)))
      + Line("    ensures S.Correct(" + name + "()) && forall x :: !" + name + "().write(x).Null?") + Line("  {")
      + Line("    hide *;") + Line("    reveal " + d.name + "Cases, " + name + ";")
      + Lines(Mapped(cases, (c: CaseCode) => "    " + d.name + "_" + c.called + "IsCorrect();"))
      + Line("    S.MadeOfIsCorrect(" + all + ", [" + Text.Join(names, ", ") + "], " + d.name + "__Number);") + Line("  }"))
  }

  // ---------------------------------------------------------------- tables

  // TaskRow and Task have the columns TaskId, TaskTitle ...
  function PrefixOf(d: Declaration): string {
    if Text.EndsWith(d.name, "Row") && |d.name| > 3 then d.name[..|d.name| - 3] else d.name
  }

  function ColumnName(d: Declaration, f: Field): string { PrefixOf(d) + PascalCase(f.name) }

  function PlainType(f: Field, kind: Type, enumerations: seq<string>): Result<Value, Error> {
    if IsBytes(kind) then Success(Simple("T.Blobs()"))
    else
      match Plain(kind.name)
      case "bool" => Success(Simple("T.Bools()"))
      case "int" => Success(Simple("T.Ints()"))
      case "nat" => Success(Simple("T.Nats()"))
      case "Positive" => Success(Simple("T.Positives()"))
      case "string" => Success(Simple("T.Texts()"))
      case name =>
        var _ :- Checked(name in enumerations, f.line, "no type of a column is known for " + TypeText(kind)
          + ": annotate it with {:json} when it has only names, or say which with {:stored ...}, such as {:stored T.JsonOf(" + name + "Schema())}");
        Success(Value("T.Choice(" + name + "Names)", ["T.ChoiceIsCorrect(" + name + "Names);"], []))
  }

  // The type in {:stored ...}, with its proof when it is one that is known.
  function StoredType(code: string, known: Schemas): Value {
    var inside := (start: string) => if |start| < |code| then code[|start|..|code| - 1] else "";
    if code in ["T.Bools()", "T.Ints()", "T.Nats()", "T.Positives()", "T.Texts()", "T.Blobs()"] then Simple(code)
    else if Text.StartsWith(code, "T.Choice(") then Value(code, ["T.ChoiceIsCorrect(" + inside("T.Choice(") + ");"], [])
    else if Text.StartsWith(code, "T.JsonOf(") then
      var schema := inside("T.JsonOf(");
      var own := Text.EndsWith(schema, "Schema()") && |schema| > 8 && schema[..|schema| - 8] in known;
      Value(code, (if own then [schema[..|schema| - 2] + "IsCorrect();"] else []) + ["T.JsonOfIsCorrect(" + schema + ");"],
            (if own then known[schema[..|schema| - 8]] else ["S.Correct(" + schema + ")"]) + ["T.AlwaysFits(" + schema + ")"])
    else Value(code, [], ["T.CorrectType(" + code + ")"])
  }

  // `name` is the column in the database, as it is written in the code.
  datatype Cell = Cell(name: string, constant: string, code: string, use: string, proof: seq<string>, needs: seq<string>)

  function Rules(f: Field): Written {
    var initially :- ArgumentOf(f.notes, "initially");
    var references :-
      match Find(f.notes, "references")
      case None => Success("")
      case Some(note) =>
        (var _ :- Checked(|note.arguments| == 1 || (|note.arguments| == 2 && note.arguments[1] in ["Refuse", "Cascade", "SetNull"]), note.line,
                    "{:references} takes a column, and Refuse, Cascade or SetNull if you like");
         Success(if |note.arguments| == 2 then ".References(" + note.arguments[0] + ", T." + note.arguments[1] + ")"
                 else if |note.arguments| == 1 then ".References(" + note.arguments[0] + ")" else ""));
    Success((if Has(f.notes, "generated") then ".Generated()" else if Has(f.notes, "key") then ".Key()" else "")
            + (if Has(f.notes, "unique") then ".Unique()" else "") + references
            + (if initially.Some? then ".Initially(" + initially.value + ")" else ""))
  }

  function TableField(d: Declaration, table: string, f: Field, known: Schemas, enumerations: seq<string>): Result<Cell, Error> {
    var column :- NameIn(f.notes, "column", SnakeCase(f.name));
    var _ :- Checked(Has(f.notes, "column") || forall c <- f.name :: IsLetter(c) && c != '?', f.line,
                     f.name + " cannot be the name of a column: say another with {:column \"...\"}");
    var stored :- ArgumentOf(f.notes, "stored");
    var optional := IsOption(f.kind);
    var kind := if optional && |f.kind.arguments| == 1 then f.kind.arguments[0] else f.kind;
    var value :- if stored.Some? then Success(StoredType(stored.value, known))
                 else PlainType(f, kind, enumerations);
    var whole := if optional && stored.None? then "T.Nullable(" + value.code + ")" else value.code;
    var proof := if optional && stored.None? then value.proof + ["T.NullableIsCorrect(" + value.code + ");"] else value.proof;
    var rules :- Rules(f);
    var _ :- Checked(optional || !Text.Contains(rules, ", T.SetNull)"), f.line, "SetNull is for an Option: " + f.name + " cannot be empty");
    Success(Cell(column, ColumnName(d, f), "  const " + ColumnName(d, f) + " := T.Col(" + table + ", " + column + ", " + whole + ")" + rules,
                 ColumnName(d, f) + ".From((x: " + d.name + ") => x." + f.name + ")", proof, value.needs))
  }

  // No two columns, and no two constants, have the same name.
  function DistinctCells(d: Declaration, cells: seq<Cell>): Result<(), Error> {
    if |cells| == 0 then Success(())
    else
      var _ :- Checked(forall other <- cells[1..] :: other.name != cells[0].name && other.constant != cells[0].constant, d.line,
                       d.name + " has the column " + cells[0].name + ", or the name " + cells[0].constant + ", twice");
      DistinctCells(d, cells[1..])
  }

  function CountNotes(fields: seq<Field>, name: string): nat {
    if |fields| == 0 then 0 else (if Has(fields[0].notes, name) then 1 else 0) + CountNotes(fields[1..], name)
  }

  function TableCode(d: Declaration, known: Schemas, enumerations: seq<string>): Written {
    var c :- OneConstructor(d);
    var given :- ArgumentOf(d.notes, "table");
    var table := given.GetOr("");
    var _ :- Checked(|table| > 2 && table[0] == '"', d.line, "{:table} takes the name of the table, in quotes");
    var generated := CountNotes(c.fields, "generated");
    var _ :- Checked(generated + CountNotes(c.fields, "key") <= 1 || generated == 0, d.line, "a {:generated} column is the whole key: no other {:generated} or {:key}");
    var cells :- Each(c.fields, (f: Field) => TableField(d, table, f, known, enumerations));
    var _ :- DistinctCells(d, cells);
    var count, name := Format.Nat(|c.fields|), PascalCase(Text.Replace(table, "\"", ""));
    var _ :- Checked(name != d.name, d.line, "the table and the datatype would both be called " + name);
    var _ :- Checked(forall cell <- cells :: cell.constant != name, d.line, "the table and a column would both be called " + name);
    var list := (space: string) =>
      space + Text.Join([table] + Mapped(cells, (cell: Cell) => cell.use) + [Make(d, c)], ",\n" + space) + ")";
    Success(
      Lines(Mapped(cells, (cell: Cell) => cell.code))
      + Line("  const " + name + ": T.Table<" + d.name + "> := T.Table" + count + "(\n" + list("    ") + "\n")
      + Line("  lemma " + name + "IsCorrect()") + Requires(Flat(Mapped(cells, (cell: Cell) => cell.needs)))
      + Line("    ensures T.CorrectFields(" + name + ".fields)") + Line("  {")
      + Indented(Distinct(["T.SimpleTypesAreCorrect();"] + Flat(Mapped(cells, (cell: Cell) => cell.proof))))
      + Line("    T.Table" + count + "IsCorrect(\n" + list("      ") + ";") + Line("  }"))
  }

  // ---------------------------------------------------------------- changes

  // Names in a note are texts, since Dafny looks up what is in the notes of a datatype.
  function Unquoted(text: string): string {
    if |text| >= 2 && text[0] == '"' && text[|text| - 1] == '"' then text[1..|text| - 1] else ""
  }

  // The datatypes that notes name with {:changes "X"}, without their modules. The caller looks for them in other files.
  function Wanted(all: seq<Declaration>): seq<string> {
    var named := Flat(Mapped(all, (d: Declaration) => match Find(d.notes, "changes")
      case Some(note) => if |note.arguments| > 0 then [ShortName(Unquoted(note.arguments[0]))] else [] case None => []));
    Distinct(named + Without(NamesInCalls(all), Common))
  }

  function Without(names: seq<string>, others: seq<string>): seq<string> {
    if |names| == 0 then [] else (if names[0] in others then [] else [names[0]]) + Without(names[1..], others)
  }

  // What is written before the last dot, or "".
  function SpaceName(name: string): string {
    match Text.LastIndexOf(name, '.') case Some(i) => if i < |name| then name[..i] else "" case None => ""
  }

  predicate IsSpace(space: string, name: string) { space == name || Text.EndsWith(space, "." + name) }

  // Whether one of these imports opens this module. They are "import opened A.B" or "import opened C = A.B".
  predicate Opens(imports: seq<string>, space: string) { exists i <- imports :: Text.EndsWith(i, " " + space) }

  // The same file can be there twice, by its name and as part of the project.
  function Chosen(all: seq<Declaration>, p: Declaration -> bool): seq<Declaration> {
    if |all| == 0 then []
    else
      var rest := Chosen(all[1..], p);
      if p(all[0]) && all[0] !in rest then [all[0]] + rest else rest
  }

  // The datatype that `d` means with `name`: as in Dafny, its own module goes first, then those that it opens.
  function Meant(d: Declaration, name: string, all: seq<Declaration>, line: nat): Result<Declaration, Error> {
    var short, space := ShortName(name), SpaceName(name);
    var every := Chosen(all, (x: Declaration) => x.name == short);
    var own := Chosen(every, (x: Declaration) => if space == "" then x.space == d.space else IsSpace(x.space, space));
    var visible := Chosen(every, (x: Declaration) => Opens(d.imports, x.space));
    var found := if own != [] then own else if visible != [] then visible else every;
    if |found| == 1 then Success(found[0])
    else if |found| == 0 then Failure(Error(line, "there is no datatype " + name + " with {:json} here, in the project, or in the packages with a path in its lemmata.toml"))
    else
      Failure(Error(line, "there are several datatypes " + name + ": " + Text.Join(Mapped(found, (x: Declaration) => x.space + "." + x.name), ", ")
                          + ". Say which one with its module, as in {:changes \"" + found[0].space + "." + short + "\"}"))
  }

  function FieldNamed(fields: seq<Field>, name: string): Option<Field> {
    if |fields| == 0 then None else if fields[0].name == name then Some(fields[0]) else FieldNamed(fields[1..], name)
  }

  // What one field of a change does to its column, and what is known about that.
  datatype Step = Step(code: string, promise: string)

  function StepOf(row: Declaration, change: Declaration, f: Field, fields: seq<Field>, line: nat): Result<Step, Error> {
    match FieldNamed(fields, f.name)
    case None => Failure(Error(line, change.name + "." + f.name + " has no field with this name in " + row.name
        + ": when other code does something with it, say so with {:changes \"" + change.name + "\", \"" + f.name + "\"}"))
    case Some(to) =>
      var _ :- Checked(!Has(to.notes, "generated"), line, change.name + "." + f.name + " would change a {:generated} column");
      var assign := (value: string) => ColumnName(row, to) + ".To(" + value + ")";
      var x := "x." + f.name;
      if IsEdit(f.kind) then
        var _ :- Checked(IsOption(to.kind), line, change.name + "." + f.name + " can be cleared, and " + row.name + "." + f.name + " is no Option");
        var clear, full := assign("Option.None"), assign("Option.Some(" + x + ".value)");
        Success(Step("(if " + x + ".Clear? then [" + clear + "] else if " + x + ".SetTo? then [" + full + "] else [])",
          "    ensures (" + x + ".Clear? ==> " + clear + " in all) && (" + x + ".SetTo? ==> " + full + " in all)"))
      else if IsOption(f.kind) then
        var full := assign(if IsOption(to.kind) then "Option.Some(" + x + ".value)" else x + ".value");
        Success(Step("(if " + x + ".Some? then [" + full + "] else [])", "    ensures " + x + ".Some? ==> " + full + " in all"))
      else
        var full := assign(if IsOption(to.kind) then "Option.Some(" + x + ")" else x);
        Success(Step("[" + full + "]", "    ensures " + full + " in all"))
  }

  // Every field of the datatype in {:changes ...} becomes a change of the column with its name.
  function ChangesCode(d: Declaration, others: seq<Declaration>): Written {
    match Find(d.notes, "changes")
    case None => Success("")
    case Some(note) =>
      var _ :- Checked(Has(d.notes, "table"), note.line, "{:changes} is for a datatype with {:table}");
      var _ :- Checked(|note.arguments| > 0, note.line, "{:changes} takes the name of a datatype in quotes, and those of its fields that are no columns if there are any");
      var _ :- Checked(forall a <- note.arguments :: Unquoted(a) != "", note.line, "{:changes} takes names in quotes: {:changes \"TaskChange\"}");
      if |note.arguments| == 0 || |d.constructors| == 0 then Success("")
      else
        var name, apart := Unquoted(note.arguments[0]), Mapped(note.arguments[1..], Unquoted);
        match Meant(d, name, others, note.line)
        case Failure(error) => Failure(error)
        case Success(change) =>
          var _ :- Checked(|change.constructors| == 1 && |change.constructors[0].fields| > 0, note.line, change.name + " has to have one constructor, with fields");
          var all := if |change.constructors| == 1 then change.constructors[0].fields else [];
          var missing := Without(apart, Mapped(all, (f: Field) => f.name));
          var _ :- Checked(missing == [], note.line, change.name + " has no field " + Text.Join(missing, ", "));
          var _ :- Checked(forall f <- d.constructors[0].fields :: ColumnName(d, f) != PrefixOf(d) + "Changes", note.line,
                           "a column and the function of {:changes} would both be called " + PrefixOf(d) + "Changes");
          var fields := NotAmong(all, apart);
          var steps :- Each(fields, (f: Field) => StepOf(d, change, f, d.constructors[0].fields, note.line));
          Success(
            (if apart == [] then "" else Line("  // Not " + Text.Join(apart, ", ") + ": other code does that."))
            + Line("  function " + PrefixOf(d) + "Changes(x: " + name + "): (all: seq<T.Assignment>)")
            + Lines(Mapped(steps, (s: Step) => s.promise))
            + "  {\n    " + (if |steps| == 0 then "[]" else Text.Join(Mapped(steps, (s: Step) => s.code), "\n    + ")) + "\n  }\n")
  }

  function NotAmong(fields: seq<Field>, names: seq<string>): seq<Field> {
    if |fields| == 0 then [] else (if fields[0].name in names then [] else [fields[0]]) + NotAmong(fields[1..], names)
  }

  // ---------------------------------------------------------------- functions that a page calls

  // A value that is no field: what a function with one parameter takes, or what it answers.
  function OneSchema(f: Field, known: Schemas, nothing: string): Written {
    if f.kind.name == "()" then Success(nothing) else
    var _ :- Known(f.notes, ForOne, "the only parameter of a function");
    var _ :- Apart(f.notes, Exclusive);
    var schema :- ArgumentOf(f.notes, "schema");
    var most :- ArgumentOf(f.notes, "most");
    var optional := IsOption(f.kind);
    var kind := if optional && |f.kind.arguments| == 1 then f.kind.arguments[0] else f.kind;
    var _ :- Checked(most.None? || kind.name == "seq", f.line, "{:most} is for seq");
    var value :- if schema.Some? then Success(Simple(schema.value)) else SchemaOf(f, kind, most, known);
    Success(if optional then "S.OptionOf(" + value.code + ")" else value.code)
  }

  function Parameters(d: Declaration): seq<Field> { if |d.constructors| == 1 then d.constructors[0].fields else [] }

  // The object that a page gives for several parameters, or "".
  function InputCode(d: Declaration, known: Schemas): Written {
    var fields := Parameters(d);
    if |fields| < 2 then Success("")
    else
      var _ :- Checked(|fields| <= MostFields, d.line, d.name + " has more than " + Format.Nat(MostFields) + " parameters");
      var _ :- Each(fields, (f: Field) =>
        var _ :- Checked(f.name != "_", f.line, "a parameter needs a name, since a page says it");
        var _ :- Known(f.notes, ForJson, "a parameter of a function");
        Apart(f.notes, Exclusive));
      var kind := TupleOf(fields);
      var parts :- Each(seq(|fields|, i requires 0 <= i < |fields| => (fields[i], "(x: " + kind + ") => x." + Format.Nat(i))),
                        (it: (Field, string)) => JsonField(it.0, it.1, known));
      var _ :- DifferentNames(d, fields, d.name);
      Success(ObjectCode(d.name + "Input", d.name + "Input", kind, parts, "(" + Names(fields) + ") => (" + Names(fields) + ")"))
  }

  function TupleOf(fields: seq<Field>): string { "(" + Text.Join(Mapped(fields, (f: Field) => TypeCode(f.kind)), ", ") + ")" }

  // The name that the page says, and the schemas of the input and of the answer. `nothing` is the one of ().
  function PartsOfCall(d: Declaration, known: Schemas, nothing: string): Result<(string, string, string), Error> {
    var _ :- Known(d.notes, ForCalls, "a function");
    var _ :- Checked(d.name != "Calls", d.line, "derive would write Calls, which is there already: rename this function, and give it {:name \"calls\"} if the page needs that name");
    var name :- NameIn(d.notes, "name", LowerFirst(d.name));
    var word := if |name| >= 2 && name[0] == '"' then name[1..|name| - 1] else "";
    var _ :- Checked(word == "" || (TypeScript.CanBeConstant(word) && word != "then" && word != "dafny"), d.line,
                     word + " cannot be the name of a function in JavaScript: give " + d.name + " another one with {:name \"...\"}");
    var fields := Parameters(d);
    var kind := d.answer.GetOr(Type("", []));
    var _ :- Checked(ShortName(kind.name) == "Task" && |kind.arguments| == 1, d.line, "a function with {:call} answers with a Task, such as Task<string>");
    var answer :- OneSchema(Field("", if |kind.arguments| == 1 then kind.arguments[0] else kind, [], d.line), known, nothing);
    var input :- if |fields| == 0 then Success(nothing) else if |fields| == 1 then OneSchema(fields[0], known, nothing) else Success(d.name + "Input()");
    Success((name, input, answer))
  }

  // D.Call("greet", S.Strings(), S.Strings(), Greet)
  function CallOf(d: Declaration, known: Schemas): Written {
    var parts :- PartsOfCall(d, known, "D.Nothing()");
    var fields := Parameters(d);
    var run := if |fields| == 0 then "(_: ()) => " + d.name + "()"
               else if |fields| == 1 then d.name
               else "(x: " + TupleOf(fields) + ") => " + d.name + "("
                    + Text.Join(seq(|fields|, i requires 0 <= i < |fields| => "x." + Format.Nat(i)), ", ") + ")";
    Success("D.Call(" + parts.0 + ", " + parts.1 + ", " + parts.2 + ", " + run + ")")
  }

  predicate IsCall(d: Declaration) { d.answer.Some? && Has(d.notes, "call") }

  // All of a module, for Desktop.Start.
  function CallsCode(all: seq<Declaration>, known: Schemas): Written {
    var calls :- Each(Chosen(all, IsCall), (d: Declaration) => CallOf(d, known));
    Success(if |calls| == 0 then ""
            else Line("\n  function Calls(): seq<D.Function> {") + Line("    [" + Text.Join(calls, ",\n     ") + "]") + Line("  }"))
  }

  // The same function for a page in Dafny, with the same types:
  //   function Greet(name: string): U.Task<string> { U.Call("greet", S.Strings(), name, S.Strings()) }
  function PageCallOf(d: Declaration, known: Schemas): Written {
    var parts :- PartsOfCall(d, known, "U.NoValue()");
    var fields := Mapped(Parameters(d), (f: Field) => if f.name == "_" then f.(name := "input") else f);
    var _ :- Checked(forall f <- fields :: f.name !in ["S", "U"], d.line,
                     "a parameter named S or U means something else in what derive writes for the page: take another name");
    var answer := match d.answer case Some(Type(_, arguments)) => (if |arguments| == 1 then TypeCode(arguments[0]) else "()") case None => "()";
    var value := if |fields| == 1 then fields[0].name else "(" + Names(fields) + ")";
    Success(Line("  function " + d.name + "(" + Text.Join(Mapped(fields, (f: Field) => f.name + ": " + TypeCode(f.kind)), ", ") + "): U.Task<" + answer + "> {")
            + Line("    U.Call(" + parts.0 + ", " + parts.1 + ", " + value + ", " + parts.2 + ")") + Line("  }"))
  }

  // The functions of one module for a page. It is a module and a file of its own, since the browser gets nothing of Plus.Desktop.
  function PageModuleCode(space: string, all: seq<Declaration>, others: seq<Declaration>): Written {
    var calls := Chosen(all, IsCall);
    if |calls| == 0 then Success("")
    else
      var names := NamesWhere(all, (d: Declaration) => Has(d.notes, "json"));
      var known := NeedsOfAll(all, map name | name in names :: name := [], |all|);
      var mine := Chosen(all, (d: Declaration) => !IsCall(d) && d.name in NamesInCalls(all));
      var _ :- Checked(|mine| == 0, (if |mine| == 0 then calls[0] else mine[0]).line,
                       (if |mine| == 0 then "" else mine[0].name) + " is needed in the page too, and this module has the functions of the program: give it a module of its own");
      var inputs :- Each(calls, (d: Declaration) => InputCode(d, known));
      var codes :- Each(calls, (d: Declaration) => PageCallOf(d, known));
      Success(
        Line("module " + Text.Replace(space, ".", "_") + "Page {")
        + Line("  import opened Std.Wrappers") + Imports(calls[0].imports, NeedsAll(all, known))
        + Text.Join(Mapped(SchemasOf(NamesInCalls(calls), calls, others), (line: string) => Line("  " + line)), "")
        + Line("  import S = Plus.Schema") + Line("  import U = Plus.Ui")
        + "\n" + Text.Join(Without(codes + inputs, [""]), "\n") + Line("}"))
  }

  // What a page in Dafny needs to call the functions of this file; "" when there are none.
  function PageCode(file: string, all: seq<Declaration>, others: seq<Declaration> := []): Written {
    var modules :- Each(Spaces(all), (space: string) => PageModuleCode(space, InSpace(all, space), all + others));
    var some := Without(modules, [""]);
    Success(if some == [] then "" else Line("// Written by derive, from the functions in " + file + ", for the page. Change those, and run it again.") + Text.Join(some, "\n"))
  }

  // The names of the types in the parameters and answers of functions.
  function NamesInCalls(all: seq<Declaration>): seq<string> {
    if |all| == 0 then [] else (if IsCall(all[0]) then NamesInFields(Parameters(all[0])) + NamesInTypes([all[0].answer.value]) else []) + NamesInCalls(all[1..])
  }

  // The modules where derive writes the schemas of these types: those of the modules that this one opens.
  function SchemasOf(names: seq<string>, all: seq<Declaration>, others: seq<Declaration>): seq<string>
    requires |all| > 0
  {
    var here := all[0];
    var found := Chosen(others, (d: Declaration) => Has(d.notes, "json") && d.name in names && d.space != here.space && Opens(here.imports, d.space));
    var lines := Distinct(Mapped(found, (d: Declaration) => "import opened " + Text.Replace(d.space, ".", "_") + "Derived"));
    Without(lines, here.imports)
  }

  // ---------------------------------------------------------------- the file

  function NamesWhere(all: seq<Declaration>, p: Declaration -> bool): seq<string> {
    if |all| == 0 then [] else (if p(all[0]) then [all[0].name] else []) + NamesWhere(all[1..], p)
  }

  function CodeOf(d: Declaration, known: Schemas, enumerations: seq<string>, others: seq<Declaration>): Written {
    var _ :- Checked(!(d.name in ["S", "T", "Option", "Result", "Outcome"]), d.line,
                     d.name + " means something else in what derive writes, from Plus.Schema, Plus.Tables or Std.Wrappers: take another one");
    if IsCall(d) then InputCode(d, known) else
    var _ :- Known(d.notes, ForDatatypes, "a datatype");
    var _ :- match Find(d.notes, "tag")
      case Some(note) => Checked(Has(d.notes, "json") && IsUnion(d), note.line, "{:tag} is for a datatype with {:json} and several constructors, some with fields")
      case None => Success(());
    var schema :- if Has(d.notes, "json") then JsonCode(d, known) else Success("");
    var table :- if Has(d.notes, "table") then TableCode(d, known, enumerations) else Success("");
    var changes :- ChangesCode(d, others);
    Success(schema + (if schema != "" && table != "" then "\n" else "") + table + (if changes != "" then "\n" else "") + changes)
  }

  // Types that need no import of Std or Plus here.
  const Common := ["bool", "int", "nat", "real", "char", "string", "seq", "set", "map", "Option", "Edit", "Positive",
                   "int8", "int16", "int32", "int64", "uint8", "uint16", "uint32", "uint64"]

  predicate IsCommon(kind: Type, known: Schemas)
    decreases kind
  {
    (ShortName(kind.name) in Common || kind.name in known) && forall a <- kind.arguments :: IsCommon(a, known)
  }

  // The types of the fields are written out for several constructors, and one of them may come from Std or Plus.
  predicate NeedsAll(all: seq<Declaration>, known: Schemas) {
    exists d <- all :: Has(d.notes, "json") && IsUnion(d) && exists c <- d.constructors :: exists f <- c.fields :: !IsCommon(f.kind, known)
  }

  // Modules of the program that this one opens may have the types of fields, and their schemas. Those of Std and Plus are left out unless
  // `everything` is needed, since they have names that a datatype may have as well: S and T are there, and Std.BoundedInts for numbers.
  function Imports(imports: seq<string>, everything: bool): string {
    if |imports| == 0 then ""
    else
      (if !everything && ((Text.Contains(imports[0], " Std.") && !Text.Contains(imports[0], " Std.BoundedInts")) || Text.Contains(imports[0], " Plus.")) then ""
       else if Text.EndsWith(imports[0], " Std.Wrappers") then "" else Line("  " + imports[0])) + Imports(imports[1..], everything)
  }

  // The names of the constants, functions and lemmas in this code. They begin their lines.
  function NamesInCode(lines: seq<string>): seq<string> {
    if |lines| == 0 then []
    else
      var words := Text.Words(Text.Join(Text.SplitBy(if |lines[0]| > 80 then lines[0][..80] else lines[0], (c: char) => c in "(:"), " "));
      (if Text.StartsWith(lines[0], "  ") && !Text.StartsWith(lines[0], "   ") && |words| > 1 && words[0] in ["const", "function", "lemma"] then [words[1]] else [])
      + NamesInCode(lines[1..])
  }

  // Two datatypes, or a field and a datatype, can lead to the same name. `done` are those that are taken.
  function NamedOnce(all: seq<Declaration>, codes: seq<string>, done: seq<string>): Result<(), Error> {
    if |all| == 0 || |codes| == 0 then Success(())
    else
      var names := NamesInCode(Text.Lines(codes[0]));
      var twice := Twice(names, done);
      var _ :- Checked(twice == "", all[0].line, "for " + all[0].name + " derive would write " + twice + ", which is there already: rename the field or the datatype that it is called after");
      NamedOnce(all[1..], codes[1..], done + names)
  }

  // The first of these names that is there before, or "".
  function Twice(names: seq<string>, done: seq<string>): string {
    if |names| == 0 then "" else if names[0] in done then names[0] else Twice(names[1..], done + [names[0]])
  }

  // Everything for the datatypes of one module. What is for A.B is in A_BDerived, outside of A: a module cannot use the one that it is in.
  function ModuleCode(space: string, all: seq<Declaration>, others: seq<Declaration>): Written {
    if |all| == 0 then Success("")
    else
      var _ :- Each(all, (d: Declaration) => Checked(!ContainsItself(d, all), d.line, d.name + " contains itself: write its schema by hand"));
      var names := NamesWhere(all, (d: Declaration) => Has(d.notes, "json"));
      var known := NeedsOfAll(all, map name | name in names :: name := [], |all|);
      var enumerations := NamesWhere(all, (d: Declaration) => Has(d.notes, "json") && IsEnumeration(d));
      var _ :- Checked(space != "", all[0].line, "datatypes and functions with notes have to be in a module");
      var codes :- Each(all, (d: Declaration) => CodeOf(d, known, enumerations, others));
      var calls :- CallsCode(all, known);
      var _ :- NamedOnce(all, codes, Mapped(all, (d: Declaration) => d.name) + if calls == "" then [] else ["Calls"]);
      Success(
        Line("module " + Text.Replace(space, ".", "_") + "Derived {")
        + Line("  import opened Std.Wrappers") + Line("  import opened " + space) + Imports(all[0].imports, NeedsAll(all, known))
        + Text.Join(Mapped(SchemasOf(NamesInCalls(all), all, others), (line: string) => Line("  " + line)), "")
        + Line("  import S = Plus.Schema")
        + (if exists d <- all :: Has(d.notes, "table") then Line("  import T = Plus.Tables") else "")
        + (if calls != "" then Line("  import D = Plus.Desktop") else "")
        + "\n" + Text.Join(Without(codes, [""]), "\n") + (if Without(codes, [""]) == [] && |calls| > 0 then calls[1..] else calls) + Line("}"))
  }

  function Spaces(all: seq<Declaration>): seq<string> { Distinct(Mapped(all, (d: Declaration) => d.space)) }

  function InSpace(all: seq<Declaration>, space: string): seq<Declaration> {
    if |all| == 0 then [] else (if all[0].space == space then [all[0]] else []) + InSpace(all[1..], space)
  }

  // `others` are the datatypes of other files that are Wanted.
  function FileCode(file: string, all: seq<Declaration>, others: seq<Declaration> := []): Written {
    var modules :- Each(Spaces(all), (space: string) => ModuleCode(space, InSpace(all, space), all + others));
    Success(Line("// Written by derive, from the datatypes" + (if exists d <- all :: IsCall(d) then " and functions" else "") + " in " + file + ". Change those, and run it again.") + Text.Join(modules, "\n"))
  }
}
