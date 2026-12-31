// Pages in Dafny: what lemmata.toml says about them, which files they need, and the rewriting of their script. scripts/page-live.sh compares
// what programs do in a browser and in .NET.
module ToolPagesTests {
  import opened Std.Wrappers
  import Project = ToolProject
  import opened Plus.Buffers
  import Script = ToolScript
  import Standard = ToolStandard
  import Plus.Text

  method {:test} ReadsPages() {
    var r := Project.ReadManifest("[package]\nname = \"notes\"\npreferredTarget = \"js\"\n[page]\nview = \"My.Notes.App\"\ntitle = \"N\"\nlanguage = \"pt-BR\"\nfiles = \"public\"\n");
    expect r == Success(Project.Manifest(name := "notes", target := "js", view := Project.View("My.Notes.App", "N", "pt-BR", "public"))), r;
    expect Project.IsOnlyPage(r.value) && !Project.IsOnlyPage(r.value.(target := "cs")) && !Project.IsOnlyPage(Project.Manifest(target := "js"));
    var wrong := [("view = \"App\"", "view has to be a function with its module"), ("view = \"A.b c\"", "view has to be"), ("view = \"A..b\"", "view has to be"),
                  ("title = \"T\"", "[page] has to say `view`"), ("view = \"A.B\"\nlanguage = \"\\\"\"", "language has to be"), ("view = \"A.B\"\nfiles = \"../x\"", "in this project"),
                  ("view = \"A.B\"\n[embed]\nfolder = \"web\"", "cannot be an [embed] folder"), ("vew = \"A.B\"", "there is no vew in [page]")];
    for i := 0 to |wrong| {
      var r := Project.ReadManifest("[page]\n" + wrong[i].0 + "\n");
      expect r.Failure? && Text.Contains(r.error, wrong[i].1), wrong[i].0;
    }
  }

  // JavaScript of a project stays as it is, in a scope of its own, and cannot end the script of the page.
  method {:test} KeepsScripts() {
    var r := Script.AsItIs("const root = 1\nscripts.f = () => '</script><!--' + root");
    expect r == "(() => {\"use strict\";\nconst root = 1\nscripts.f = () => '<\\/script><!\\x2d-' + root\n})();\n", r;
  }

  method {:test} WritesPages() {
    expect Text.Contains(Project.PageStart("My.Notes.App"), "import Module = My.Notes\n") && Text.Contains(Project.PageStart("My.Notes.App"), "Start(Module.App)");
    var html := Project.IndexHtml(Project.View("A.B", "a < b & c"), "name", "x = 1;");
    expect Text.Contains(html, "<title>a &lt; b &amp; c</title>") && Text.Contains(html, "x = 1;") && Text.Contains(html, "lang=\"en\""), html;
    expect Text.Contains(Project.IndexHtml(Project.View("A.B"), "name", ""), "<title>name</title>");
  }

  // As Dafny 4.11 writes its library.
  const Library := "// the_program\n\n\nmodule Std.A {\n  import opened B.C\n\n  import Q = D\n}\n\nabstract module Std.B.C {\n  module Inner {\n  }\n}\n\n@Options(\"x\")\n"
    + "module {:disableNonlinearArithmetic} Std.D refines E {\n}\n\nmodule Std.E {\n}\n\nmodule Std.F {\n}\n"

  method {:test} TakesWhatIsUsed() decreases * {
    var one := Standard.For(Library, ["import opened Std.B.C.Inner"]);
    expect one == Some("abstract module Std.B.C {\n  module Inner {\n  }\n}\n"), one;
    var more := Standard.For(Library, ["module X { }", "import Std.A"]);
    expect more.Some? && Text.Contains(more.value, "Std.A {") && Text.Contains(more.value, "Std.B.C {") && Text.Contains(more.value, "Std.D refines")
      && Text.Contains(more.value, "Std.E {") && !Text.Contains(more.value, "Std.F"), more;
    var none := Standard.For(Library, ["module X { }"]);
    expect none == Some(""), none;
    // Then Dafny gets all of its library.
    var strange := Standard.For(Library, ["import Std.Concurrent"]);
    expect strange.None?;
    strange := Standard.For("replaceable module Std.A {\n}\n", []);
    expect strange.None?;
    strange := Standard.For("function F(): int { 1 }\n", []);
    expect strange.None?;
  }

  method {:test} TakesFilesForAPage() decreases * {
    var files := ["a", "b", "c", "d"];
    var texts := ["module App {\n  import opened Plus.Ui\n  function View(): int { 1 }\n}", "module {:options \"x\"} Plus.Ui {\n  import Html\n}", "module Plus.Html {\n}",
                  "module Other {\n  import App\n}"];
    var needed := Standard.FilesFor(files, texts, "App");
    expect needed == Some(["a", "b", "c"]), needed;
    needed := Standard.FilesFor(files, texts, "Nobody");
    expect needed == None;
  }

  method {:test} FindsWords() {
    var tokens := Script.Tokens("let a = \"x\\\"y\"; // no\nb /= 2; c = /[/\"]+/g.test(d); /* \" */ e = f / g;");
    expect tokens == ["let", "a", "=", "\"x\\\"y\"", ";", "b", "/", "=", "2", ";", "c", "=", "/[/\"]+/g", ".", "test", "(", "d", ")", ";", "e", "=", "f", "/", "g", ";"]
      || tokens == ["let", "a", "=", "\"x\\\"y\"", ";", "b", "/=", "2", ";", "c", "=", "/[/\"]+/g", ".", "test", "(", "d", ")", ";", "e", "=", "f", "/", "g", ";"], tokens;
  }

  // Nothing in a script ends the page's script, or begins a comment of HTML, and it says the same as before.
  method {:test} KeepsTextsInTexts() {
    var inner := "`a  ${ x ? `b  //c ${ {y: \"}\"}.y }` : '`' }  \\` d`";
    var tokens := Script.Tokens("t = " + inner + ";  u = 1;");
    expect tokens == ["t", "=", inner, ";", "u", "=", "1", ";"], tokens;
  }

  // Only what is the same each time is worked out once: `a` and `b` are not.
  method {:test} KeepsWhatChanges() {
    var body := Script.Tokens("return ((_0_a, _1_b) => function (_2_x) { return A$F(_0_a, _1_b); })(a, b);");
    var own := Script.Declared(["a", ",", "b"], body);
    expect multiset(own) == multiset(["a", "b", "_0_a", "_1_b", "_2_x"]), own;
    var same, once := Script.Constant(body, own, 0);
    expect same == body && once == [];
    same, once := Script.Constant(body, [], 0);   // also when it does not know who these are
    expect same == body && once == [];
    body := Script.Tokens("return A$F(1, \"b\", A$T.create_C(true));");
    same, once := Script.Constant(body, own, 7);
    expect once == ["$7"] && Text.Join(same, "") == "return($7??=A$F(1,\"b\",A$T.create_C(true)));", same;
  }

  method {:test} WritesForAPage() {
    var out := new Buffer<char>();
    var tokens := Script.Tokens("a = '</SCRIPT><!--'; b = `</script>`; c = /<\\/x<!--/; d = 1 < /x/.y; e = a < !--b;");
    Script.Write(tokens, out);
    var text := out.Contents();
    expect !Text.Contains(text, "</") && !Text.Contains(text, "<!--"), text;
    expect Text.StartsWith(text, "a='<\\/SCRIPT><!\\x2d-';b=`<\\/script>`;"), text;
  }

  // Comparisons of whole numbers are operators, and those that can be of characters stay as they are. What binds stronger around them keeps its call.
  // x, y and a are b, c and d there.
  method {:test} ComparesWithOperators() {
    var cases := [("(x).isEqualTo(y)", "(b)===(c)"), ("((x).f(a)[0]).isGreaterThan(y)", ">(c)"), ("(x).isLessThan(y)", ".isLessThan(c)"),
                  ("(x).isLessThan(new BigNumber(3))", "(b)<(3)"), ("!(x).isEqualTo(y)", ".isEqualTo(c)"), ("(x).isEqualTo(y).toString()", ".isEqualTo(c)"),
                  ("_dafny.areEqual(x, _dafny.Seq.of())", ".length"), ("_dafny.areEqual(x, y)", "(b,c)")];
    for i := 0 to |cases| {
      var code := "let A = (function() {\n  let $module = {};\n\n  $module.__default = class __default {\n    constructor () {\n      this._tname = \"A._default\";\n    }\n"
        + "    static Show(x, y, a) {\n      return " + cases[i].0 + ";\n    }\n  };\n  return $module;\n})(); // end of module A\n";
      var r := Script.Make(code, "", "const _dafny$areEqual = (a, b) => a === b;\n", "A$Show", true);
      expect r.Success? && Text.Contains(r.value, cases[i].1), (cases[i].0, r);
    }
  }

  // A type of the program can have a function with a name of the runtime. That one is called.
  method {:test} CallsTheProgramsOwnComparison() {
    var code := "let A = (function() {\n  let $module = {};\n\n  $module.__default = class __default {\n    constructor () {\n      this._tname = \"A._default\";\n    }\n"
      + "    static Show(x, y) {\n      return (x).isEqualTo(y) && (x).isGreaterThan(y);\n    }\n  };\n\n  $module.Money = class Money {\n    constructor(tag) {\n      this.$tag = tag;\n    }\n"
      + "    isEqualTo(other) {\n      let _this = this;\n      return true;\n    };\n  };\n  return $module;\n})(); // end of module A\n";
    var r := Script.Make(code, "", "", "A$Show", true);
    expect r.Success? && Text.Contains(r.value, "(a).isEqualTo(b)") && Text.Contains(r.value, "(a)>(b)"), r;
  }

  // Dafny writes _$$_default for a variable `default`, such as the one of Result.GetOr: it is no function of the program, and not the same each time.
  method {:test} TakesNamesOfJavaScript() {
    var code := "let A = (function() {\n  let $module = {};\n\n  $module.__default = class __default {\n    constructor () {\n      this._tname = \"A._default\";\n    }\n"
      + "    static Show(_$$_default) {\n      return A.__default.F(_$$_default, 1);\n    }\n    static F(x, y) {\n      return x;\n    }\n  };\n  return $module;\n})(); // end of module A\n";
    var r := Script.Make(code, "", "", "A$Show", true);
    expect r.Success? && !Text.Contains(r.value, "??="), r;
  }

  method {:test} SaysWhatIsMissing() {
    var code := "let A = (function() {\n  let $module = {};\n\n  $module.__default = class __default {\n    constructor () {\n      this._tname = \"A._default\";\n    }\n"
      + "    static Show() {\n      B.__default.F();\n      return;\n    }\n    static Unused() {\n      B.__default.G();\n      return;\n    }\n  };\n  return $module;\n})(); // end of module A\n"
      + "let B = (function() {\n  let $module = {};\n\n  return $module;\n})(); // end of module B\n";
    // B.F has no code in Dafny: a script has it, or the build stops.
    var there := Script.Make(code, "", "const B$F = () => 1;\n", "A$Show", true);
    expect there.Success? && Text.Contains(there.value, "A$Show") && !Text.Contains(there.value, "Unused"), there;
    var missing := Script.Make(code, "", "", "A$Show");
    expect missing.Failure? && Text.Contains(missing.error, "B.F") && !Text.Contains(missing.error, "B.G"), missing;
  }
}
