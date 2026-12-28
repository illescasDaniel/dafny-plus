module DeriveTests {
  import opened Std.Wrappers
  import Source = DeriveSource
  import Code = DeriveCode
  import Plus.Text

  method Derived(datatypes: string) returns (r: Result<string, Source.Error>) {
    var all :- Source.Read("module M {\n" + datatypes + "\n}\n");
    return Code.FileCode("M.dfy", all);
  }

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
    Refuses("datatype {:json} N = A(x: nat) | B", 2, "one has fields");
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
    Refuses("datatype {:Json} N = N(a: nat)", 2, "does nothing here");
    Refuses("datatype N = N({:between 1, 5} a: nat)", 2, "does nothing here");
    Refuses("codatatype {:json} N = N(a: nat)", 2, "does nothing here");
    Refuses("class {:table \"ns\"} N {}", 2, "does nothing here");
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
    Writes("datatype {:table \"ns\"} N = N(userID: int, HTTPServer: int, tokenHash: int, x_y: int := f(1, 2), z: int)",
      ["\"user_id\"", "\"http_server\"", "\"token_hash\"", "\"x_y\"", "\"z\""]);
    Writes("datatype {:json} N = N({:most 2} g: seq<seq<nat>>, {:about \"one\" // why\n} h: nat)",
      ["S.ListOf(S.ListOf(S.Nats()), Option.Some(2))", "x.h, \"one\")"]);
    Writes("import opened Other\n import opened O = Else.Where\n import opened Plus.Text\n import Quiet\n datatype {:json} N = N(p: Place)",
      ["  import opened Other\n  import opened O = Else.Where\n  import S", "requires S.Correct(PlaceSchema())"]);
    Writes("datatype {:json} {:table \"ns\"} N = N({:between 1, 9} a: Positive, b: Option<Positive>)",
      ["S.Positives(9)", "S.Positives(S.MostId)", "T.Nullable(T.Positives())"]);
    Writes("module In { datatype {:json} N = N(p: nat) }", ["module M_InDerived {\n", "  import opened M.In\n"]);
  }
}
