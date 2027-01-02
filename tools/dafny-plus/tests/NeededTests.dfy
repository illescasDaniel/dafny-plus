module ToolNeededTests {
  import opened ToolNeeded

  method {:test} FindsImports() {
    var unit := UnitOf("a.dfy", "// import Not\nmodule {:options \"-x\"} Plus.A refines B.C {\n  import opened D\n  import E = F.G\n import H : I\n const x := \"import J\"\n  module K { } }");
    expect unit.modules == [["Plus", "A"], ["K"]];
    expect unit.wishes == [["B", "C"], ["D"], ["E"], ["F", "G"], ["H"], ["I"]], unit.wishes;
    expect !unit.isOpen;
    unit := UnitOf("a.dfy", "abstract module {:x} A { method M() { if a.b { } } }\nmodule B replaces C { }\nmethod {:main} Main() { var t := Plus.Text.Trim(a).b; }\nmodule D { const e := f.g }");
    expect unit == Unit("a.dfy", [["A"], ["B"], ["D"]], [["C"], ["Plus", "Text", "Trim"]], true), unit;
  }

  // Each with the modules that it is called after.
  method Units(all: seq<(string, string)>) returns (units: seq<Unit>) {
    units := [];
    for i := 0 to |all| {
      var unit := UnitOf(all[i].0, all[i].1);
      units := units + [unit];
    }
  }

  method {:test} FindsWhatIsNeeded() {
    var units := Units([
      ("text", "module Plus.Text { }"), ("json", "module Plus.Json { import Text }"), ("ui", "module Plus.Ui { import Plus.Json }"), ("part", "module Plus.Ui.Part { import Css }"),
      ("css", "module Css { }"), ("broken", "module Other { import }"), ("constants", "const Ten := 10 module Inside { import Hidden }"), ("hidden", "module Hidden { }"),
      ("nobody", "module Nobody { }")]);
    var asked := Units([("a", "module A { import Ui = Plus.Ui }"), ("b", "module B { }"), ("c", "module C { import opened Plus.Json }"), ("d", "module Plus { }"),
                        ("e", "module E { import Plus.Ui.Part }"), ("f", "module Plus.F { module Inside { } import Json }"), ("g", "method Main() { print Plus.Text.Trim(x); }")]);
    // No module can use what is outside of modules.
    var wanted := [["ui", "part", "json", "css", "text"], [], ["json", "text"], ["text", "json", "ui", "part", "css"],
                   ["ui", "part", "json", "css", "text"], ["json", "text"], ["constants", "hidden", "text"]];
    expect |asked| == |wanted|;
    for i := 0 to |asked| {
      var needed := Needed([asked[i]], units);
      var names := seq(|needed|, k requires 0 <= k < |needed| => needed[k].file);
      expect multiset(names) == multiset(wanted[i]), (asked[i].file, names);
    }
  }
  method {:test} FindsWhoNeedsIt() {
    var units := Units([
      ("text", "module Text { }"), ("words", "module Words { import opened Text }"), ("site", "module Site { import Words }"), ("tests", "module SiteTests { import Site }"),
      ("other", "module Other { import Css }"), ("css", "module Css { }"), ("main", "method Main() { Site.Show(Ten); }"), ("constants", "const Ten := 10"),
      ("trip", "module Trip { import Round }"), ("round", "module Round { import Trip }"), ("part", "module Site.Part { }")]);
    var wanted := [["words", "site", "tests", "main", "constants"], ["site", "tests", "main", "constants"], ["tests", "main", "constants"], [],
                   [], ["other"], ["constants"], ["main"], ["round"], ["trip"], ["site", "tests", "main", "constants"]];
    expect |units| == |wanted|;
    for i := 0 to |units| {
      var users := Users([units[i]], units[..i] + units[i + 1..]);
      var names := seq(|users|, k requires 0 <= k < |users| => users[k].file);
      expect multiset(names) == multiset(wanted[i]), (units[i].file, names);
    }
  }
}
