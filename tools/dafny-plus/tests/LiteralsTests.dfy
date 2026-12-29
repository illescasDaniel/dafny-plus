module ToolLiteralsTests {
  import ToolLiterals
  import ToolRuntime
  import opened Plus.Text

  const Rune := "Dafny.Sequence<Dafny.Rune>.UnicodeFromString("

  method {:test} NamesTexts() {
    var r := ToolLiterals.WithTexts("Print(" + Rune + "\"a \\\"b\\\"\")); Add(1, " + Rune + "\"\"));");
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
      var r := ToolLiterals.WithTexts(codes[i]);
      expect StartsWith(r, codes[i] + "\nnamespace Dafny {"), codes[i];
    }
    var after := ToolLiterals.WithTexts("Rune('\"') // it's\n" + text + "@\"\\\"" + text + "/**/" + text);
    expect StartsWith(after, "Rune('\"') // it's\nDafny.PlusTexts.L0@\"\\\"Dafny.PlusTexts.L1/**/Dafny.PlusTexts.L2\n"), after;
  }

  const Getter := " { get {\n      return "
  const End := ";\n    } }"

  method {:test} KeepsConstants() {
    // A value of several lines, with what looks like its end in a text.
    var value := "Sum(\n        1, \"" + End + "\")";
    var r := ToolLiterals.WithConstants("  public static Dafny.ISequence<int> Rows" + Getter + value + End + "\n  public static T @base" + Getter + "F()" + End);
    expect r == "  private static class _plus_Rows { internal static readonly Dafny.ISequence<int> Value = " + value + "; }\n"
             + "    public static Dafny.ISequence<int> Rows { get { return _plus_Rows.Value; } }\n"
             + "  private static class _plus_base { internal static readonly T Value = F(); }\n    public static T @base { get { return _plus_base.Value; } }", r;
    var same := ["public static int N" + Getter + "12" + End, "public static BigInteger N" + Getter + "new BigInteger(12)" + End,
                 "public static T X" + Getter + "Other.Y" + End, "public static T X" + Getter + "F()", "public static T X() {\n      return F();\n    }",
                 "public T X" + Getter + "F()" + End, "// public static T X" + Getter[..7], "public static ", ""];
    for i := 0 to |same| {
      r := ToolLiterals.WithConstants(same[i]);
      expect r == same[i], same[i];
    }
  }

  // Only the marks of Dafny, and not a line of a text.
  method {:test} LeavesOutMarksOfTests() {
    var text := "S(@\"a\n    [Xunit.Fact]\n\")";
    var r := ToolLiterals.WithoutTests("    [Xunit.Fact]\n    public static void F() { }\n" + text);
    expect r == "    \n    public static void F() { }\n" + text, r;
  }

  method {:test} SaysThatAConstantHalted() {
    var code := "      try {\n        action();\n      } catch (HaltException e) {\n        Console.WriteLine(e.Message);";
    var r := ToolLiterals.WithHalts(code);
    expect Contains(r, "        try { action(); }\n        catch (OutOfMemoryException) { Dafny.PlusMemory.Stop(); }\n        catch (TypeInitializationException e) {") && EndsWith(r, ToolLiterals.Memory) && Contains(r, "Throw();\n        }\n      } catch (HaltException e) {\n        Console.WriteLine(e.Message);"), r;
  }

  method {:test} CopiesPartsOnce() {
    var r := ToolLiterals.WithParts("x = Dafny.Helpers.SeqFromArray(_0_a).Take(n); y = Dafny.Helpers.SeqFromArray(f(a)).Take(n); z = Dafny.Helpers.SeqFromArray(a);");
    expect r == "x = _PlusSequences.Start(_0_a, n); y = Dafny.Helpers.SeqFromArray(f(a)).Take(n); z = Dafny.Helpers.SeqFromArray(a);", r;
  }

  method {:test} AsksForShortFunctions() {
    var short := "public static bool IsPlain(Dafny.Rune c) {\n      return (c) != (';');\n    }";
    var long := "public static bool F() {\n      return " + seq(200, _ => 'x') + ";\n    }";
    var r := ToolLiterals.WithShorts("  " + short + "\n  " + long + "\n  public static int G() {\n      var x = 1;\n      return x;\n    }");
    expect r == "  " + ToolLiterals.Inline + short + "\n  " + long + "\n  public static int G() {\n      var x = 1;\n      return x;\n    }", r;
  }

  // Only the runtime that is known is replaced.
  method {:test} LeavesOtherRuntimesAlone() {
    var r := ToolRuntime.WithSequences("namespace Dafny {\n" + ToolRuntime.Begins + "  }\n" + ToolRuntime.Ends + "  }\n}\n", "// new");
    expect r.None?;
    r := ToolRuntime.WithSequences("class C { }", "// new");
    expect r.None?;
  }
}
