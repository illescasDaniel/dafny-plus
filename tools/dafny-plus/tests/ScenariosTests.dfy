// The methods that derive writes for {:scenario}.
module ScenariosTests {
  import opened Std.Wrappers
  import Source = DeriveSource
  import Scenarios = DeriveScenarios
  import Code = DeriveCode
  import Plus.Files
  import Plus.Path
  import Plus.Text
  import Commands = ToolCommands
  import Derive
  import Folders = ToolFolders

  const Here := "method {:site} Open() returns (site: Site) decreases * { site := Nowhere(\"\"); }\n"

  method Derived(text: string, elsewhere: string) returns (r: Result<string, Source.Error>) {
    var all :- Source.Read(text);
    var others :- Source.Read(elsewhere);
    r := Scenarios.FileCode(all, Code.Chosen(all + others, Scenarios.IsSite));
  }

  method Refuses(text: string, line: nat, part: string, elsewhere: string := "") {
    var code := Derived("module M {\n" + text + "\n}", elsewhere);
    expect code.Failure?, "accepted: " + text;
    expect code.error.line == line && Text.Contains(code.error.message, part), code.error;
  }

  method Writes(text: string, parts: seq<string>, elsewhere: string := "") {
    var code := Derived(text, elsewhere);
    expect code.Success?, text + ": " + code.error.message;
    for i := 0 to |parts| { expect Text.Contains(code.value, parts[i]), parts[i] + " is not in " + code.value; }
  }

  method {:test} OneMethodForEachScenario() {
    Writes("module M {\n import opened Plus.Test\n import Plus.Sqlite\n" + Here
        + " function {:scenario} A(): Scenario { Scenario(\"{:cases []}\") }\n function {:scenario} B(): Test.Scenario { A() }\n}",
      ["module MScenarios {\n  import opened M\n  import opened Plus.Test\n  import Plus.Sqlite\n  import Testing = Plus.TestRun\n",
       "  method {" + ":test} A()\n    decreases *\n", "    var site := M.Open();\n    var ok := Testing.Holds(site, M.A());\n    expect ok, \"see above\";\n",
       "  method {" + ":test} B()\n"]);
    // Pages have others to try them.
    Writes("module M {\n import opened Plus.PageTest\n" + Here + "function {:scenario} {:cases [1]} A(n: nat): Scenario\n}",
      ["  import Testing = Plus.PageTestRun\n  import Report = Plus.TestReport\n", "Testing.Holds(site, M.A(n), "]);
    Writes("module M {\n import opened Test = Plus.PageTest\n" + Here + "function {:scenario} A(): Scenario\n}", ["  import Testing = Plus.PageTestRun\n"]);
    // Only what is called so, and not what ends in it.
    Writes("module M {\n import opened Plus.Test\n import MyPageTest\n" + Here + "function {:scenario} A(): Scenario\n}", ["  import Testing = Plus.TestRun\n"]);
    // Nothing for a file without them.
    var nothing := Derived("module M { function A(): nat { 1 } }", "");
    expect nothing == Success("");
  }

  method {:test} CasesOfAnyNumberOfValues() {
    Writes("module M {\n" + Here + "function {:scenario} {:cases [\"a\", \"\"]} One(text: string): Scenario\n"
        + "function {:scenario} {:cases [(\"a,(\", 1), (@\"{\"\"x\"\":[\", 2) /* ( */, // ]\n (\"\", 3)]} Two(text: string, n: nat): Scenario\n"
        + "function {:scenario} {:cases Lists.Many(3)} Many(a: int, b: bool, c: seq<Other<nat>>, d: string): Scenario\n}",
      ["var all: seq<string> := [\"a\", \"\"];", "var text := all[i];", "M.One(text), if i < |texts| then texts[i] else \"\");",
       "var all: seq<(string, nat)> := ", "var (text, n) := all[i];", "M.Two(text, n)", "\"(@\\\"{\\\"\\\"x\\\"\\\":[\\\", 2)\"",
       "var all: seq<(int, bool, seq<Other<nat>>, string)> := Lists.Many(3);",
       "Report.Case(i, [Report.OfInt(a), Report.OfBool(b), \"...\", Report.OfText(d)])",
       "expect |all| > 0, \"there are no cases\";", "expect failed == 0, Report.Summary(failed, |all|);"]);
  }

  // The one of its own module, or the only one of the tests.
  method {:test} FindsTheSite() {
    var there := "module Sites {\n" + Here + "}";
    var scenario := "function {:scenario} A(): Scenario { x }";
    Writes("module M {\n" + scenario + "}", ["  import Sites\n", "var site := Sites.Open();"], there);
    Writes("module M {\n import opened Sites\n" + scenario + "}", ["  import opened Sites\n", "var site := Sites.Open();"], there);
    Writes("module M {\n" + Here + scenario + "}", ["var site := M.Open();"], there);
    // The module of the methods is next to that of the scenarios, where the names of its imports mean the same.
    Writes("module A.M {\n" + scenario + "}", ["module A.MScenarios {\n  import opened M\n  import Sites\n", "var site := Sites.Open();"], "module A.Sites {\n" + Here + "}");
  }

  method {:test} SaysWhatIsMissing() {
    var scenario := "function {:scenario} A(): Scenario";
    Refuses(scenario, 2, "write method {:site} Open()");
    Refuses(scenario, 2, "several methods with {:site}", "module X {" + Here + "} module Y {" + Here + "}");
    Refuses(Here + "function {:scenario} A(n: nat, s: string): Scenario", 3, "has parameters and no cases: write {:cases [(..., ...), ...]}");
    Refuses(Here + "function {:scenario} {:cases [1]} A(): Scenario", 3, "has cases and no parameters");
    Refuses(Here + "function {:scenario}\n {:cases []} A(n: nat): Scenario", 4, "nothing would be tried");
    Refuses(Here + "function {:scenario}\n {:cases 1, 2} A(n: nat): Scenario", 4, "{:cases} has one list");
    Refuses(Here + "function {:scenario} {:cases [1]} A(site: nat): Scenario", 3, "call no parameter");
    Refuses(Here + "function {:scenario} A(): seq<Scenario>", 3, "returns a Scenario");
    Refuses(Here + "function {:scenario} {:case [1]} A(n: nat): Scenario", 3, "{:case}");
    Refuses(Here + "function {:scenario} {:cases [((1, 2), 3)]} A(pair: (int, int), n: int): Scenario", 3, "does not read tuples");
    Refuses("method {:scenario} A()", 2, "does nothing here");
    Refuses("function {:cases [1]} A(n: nat): nat", 2, "does nothing here");
  }

  // The site can be in a folder around that of the scenario, but not outside of the project.
  method {:test} FindsTheSiteInFoldersAround()
    decreases *
  {
    var work := Commands.Temporary();
    expect work.Success?;
    var inner := Path.JoinAll([work.value, "project", "tests", "more"]);
    var made := Files.CreateDirectory(inner);
    expect made.Success?;
    var outside := Files.WriteText(Path.Join(work.value, "Site.dfy"), "module Outside {\n" + Here + "}\n");
    var toml := Files.WriteText(Path.JoinAll([work.value, "project", "lemmata.toml"]), "[package]\nname = \"a\"\nversion = \"1.0.0\"\n");
    expect outside.Success? && toml.Success?;
    var none := Derive.SitesNear(Path.Join(inner, "A.dfy"));
    expect none == Success([]), none;
    var site := Files.WriteText(Path.JoinAll([work.value, "project", "tests", "Site.dfy"]), "module Sites {\n" + Here + "}\n");
    expect site.Success?;
    var one := Derive.SitesNear(Path.Join(inner, "A.dfy"));
    expect one.Success? && |one.value| == 1 && one.value[0].space == "Sites", one;
    Folders.Remove(work.value);
  }
}
