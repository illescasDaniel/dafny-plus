// What to write for the annotated datatypes: functions with schemas, constants with tables, and lemmas that both are
// correct. Nothing here has to be trusted: Dafny proves what was written, like any other code.
module DeriveCode {
  import opened Std.Wrappers
  import opened DeriveSource
  import Plus.Text
  import Plus.Format

  type Written = Result<string, Error>

  const MostFields := 10

  // What the notes are for. Dafny ignores a note that it does not know, so a mistake in one has to be found here: every
  // note either does something or is refused.
  const ForDatatypes := ["json", "table"]
  const ForJson := ["name", "between", "most", "decimals", "time", "default", "about", "schema"]
  const ForTables := ["column", "key", "generated", "unique", "references", "initially", "stored"]
  // Those without arguments: {:unique false} would be unique.
  const Flags := ["json", "time", "key", "generated", "unique"]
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
  function PlainSchema(f: Field, kind: Type, known: seq<string>): Result<Value, Error> {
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
        Success(if name in known then Value(code, [name + "SchemaIsCorrect();"], [])
                else Value(code, [], ["S.Correct(" + code + ")", "forall x :: !" + code + ".write(x).Null?"]))
  }

  // `most` is for this list, and not for lists inside of it.
  function SchemaOf(f: Field, kind: Type, most: Option<string>, known: seq<string>): Result<Value, Error>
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

  // A field of an object. `list` and `proof` are the arguments of ObjectN, and what proves them.
  datatype Part = Part(code: string, proof: seq<string>, needs: seq<string>)

  function JsonField(d: Declaration, f: Field, known: seq<string>): Result<Part, Error> {
    var name :- NameIn(f.notes, "name", f.name);
    var schema :- ArgumentOf(f.notes, "schema");
    var about :- ArgumentOf(f.notes, "about");
    var default_ :- ArgumentOf(f.notes, "default");
    var optional, edit := IsOption(f.kind), IsEdit(f.kind);
    var kind := if (optional || edit) && |f.kind.arguments| == 1 then f.kind.arguments[0] else f.kind;
    var most :- ArgumentOf(f.notes, "most");
    var _ :- Checked(most.None? || kind.name == "seq", f.line, "{:most} is for seq");
    var _ :- Checked(default_.None? || !(optional || edit), f.line, "{:default} is for a field that always has a value");
    var value :- if schema.None? then SchemaOf(f, kind, most, known)
                 else Success(Value(schema.value, [], ["S.Correct(" + schema.value + ")"]
                   + if optional || edit then ["forall x :: !" + schema.value + ".write(x).Null?"] else []));
    var from := "(x: " + d.name + ") => x." + f.name;
    var description := about.GetOr("\"\"");
    var last := if about.Some? then ", " + about.value else "";
    var head := name + ", " + value.code;
    Success(
      if optional then
        Part("S.Optional(" + head + ", " + from + last + ")",
             value.proof + ["S.OptionOfIsCorrect(" + value.code + ");",
                            "S.OneIsCorrect(" + name + ", S.OptionOf(" + value.code + "), Option.Some(Option.None), " + description + ");"], value.needs)
      else if edit then
        Part("S.Editable(" + head + ", " + from + last + ")",
             value.proof + ["S.EditableIsCorrect(" + head + ", " + description + ");"], value.needs)
      else if default_.Some? then
        Part("S.Default(" + head + ", " + default_.value + ", " + from + last + ")",
             value.proof + ["S.OneIsCorrect(" + head + ", Option.Some(" + default_.value + "), " + description + ");"],
             value.needs)
      else
        Part("S.Required(" + head + ", " + from + last + ")",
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

  // (id, text) => Note(id, text)
  function Make(d: Declaration, c: Constructor): string {
    var names := Text.Join(Mapped(c.fields, (f: Field) => f.name), ", ");
    "(" + names + ") => " + d.name + "." + c.name + "(" + names + ")"
  }

  function OneConstructor(d: Declaration): Result<Constructor, Error> {
    if |d.constructors| != 1 then
      Failure(Error(d.line, d.name + " has several constructors" + (if IsEnumeration(d) then ", which are only names: a table is for rows"
                                                                    else ", and one has fields: write this one by hand")))
    else
      var c := d.constructors[0];
      var _ :- Known(c.notes, [], "the constructor of " + d.name);
      var _ :- Checked(0 < |c.fields| <= MostFields, d.line,
                 d.name + " needs 1 to " + Format.Nat(MostFields) + " fields, and has " + Format.Nat(|c.fields|));
      var _ :- Each(c.fields, (f: Field) => CheckField(d, f));
      Success(c)
  }

  function EnumerationCode(d: Declaration): Written {
    var names :- Each(d.constructors, (c: Constructor) =>
      var _ :- Known(c.notes, ["name"], "a constructor without fields");
      var name :- NameIn(c.notes, "name", LowerFirst(c.name));
      Success("(" + name + ", " + d.name + "." + c.name + ")"));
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

  function JsonCode(d: Declaration, known: seq<string>): Written {
    if IsEnumeration(d) then EnumerationCode(d)
    else
      var c :- OneConstructor(d);
      var parts :- Each(c.fields, (f: Field) => JsonField(d, f, known));
      var count, name := Format.Nat(|c.fields|), d.name + "Schema";
      var list := "      " + Text.Join([Quoted(d.name)] + Mapped(parts, (p: Part) => p.code) + [Make(d, c)], ",\n      ") + ")";
      Success(
        Line("  function " + name + "(): S.Schema<" + d.name + "> {")
        + Line("    S.Object" + count + "(\n" + list)
        + Line("  }\n")
        + Line("  lemma " + name + "IsCorrect()") + Requires(Flat(Mapped(parts, (p: Part) => p.needs)))
        + Line("    ensures S.Correct(" + name + "())") + Line("  {")
        + Indented(Distinct(["S.SimpleSchemasAreCorrect();"] + Flat(Mapped(parts, (p: Part) => p.proof))))
        + Line("    S.Object" + count + "IsCorrect(\n" + list + ";") + Line("  }"))
  }

  function Flat(lists: seq<seq<string>>): seq<string> {
    if |lists| == 0 then [] else lists[0] + Flat(lists[1..])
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
  function StoredType(code: string, known: seq<string>): Value {
    var inside := (start: string) => if |start| < |code| then code[|start|..|code| - 1] else "";
    if code in ["T.Bools()", "T.Ints()", "T.Nats()", "T.Positives()", "T.Texts()", "T.Blobs()"] then Simple(code)
    else if Text.StartsWith(code, "T.Choice(") then Value(code, ["T.ChoiceIsCorrect(" + inside("T.Choice(") + ");"], [])
    else if Text.StartsWith(code, "T.JsonOf(") then
      var schema := inside("T.JsonOf(");
      var own := Text.EndsWith(schema, "Schema()") && |schema| > 8 && schema[..|schema| - 8] in known;
      Value(code, (if own then [schema[..|schema| - 2] + "IsCorrect();"] else []) + ["T.JsonOfIsCorrect(" + schema + ");"],
            (if own then [] else ["S.Correct(" + schema + ")"]) + ["T.AlwaysFits(" + schema + ")"])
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

  function TableField(d: Declaration, table: string, f: Field, known: seq<string>, enumerations: seq<string>): Result<Cell, Error> {
    var column :- NameIn(f.notes, "column", SnakeCase(f.name));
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

  function TableCode(d: Declaration, known: seq<string>, enumerations: seq<string>): Written {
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

  // ---------------------------------------------------------------- the file

  function NamesWhere(all: seq<Declaration>, p: Declaration -> bool): seq<string> {
    if |all| == 0 then [] else (if p(all[0]) then [all[0].name] else []) + NamesWhere(all[1..], p)
  }

  function CodeOf(d: Declaration, known: seq<string>, enumerations: seq<string>): Written {
    var _ :- Checked(!(d.name in ["S", "T"]), d.line, d.name + " is the name of Plus.Schema or Plus.Tables in what derive writes: take another one");
    var _ :- Known(d.notes, ForDatatypes, "a datatype");
    var schema :- if Has(d.notes, "json") then JsonCode(d, known) else Success("");
    var table :- if Has(d.notes, "table") then TableCode(d, known, enumerations) else Success("");
    Success(schema + (if schema != "" && table != "" then "\n" else "") + table)
  }

  // Modules of the program that this one opens may have the types of fields, and their schemas. Std and Plus are not needed: S and
  // T are there.
  function Imports(imports: seq<string>): string {
    if |imports| == 0 then ""
    else
      (if Text.Contains(imports[0], " Std.") || Text.Contains(imports[0], " Plus.") then "" else Line("  " + imports[0])) + Imports(imports[1..])
  }

  // Everything for the datatypes of one module. What is for A.B is in A_BDerived, outside of A: a module cannot use the one that it is in.
  function ModuleCode(space: string, all: seq<Declaration>): Written {
    if |all| == 0 then Success("")
    else
      var known := NamesWhere(all, (d: Declaration) => Has(d.notes, "json"));
      var enumerations := NamesWhere(all, (d: Declaration) => Has(d.notes, "json") && IsEnumeration(d));
      var _ :- Checked(space != "", all[0].line, "datatypes with notes have to be in a module");
      var codes :- Each(all, (d: Declaration) => CodeOf(d, known, enumerations));
      Success(
        Line("module " + Text.Replace(space, ".", "_") + "Derived {")
        + Line("  import opened Std.Wrappers") + Line("  import opened " + space) + Imports(all[0].imports)
        + Line("  import S = Plus.Schema")
        + (if exists d <- all :: Has(d.notes, "table") then Line("  import T = Plus.Tables") else "")
        + "\n" + Text.Join(codes, "\n") + Line("}"))
  }

  function Spaces(all: seq<Declaration>): seq<string> { Distinct(Mapped(all, (d: Declaration) => d.space)) }

  function InSpace(all: seq<Declaration>, space: string): seq<Declaration> {
    if |all| == 0 then [] else (if all[0].space == space then [all[0]] else []) + InSpace(all[1..], space)
  }

  function FileCode(file: string, all: seq<Declaration>): Written {
    var modules :- Each(Spaces(all), (space: string) => ModuleCode(space, InSpace(all, space)));
    Success(Line("// Written by derive, from the datatypes in " + file + ". Change those, and run it again.") + Text.Join(modules, "\n"))
  }
}
