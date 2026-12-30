// The {:test} methods that try the scenarios of a file: see Plus.Test and Plus.PageTest, and Plus.TestRun and
// Plus.PageTestRun for what they call.
module DeriveScenarios {
  import opened Std.Wrappers
  import opened DeriveSource
  import opened DeriveCode
  import Plus.Text

  predicate IsScenario(d: Declaration) { Has(d.notes, "scenario") }
  predicate IsSite(d: Declaration) { Has(d.notes, "site") }
  // For the tests, not for the program.
  predicate IsForTests(d: Declaration) { IsScenario(d) || IsSite(d) }

  // The list in {:cases list}, and its parts when they are written there.
  datatype Cases = NoCases | Cases(list: string, items: Option<seq<string>>)

  // The method that opens the site: the one in this module, or the only one.
  function SiteFor(d: Declaration, sites: seq<Declaration>): Result<Declaration, Error> {
    var mine := Chosen(sites, (s: Declaration) => s.space == d.space);
    var found := if mine == [] then sites else mine;
    if |found| == 1 then Success(found[0])
    else if |found| == 0 then
      Failure(Error(d.line, d.name + " needs to know where it is tried: write method {:site} Open() returns (site: Site), here or in another file of the tests"))
    else Failure(Error(d.line, "there are several methods with {:site}, and it is not said which one is for " + d.name + ": give each module its own, or all of them one"))
  }

  // The names of the scenarios are those of the methods as well, so they are called with the name of their module.
  function Theirs(d: Declaration): string { ShortName(d.space) + "." + d.name }

  // The values of a case, for people.
  function Shown(fields: seq<Field>): string {
    "Report.Case(i, [" + Text.Join(Mapped(fields, (f: Field) =>
      var part := f.name;
      match ShortName(f.kind.name)
      case "string" => "Report.OfText(" + part + ")"
      case "int" => "Report.OfInt(" + part + ")"
      case "nat" => "Report.OfInt(" + part + ")"
      case "bool" => "Report.OfBool(" + part + ")"
      case _ => "\"...\""), ", ") + "])"
  }

  // What Dafny itself reads there.
  const OfDafny := ["timeLimit", "timeLimitMultiplier", "rlimit", "resource_limit", "isolate_assertions", "split_here", "fuel", "opaque", "verify", "tailrecursion"]

  function Without(notes: seq<Note>, names: seq<string>): seq<Note> {
    if |notes| == 0 then [] else (if notes[0].name in names then [] else [notes[0]]) + Without(notes[1..], names)
  }

  function MethodCode(d: Declaration, site: Declaration, cases: Cases): Written {
    var fields := Parameters(d);
    var _ :- Known(Without(d.notes, OfDafny), ["scenario", "cases"], "a scenario");
    var _ :- Checked(match d.answer case Some(kind) => ShortName(kind.name) == "Scenario" && kind.arguments == [] case None => false, d.line,
                     d.name + " has {:scenario}, so it returns a Scenario");
    var open := Line("    var site := " + Theirs(site) + "();");
    var start := Line("  method {:test} " + d.name + "()") + Line("    decreases *") + Line("  {");
    match cases
    case NoCases =>
      var _ :- Checked(|fields| == 0, d.line,
                       d.name + " has parameters and no cases: write {:cases [" + (if |fields| == 1 then "..., ..." else "(" + Text.Join(Mapped(fields, (f: Field) => "..."), ", ") + "), ...")
                         + "]}, or the name of a constant with them");
      Success(start + open + Line("    var ok := Testing.Holds(site, " + Theirs(d) + "());") + Line("    expect ok, \"see above\";") + Line("  }"))
    case Cases(list, items) =>
      var _ :- Checked(|fields| > 0, d.line, d.name + " has cases and no parameters for them");
      var _ :- Checked(items != Some([]), d.line, d.name + " has no cases in {:cases []}, so nothing would be tried");
      var _ :- Checked(forall f <- fields :: f.name !in ["Testing", "Report", "i", "all", "failed", "site", "ok", "texts"], d.line,
                       "the methods that derive writes have names of their own: call no parameter Testing, Report, i, all, failed, site, ok or texts");
      var kind := if |fields| == 1 then TypeCode(fields[0].kind) else TupleOf(fields);
      var texts := if items.Some? then Line("    var texts := [" + Text.Join(Mapped(items.value, InQuotes), ", ") + "];") else "";
      var shown := if items.Some? then "if i < |texts| then texts[i] else \"\"" else Shown(fields);
      Success(start + Line("    var all: seq<" + kind + "> := " + list + ";") + texts
        + Line("    expect |all| > 0, \"there are no cases\";") + Line("    var failed := 0;") + Line("    Report.Begin();")
        + Line("    for i := 0 to |all| {")
        + Line("      var " + (if |fields| == 1 then fields[0].name else "(" + Names(fields) + ")") + " := all[i];")
        + "  " + open + Line("      var ok := Testing.Holds(site, " + Theirs(d) + "(" + Names(fields) + "), " + shown + ");")
        + Line("      if !ok { failed := failed + 1; }") + Line("    }")
        + Line("    expect failed == 0, Report.Summary(failed, |all|);") + Line("  }"))
  }

  // Dafny as a text of Dafny.
  function InQuotes(code: string): string {
    "\"" + Text.Replace(Text.Replace(Text.Replace(Text.Replace(code, "\\", "\\\\"), "\"", "\\\""), "\n", "\\n"), "\r", "") + "\""
  }

  // "A.B." for A.B.C, where the module of the methods goes as well: the names that are imported in C mean the same there.
  function Outer(space: string): string {
    var short := ShortName(space);
    if |short| <= |space| then space[..|space| - |short|] else ""
  }

  // Scenarios of Plus.PageTest, by what their module imports.
  predicate IsForPages(imports: seq<string>) { exists line <- imports :: Text.Words(line) != [] && Text.Words(line)[|Text.Words(line)| - 1] in ["PageTest", "Plus.PageTest"] }

  // The methods for the scenarios of one module. `cases[i]` is for `all[i]`.
  function ModuleCode(space: string, all: seq<Declaration>, cases: seq<Cases>, sites: seq<Declaration>): Written
    requires |all| == |cases|
  {
    if |all| == 0 then Success("")
    else
      var _ :- Checked(space != "", all[0].line, "scenarios have to be in a module");
      var codes :- MethodCodes(all, cases, sites);
      var site :- SiteFor(all[0], sites);
      var known := all[0].imports + all[0].others;
      var there := if Outer(site.space) == Outer(space) then ShortName(site.space) else site.space;
      var needed := ["import opened " + ShortName(space)] + known + if site.space == space || Opens(known, there) then [] else ["import " + there];
      var ours := if Outer(space) == "Plus." then "" else "Plus.";
      Success(Line("module " + space + "Scenarios {")
        + Text.Join(Mapped(Distinct(needed), (line: string) => Line("  " + line)), "") + Line("  import Testing = " + ours + (if IsForPages(known) then "PageTestRun" else "TestRun"))
        + (if exists one <- cases :: one.Cases? then Line("  import Report = " + ours + "TestReport") else "")
        + "\n" + Text.Join(codes, "\n") + Line("}"))
  }

  function MethodCodes(all: seq<Declaration>, cases: seq<Cases>, sites: seq<Declaration>): Result<seq<string>, Error>
    requires |all| == |cases|
  {
    if |all| == 0 then Success([])
    else
      var site :- SiteFor(all[0], sites);
      var first :- MethodCode(all[0], site, cases[0]);
      var rest :- MethodCodes(all[1..], cases[1..], sites);
      Success([first] + rest)
  }

  // For the derived file; "" when the file has no scenarios.
  method FileCode(all: seq<Declaration>, sites: seq<Declaration>) returns (r: Written) {
    var scenarios := Chosen(all, IsScenario);
    var spaces := Spaces(scenarios);
    var modules := [];
    for i := 0 to |spaces| {
      var mine, cases := InSpace(scenarios, spaces[i]), [];
      for j := 0 to |mine|
        invariant |cases| == j
      {
        var one := NoCases;
        match Find(mine[j].notes, "cases") {
          case None =>
          case Some(note) =>
            if |note.arguments| != 1 { return Failure(Error(note.line, "{:cases} has one list: {:cases [(\"milk\", 201), (\"\", 422)]}, or the name of one")); }
            var items := Items(note.arguments[0]);
            one := Cases(note.arguments[0], items);
        }
        cases := cases + [one];
      }
      var code :- ModuleCode(spaces[i], mine, cases, sites);
      modules := modules + [code];
    }
    return Success(Text.Join(modules, "\n"));
  }
}
