module DeriveTests {
  import opened Std.Wrappers
  import Source = DeriveSource
  import Code = DeriveCode
  import Plus.Text

  method Derived(datatypes: string) returns (r: Result<string, Source.Error>) {
    var all :- Source.Read("module M {\n" + datatypes + "\n}\n");
    var others :- Source.Read("module Other {\n" + Elsewhere + "\n datatype {:json} Same = Same(a: Option<nat>)\n}\n"
      + "module Third { datatype {:json} Same = Same(b: Option<nat>) }");
    return Code.FileCode("M.dfy", all, others + others + all);
  }

  // In another file.
  const Elsewhere := "datatype {:json} Edits = Edits(name: Option<string>, due: Edit<int>, size: nat, tags: Option<seq<string>>)\n datatype {:json} Two = A(x: int) | B"

  method Refuses(datatypes: string, line: nat, part: string) {
    var code := Derived(datatypes);
    expect code.Failure?, "accepted: " + datatypes;
    expect code.error.line == line, datatypes + ": " + code.error.message;
    expect Text.Contains(code.error.message, part), code.error.message;
  }

  method Writes(datatypes: string, parts: seq<string>) {
    var code := Derived(datatypes);
    expect code.Success?, datatypes + ": " + code.error.message;
    for i := 0 to |parts| { expect Text.Contains(code.value, parts[i]), parts[i] + " is not in " + code.value; }
  }

  method Finds(text: string, names: seq<string>) {
    var all := Source.Read(text);
    expect all.Success?, text + ": " + all.error.message;
    var found := seq(|all.value|, i requires 0 <= i < |all.value| => all.value[i].space + "." + all.value[i].name);
    expect found == names, text;
  }

  method {:test} RefusesWhatItCannotDo() {
    Refuses("datatype {:json} N = N({:betwen 1, 2} id: nat)", 2, "{:betwen} means nothing");
    Refuses("datatype {:json} N = N(\n  a: nat,\n  {:time} b: string)", 4, "{:time} is for int");
    Refuses("datatype {:json} N = N({:time} {:time} b: int)", 2, "there twice");
    Refuses("datatype {:json} N<T> = N(id: T)", 2, "type parameters");
    Refuses("datatype {:json} N extends X = N(id: nat)", 2, "a trait");
    Refuses("datatype {:json} N = N({:between 1, 2} b: bool)", 2, "not for bool");
    Refuses("datatype {:json} N = N({:between 0, 9} b: Positive)", 2, "starts at 1");
    Refuses("datatype {:json} N = N({:between 1} b: nat)", 2, "takes 2 arguments");
    Refuses("datatype {:json} N = N({:most 1} b: nat)", 2, "{:most} is for seq");
    Refuses("datatype {:json} N = N({:default None} b: Option<nat>)", 2, "always has a value");
    Refuses("datatype {:json} N = N(nat, int)", 2, "needs a name");
    Refuses("datatype {:json} N = N(nameonly a: nat)", 2, "nameonly");
    Refuses("datatype {:json} N = N(ghost a: nat)", 2, "ghost");
    Refuses("datatype {:json} N = N(m: map<string, int>)", 2, "{:schema ...}");
    Refuses("datatype {:json} N = N(m: seq<uint8>)", 2, "no schema is known for uint8");
    Refuses("datatype {:json} N = N(a: nat, b: nat, c: nat, d: nat, e: nat, f: nat, g: nat, h: nat, i: nat, j: nat, k: nat)", 2, "has 11");
    Refuses("datatype {:json} N = N", 2, "has 0");
    Refuses("datatype {:json} N = N(id: nat", 3, "expected");
    Refuses("datatype {:json} N = N(\n  {:about \"x\" id: nat)\n", 3, "does not end");
    Refuses("datatype {:json} S = S(id: nat)", 2, "take another one");
  }

  method {:test} WritesCalls() {
    Writes("function {:call} Greet(name: string): Task<string> { Done(name) }\n function {:call} {:name \"stop\"} StopIt(): (t: Desktop.Task<()>)",
      ["  function Calls(): seq<D.Function> {\n    [D.Call(\"greet\", S.Strings(), S.Strings(), Greet),\n     D.Call(\"stop\", D.Nothing(), D.Nothing(), (_: ()) => StopIt())]\n  }\n}\n"]);
    Writes("import opened Other\n datatype {:json} N = N(id: nat)\n function {:call} F({:between 1, 5} a: nat, b: Option<N>): Task<seq<Two>>",
      ["  import opened OtherDerived\n", "function FInput(): S.Schema<(nat, Option<N>)>", "S.Required(\"a\", S.NatsBetween(1, 5), (x: (nat, Option<N>)) => x.0)",
       "lemma FInputIsCorrect()\n    ensures", "D.Call(\"f\", FInput(), S.ListOf(TwoSchema()), (x: (nat, Option<N>)) => F(x.0, x.1))"]);
    Writes("import opened Other\n import opened OtherDerived\n function {:call} F(a: Option<Two>): Task<nat>", ["import opened OtherDerived\n  import S", "S.OptionOf(TwoSchema())"]);
    Refuses("function {:call} F(a: nat): nat", 2, "answers with a Task");
    Refuses("function {:call} F<T>(a: nat): Task<nat>", 2, "type parameters");
    Refuses("function {:call} F({:name \"b\"} a: nat): Task<nat>", 2, "means nothing for the only parameter");
    Refuses("function {:call} {:json} F(a: nat): Task<nat>", 2, "means nothing for a function");
    Refuses("function {:call} F(a: nat, b: ()): Task<nat>", 2, "says nothing");
    Refuses("function {:call} Export(): Task<nat>", 2, "export cannot be the name");
    Refuses("function {:call} {:name \"then\"} F(): Task<nat>", 2, "then cannot be the name");
    Refuses("function {:call} Calls(): Task<nat>", 2, "is there already");
    Refuses("function {:call} Delete(): Task<nat>", 2, "delete cannot be the name of a function in JavaScript");
    Refuses("function {:call} {:name \"a-b\"} F(): Task<nat>", 2, "cannot be the name");
    Refuses("method {:call} F()", 2, "it is for a function");
    Refuses("function {:json} F(): nat", 2, "it is for a datatype");
  }

  // The same functions for a page in Dafny.
  method {:test} CallsFromAPage() {
    var all := Source.Read("module Calls {\n import opened Model\n import opened Plus.Desktop\n function {:call} Greet(_: string): Task<string>\n function {:call} {:name \"stop\"} StopIt(): (t: Desktop.Task<()>)\n"
      + " function {:call} Keep({:most 5} notes: seq<Note>, by: Option<int>): Task<Note>\n}\n");
    expect all.Success?, all;
    var model := Source.Read("module Model { datatype {:json} Note = Note(id: nat) }");
    expect model.Success?;
    var code := Code.PageCode("Calls.dfy", all.value, model.value);
    expect code.Success?, code;
    expect Text.StartsWith(code.value, "// Written by derive, from the functions in Calls.dfy, for the page. Change those, and run it again.\n"
      + "module CallsPage {\n  import opened Std.Wrappers\n  import opened Model\n  import opened ModelDerived\n  import S = Plus.Schema\n  import U = Plus.Ui\n\n"
      + "  function Greet(input: string): U.Task<string> {\n    U.Call(\"greet\", S.Strings(), input, S.Strings())\n  }\n\n"
      + "  function StopIt(): U.Task<()> {\n    U.Call(\"stop\", U.NoValue(), (), U.NoValue())\n  }\n\n"
      + "  function Keep(notes: seq<Note>, by: Option<int>): U.Task<Note> {\n    U.Call(\"keep\", KeepInput(), (notes, by), NoteSchema())\n  }\n\n"), code.value;
  }

  method {:test} PagesGetNothingOfTheProgram() {
    var none := Source.Read("module M { datatype {:json} N = N(id: nat) }");
    expect none.Success? && Code.PageCode("M.dfy", none.value) == Success("");
    // S and U are names in what is written.
    var taken := Source.Read("module M {\n import U = Plus.Ui\n function {:call} F(S: nat, U: nat): Task<nat>\n}");
    expect taken.Success?;
    var refused := Code.PageCode("Calls.dfy", taken.value, []);
    expect refused.Failure? && refused.error.line == 3 && Text.Contains(refused.error.message, "take another name"), refused;
    var both := Source.Read("module M {\n datatype {:json} N = N(id: nat)\n function {:call} F(n: N): Task<nat>\n}");
    expect both.Success?;
    var code := Code.PageCode("M.dfy", both.value);
    expect code.Failure? && code.error.line == 2 && Text.Contains(code.error.message, "a module of its own"), code;
  }

  method {:test} RefusesTablesThatNoDatabaseTakes() {
    Refuses("datatype {:table} N = N(m: int)", 2, "takes 1 argument");
    Refuses("datatype {:table \"ns\"} N = N(m: seq<int>)", 2, "{:stored ...}");
    Refuses("datatype {:table \"ns\"} N = N({:references A, Drop} m: int)", 2, "Refuse, Cascade or SetNull");
    Refuses("datatype {:table \"ns\"} N = N({:references A, SetNull} m: int)", 2, "SetNull is for an Option");
    Refuses("datatype {:table \"n\"} N = N(m: int)", 2, "both be called N");
    Refuses("datatype {:table \"ns\"} N = N({:column \"c\"} a: int, {:column \"c\"} b: int)", 2, "twice");
    Refuses("datatype {:table \"ns\"} N = N(a_b: int, aB: int)", 2, "twice");
    Refuses("datatype {:table \"ns\"} N = N({:generated} a: nat, {:key} b: int)", 2, "whole key");
    Refuses("datatype {:json} {:table \"ns\"} N = A | B", 2, "a table is for rows");
  }

  method {:test} RefusesConstructors() {
    Refuses("datatype {:json} N = A(type: nat) | B", 2, "has the name \"type\"");
    Refuses("datatype {:json} {:tag \"kind\"} N = A({:name \"kind\"} x: nat) | B", 2, "has the name \"kind\"");
    Refuses("datatype {:json} {:tag \"kind\"} N = A | B", 2, "{:tag} is for");
    Refuses("datatype {:json} {:tag \"kind\"} N = N(a: nat)", 2, "{:tag} is for");
    Refuses("datatype {:json} N = {:between 1, 2} A(x: nat) | B", 2, "means nothing for a constructor");
    Refuses("datatype {:json} N = A(x: nat, {:key} y: nat) | B", 2, "N has no {:table}");
    Refuses("datatype {:json} {:table \"ns\"} N = A(x: nat) | B", 2, "a table is for rows");
    Refuses("datatype {:json} N = {:name \"b\"} A(x: nat) | B", 2, "the same name in JSON");
    Refuses("datatype {:json} N = N(p: Option<P>)\n datatype {:json} P = A(all: seq<N>) | B", 2, "N contains itself");
  }

  method {:test} RefusesNamesThatDoNotFit() {
    Refuses("datatype {:json} {:table \"ns\"} N = N(id: int, schema: string)", 2, "NSchema, which is there already");
    Refuses("datatype {:table \"ns\"} N = N(id: int)\n datatype {:table \"ms\"} NRow = NRow(id: int)", 3, "NId, which is there already");
    Refuses("datatype {:table \"ns\"} N = N(done?: bool)", 2, "cannot be the name of a column");
    Refuses("datatype {:json} N = N(_0: bool)", 2, "begins with a letter");
    Refuses("datatype {:json} Option = Option(a: bool)", 2, "take another one");
    Refuses("datatype {:json} N = Ab | ab", 2, "the same name in JSON");
    Writes("datatype {:json} {:table \"ns\"} N = N(id: int, {:column \"done\"} done?: bool)", ["\"done\"", "\"done?\""]);
  }

  method {:test} RefusesChanges() {
    var row := "(name: string, due: Option<int>, size: nat)";
    Refuses("datatype {:json} {:changes \"Edits\"} N = N" + row, 2, "is for a datatype with {:table}");
    Refuses("datatype {:table \"ns\"} {:changes} N = N" + row, 2, "takes the name of a datatype");
    Refuses("datatype {:table \"ns\"} {:changes Edits} N = N" + row, 2, "takes names in quotes");
    Refuses("datatype {:table \"ns\"} {:changes \"Edit\"} N = N" + row, 2, "there is no datatype Edit");
    Refuses("datatype {:table \"ns\"} {:changes \"Edits\"} N = N" + row, 2, "Edits.tags has no field with this name in N");
    Refuses("datatype {:table \"ns\"} {:changes \"Same\"} N = N" + row, 2, "there are several datatypes Same: Other.Same, Third.Same. Say which one with its module, as in {:changes \"Other.Same\"}");
    Refuses("datatype {:table \"ns\"} {:changes \"Edits\", \"tag\"} N = N" + row, 2, "Edits has no field tag");
    Refuses("datatype {:table \"ns\"} {:changes \"Two\"} N = N" + row, 2, "one constructor");
    Refuses("datatype {:table \"ns\"} {:changes \"Edits\", \"tags\"} N = N(name: string, due: int, size: nat)", 2, "due can be cleared");
    Refuses("datatype {:table \"ns\"} {:changes \"Edits\", \"tags\"} N = N(name: string, due: Option<int>, {:generated} size: nat)", 2, "a {:generated} column");
    Refuses("datatype {:table \"ns\"} {:changes \"Edits\", \"tags\"} N = N(name: string, due: Option<int>, size: nat, changes: int)", 2, "both be called NChanges");
  }

  // A note that does nothing would be believed.
  method {:test} RefusesNotesWithoutEffect() {
    Refuses("datatype {:json} N = N({:key} a: nat)", 2, "N has no {:table}");
    Refuses("datatype {:table \"ns\"} N = N({:between 1, 5} a: nat)", 2, "N has no {:json}");
    Refuses("datatype {:table \"ns\"} N = {:name \"x\"} N(a: nat)", 2, "means nothing for the constructor");
    Refuses("datatype {:json} N = N({:time} {:between 1, 5} a: int)", 2, "do not go together");
    Refuses("datatype {:json} N = N({:schema X()} {:between 1, 5} a: int)", 2, "do not go together");
    Refuses("datatype {:json} N = N({:schema X()} {:most 5} a: seq<int>)", 2, "do not go together");
    Refuses("datatype {:json} N = N({:time} {:decimals 5} a: int)", 2, "do not go together");
    Refuses("datatype {:table \"ns\"} N = N({:generated} {:key} a: nat)", 2, "do not go together");
    Refuses("datatype {:table \"ns\"} N = N({:unique false} a: nat)", 2, "takes no argument");
    Refuses("datatype {:json \"x\"} N = N(a: nat)", 2, "takes no argument");
    Refuses("datatype {:json} N = N(a: nat, {:name \"a\"} b: nat)", 2, "two fields of N have the same name in JSON");
    Refuses("datatype {:json} N = A | B({:name \"x\"} a: nat, x: nat)", 2, "two fields of B have the same name in JSON");
    Refuses("datatype {:Json} N = N(a: nat)", 2, "does nothing here");
    Refuses("datatype N = N({:between 1, 5} a: nat)", 2, "does nothing here");
    Refuses("codatatype {:json} N = N(a: nat)", 2, "does nothing here");
    Refuses("class {:table \"ns\"} N {}", 2, "does nothing here");
  }

  // Its own module goes first, then those that it opens. Reading the same file twice does not count.
  method {:test} FindsTheDatatypeThatIsMeant() {
    var row := " datatype {:table \"ns\"} {:changes \"Same\"} N = N(a: nat, b: nat, c: nat)";
    Writes("import opened X = Third\n" + row, ["x.b.Some?"]);
    Writes("import opened Other\n" + row, ["x.a.Some?"]);
    Writes("import opened Other\n datatype {:json} Same = Same(c: Option<nat>)\n" + row, ["x.c.Some?"]);
    Writes("datatype {:table \"ns\"} {:changes \"Third.Same\"} N = N(a: nat, b: nat)", ["NChanges(x: Third.Same)", "x.b.Some?"]);
    Writes("import opened Plus.Json\n datatype {:json} N = A({:schema S.Anything()} x: Json) | B", ["  import opened Plus.Json\n"]);
    Writes("import Places\n datatype {:json} N = A({:schema X()} x: Places.Edit) | B", ["(a: Places.Edit) => N.A(a)"]);
  }

  method {:test} FindsDatatypes() {
    Finds("module M { // datatype {:json} A = A(x: \"\n  datatype B = B(x: nat)\n  const s := \"datatype {:json} C = C(y: nat)\" }", []);
    Finds("module M { /* /* datatype {:json} A = A(x: nat) */ \" */ const c, d, e' := '\"', '\\'', 1\n datatype {:json} B = | B(x': nat) }", ["M.B"]);
    Finds("module M { const s := @\"a\"\"b\\\"\n datatype {:json} B = B(x: nat) }", ["M.B"]);
    Finds("module A { module B.C { datatype {:json} D = D(x: nat) { predicate P() { true } } } datatype {:json} E = E(x: nat) }"
      + " abstract module F { datatype {:json} G = G(x: nat) } module H refines F { datatype {:json} I = I(x: nat) }",
      ["A.B.C.D", "A.E", "F.G", "H.I"]);
    Finds("module M { method {:axiom} {:extern \"a\", \"b\"} F() ensures forall x: int {:trigger x} :: true }", []);
  }

  method {:test} WritesWhatTheNotesSay() {
    Writes("datatype {:json} Items = Items(Items: seq<int>, n: nat)", ["(a0, a1) => Items.Items(a0, a1)"]);
    Writes("datatype {:table \"ns\"} N = N(userID: int, HTTPServer: int, tokenHash: int, x_y: int := f(1, 2), z: int)",
      ["\"user_id\"", "\"http_server\"", "\"token_hash\"", "\"x_y\"", "\"z\""]);
    Writes("datatype {:json} N = N({:most 2} g: seq<seq<nat>>, {:about \"one\" // why\n} h: nat)",
      ["S.ListOf(S.ListOf(S.Nats()), Option.Some(2))", "x.h, \"one\")"]);
    Writes("import opened Other\n import opened O = Else.Where\n import opened Plus.Text\n import Quiet\n datatype {:json} N = N(p: Place)",
      ["  import opened Other\n  import opened O = Else.Where\n  import S", "requires S.Correct(PlaceSchema())"]);
    Writes("datatype {:json} {:table \"ns\"} N = N({:between 1, 9} a: Positive, b: Option<Positive>)",
      ["S.Positives(9)", "S.Positives(S.MostId)", "T.Nullable(T.Positives())"]);
    Writes("datatype {:json} N = {:about \"why\"} A(x: nat, y: Option<Positive>, z: X.Edit<int>) | {:name \"b2\"} B | C(x: nat)",
      ["S.JustName(\"b2\", N.B, (x: N) => x.B?, \"\")", "(a: (nat, (Option<S.Positive>, S.Edit<int>))) => N.A(a.0, a.1.0, a.1.1)",
       "Option.Some((x.x, (x.y, x.z))) else Option.None, \"why\")", "(a: nat) => N.C(a)", "S.Union(\"N\", \"type\", NCases)",
       "case A(_, _, _) => 0\n    case B => 1", "ensures S.IsCase(N_B(), \"type\", \"b2\", N__Number, 1)", "NCases, [\"a\", \"b2\", \"c\"], N__Number)"]);
    Writes("datatype {:table \"ns\"} {:changes \"O.Edits\", \"tags\"} NRow = NRow(name: string, due: Option<int>, size: Option<nat>)",
      ["function NChanges(x: O.Edits)", "ensures x.name.Some? ==> NName.To(x.name.value) in all", "x.due.SetTo? then [NDue.To(Option.Some(x.due.value))]",
       "[NSize.To(Option.Some(x.size))]", "// Not tags"]);
    Writes("datatype {:json} N = A(p: P) | B\n datatype {:json} P = P(q: Place)\n datatype {:json} Q = Q(n: Option<N>)",
      ["lemma QSchemaIsCorrect()\n    requires S.Correct(PlaceSchema())"]);
    Writes("datatype {:json} N = N({:schema NSchema2()} n: seq<N>)", ["S.Required(\"n\", NSchema2()"]);
    Writes("datatype {:table \"ns\"} {:changes \"Edits\", \"name\", \"due\", \"size\", \"tags\"} N = N(name: string)", ["  {\n    []\n  }"]);
    Writes("module In { datatype {:json} N = N(p: nat) }", ["module M_InDerived {\n", "  import opened M.In\n"]);
  }
}
