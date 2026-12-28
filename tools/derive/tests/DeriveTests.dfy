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
    expect code.error.line == line, datatypes;
    expect Text.Contains(code.error.message, part), code.error.message;
  }

  method {:test} RefusesWhatItCannotDo() {
    Refuses("datatype {:json} N = N({:betwen 1, 2} id: nat)", 2, "{:betwen} means nothing");
    Refuses("datatype {:json} N = N(\n  a: nat,\n  {:time} b: string)", 4, "{:time} is for int");
    Refuses("datatype {:json} N = N({:time} {:time} b: int)", 2, "there twice");
    Refuses("datatype {:json} N<T> = N(id: T)", 2, "type parameters");
    Refuses("datatype {:json} N = A(x: nat) | B", 2, "several constructors");
    Refuses("datatype {:json} N = N({:between 1, 2} b: bool)", 2, "not for bool");
    Refuses("datatype {:json} N = N({:between 1} b: nat)", 2, "takes 2 arguments");
    Refuses("datatype {:json} N = N({:most 1} b: nat)", 2, "{:most} is for seq");
    Refuses("datatype {:json} N = N({:default None} b: Option<nat>)", 2, "always has a value");
    Refuses("datatype {:json} N = N(nat, int)", 2, "needs a name");
    Refuses("datatype {:json} N = N(m: map<string, int>)", 2, "{:schema ...}");
    Refuses("datatype {:json} N = N(a: nat, b: nat, c: nat, d: nat, e: nat, f: nat, g: nat, h: nat, i: nat, j: nat, k: nat)", 2, "has 11");
    Refuses("datatype {:json} N = N", 2, "has 0");
    Refuses("datatype {:json} N = N(id: nat", 3, "expected");
    Refuses("datatype {:table} N = N(m: int)", 2, "takes 1 argument");
    Refuses("datatype {:table \"ns\"} N = N(m: seq<int>)", 2, "{:stored ...}");
    Refuses("datatype {:table \"ns\"} N = N({:references A, Drop} m: int)", 2, "Refuse, Cascade or SetNull");
    Refuses("datatype {:table \"n\"} N = N(m: int)", 2, "both be called N");
  }

  method {:test} LeavesOthersAlone() {
    var none := Source.Read("module M { // datatype {:json} A = A(x: \"\n  datatype B = B(x: nat)\n  const s := \"datatype {:json} C = C(y: nat)\" }");
    expect none == Success([]);
  }
}
