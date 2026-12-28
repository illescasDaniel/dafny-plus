module ToolLiteralsTests {
  import ToolLiterals
  import opened Plus.Text

  const Rune := "Dafny.Sequence<Dafny.Rune>.UnicodeFromString("

  method {:test} NamesTexts() {
    var r := ToolLiterals.WithFields("Print(" + Rune + "\"a \\\"b\\\"\")); Add(1, " + Rune + "\"\"));");
    expect StartsWith(r, "Print(Dafny.PlusTexts.L0); Add(1, Dafny.PlusTexts.L1);"), r;
    expect Contains(r, "Dafny.ISequence<Dafny.Rune> L0 = " + Rune + "\"a \\\"b\\\"\");\n"), r;
    expect Contains(r, "Dafny.ISequence<Dafny.Rune> L1 = " + Rune + "\"\");\n"), r;
  }

  // What only looks like a text of Dafny, inside a text, a character or a comment.
  method {:test} LeavesOtherTextAlone() {
    var text := Rune + "\"1\")";
    var codes := ["@\"" + "a\"\"b " + Rune + "\"\")\"", "// don't " + text + "\n", "/* \" " + text + " */",
                  "\"" + Rune + "\\\"1\\\")\"", Rune + "text)", Rune + "\"1\" + x)", Rune + "\"1", "\"", "/*", "/*/", "@\"", "@\"\"\"", "'"];
    for i := 0 to |codes| {
      var r := ToolLiterals.WithFields(codes[i]);
      expect StartsWith(r, codes[i] + "\nnamespace Dafny {"), codes[i];
    }
    var after := ToolLiterals.WithFields("Rune('\"') // it's\n" + text + "@\"\\\"" + text + "/**/" + text);
    expect StartsWith(after, "Rune('\"') // it's\nDafny.PlusTexts.L0@\"\\\"Dafny.PlusTexts.L1/**/Dafny.PlusTexts.L2\n"), after;
  }
}
