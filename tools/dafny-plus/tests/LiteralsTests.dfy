module ToolLiteralsTests {
  import ToolLiterals
  import opened Plus.Text

  const Rune := "Dafny.Sequence<Dafny.Rune>.UnicodeFromString("

  method {:test} NamesTextsAndNumbers() {
    var r := ToolLiterals.WithFields("Print(" + Rune + "\"a \\\"b\\\"\")); Add(BigInteger.Parse(\"4294967296\"), " + Rune + "\"\"));");
    expect StartsWith(r, "Print(Dafny.PlusTexts.L0); Add(Dafny.PlusNumbers.L0, Dafny.PlusTexts.L1);"), r;
    expect Contains(r, "Dafny.ISequence<Dafny.Rune> L0 = " + Rune + "\"a \\\"b\\\"\");\n"), r;
    expect Contains(r, "Dafny.ISequence<Dafny.Rune> L1 = " + Rune + "\"\");\n"), r;
    expect Contains(r, "System.Numerics.BigInteger L0 = BigInteger.Parse(\"4294967296\");\n"), r;
  }

  // What only looks like a literal, inside a text, a character or a comment.
  method {:test} LeavesOtherTextAlone() {
    var number := "BigInteger.Parse(\"1\")";
    var codes := [Rune + "@\"" + "a\"\"b " + "BigInteger.Parse(\"\")\")", "// don't " + number + "\n", "/* \" " + number + " */",
                  "\"BigInteger.Parse(\\\"1\\\")\"", "BigInteger.Parse(text)", "BigInteger.Parse(\"1\" + x)", "BigInteger.Parse(\"1", "\"", "/*", "/*/", "@\"", "@\"\"\"", "'"];
    for i := 0 to |codes| {
      var r := ToolLiterals.WithFields(codes[i]);
      expect StartsWith(r, codes[i] + "\nnamespace Dafny {"), codes[i];
    }
    var after := ToolLiterals.WithFields("Rune('\"') // it's\n" + number + "@\"\\\"" + number + "/**/" + number);
    expect StartsWith(after, "Rune('\"') // it's\nDafny.PlusNumbers.L0@\"\\\"Dafny.PlusNumbers.L1/**/Dafny.PlusNumbers.L2\n"), after;
  }
}
