module TablesTests {
  import opened ToolTables
  import Plus.Text

  const Words := "\"a\", \"b\", \"c\", \"d\", \"e\", \"f\", \"g\", \"h\", \"i\", \"j\", \"k\", \"l\", \"m\", \"n\", \"o\", \"p\""

  method {:test} ListsThatAreMadeAgain() {
    var codes := [
      "module A {\n  predicate IsStop(s: string) {\n    s in [" + Words + "]\n  }\n}",
      "module A {\n  function Sounds(l: Language): seq<Sound> requires l in {English, French} {\n    match l case English => [Sound(1)] case French =>\n [Sound(" + Text.Replace(Words, ", ", "), Sound(") + ")] }\n  function G(): nat { 1 }\n}",
      "module A {\n  static opaque function F<T>(a: nat): map<string, int> { var x := 1;\n\n map[" + Text.Replace(Words, ",", " := -1,") + " := 2,] }\n}"];
    var found := [];
    for i := 0 to |codes| {
      var remarks := Made("/a/Words.dfy", codes[i]);
      found := found + remarks;
    }
    expect found == [Remark("/a/Words.dfy", 3, "IsStop", 16), Remark("/a/Words.dfy", 4, "Sounds", 16), Remark("/a/Words.dfy", 4, "F", 16)], found;
    expect Note(found[0]) == "note: Words.dfy:3: these 16 values are made again at each call of IsStop; a const is made once", Note(found[0]);
  }

  method {:test} ListsThatAreFine() {
    var list := "[" + Words + "]";
    var codes := [
      "const Stops := " + list, "function F(): seq<string> { [\"a\", \"b\", \"c\"] }",
      "function F(x: string): seq<string> { [x, " + Words + "] }", "function F(X: string): seq<string> { [X, " + Words + "] }",
      "function F(x: string): seq<string> { var X := x; [X, " + Words + "] }", "datatype D = D(Name: string) { function F(): seq<string> { [Name, " + Words + "] } }",
      "lemma L() { var x := " + list + "; }", "ghost function F(): seq<string> { " + list + " }", "ghost opaque predicate P(s: string) { s in " + list + " }",
      "method M() { var x := " + list + "; }", "function F(s: string): nat requires s in " + list + " ensures F(s) in {1, 2} { 1 }",
      "function F(s: string): bool { s in " + list + " } by method { return false; }", "function F(s: string): nat { assert s !in " + list + "; 1 }",
      "function F(): nat { 1 }\n const Stops := " + list];
    for i := 0 to |codes| {
      var remarks := Made("Words.dfy", "module A { " + codes[i] + " }");
      expect remarks == [], codes[i];
    }
  }
}
