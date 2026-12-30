// Written by derive, from the scenarios in TestTests.dfy. Change those, and run it again.
module Plus.TestTestsScenarios {
  import opened TestTests
  import opened Std.Wrappers
  import opened Like
  import opened Test
  import opened Plans
  import Db
  import Json
  import Message = Http.Message
  import Rest
  import S = Schema
  import TestRun
  import Text
  import Web
  import Testing = TestRun
  import Report = TestReport

  method {:test} NamesTheEndpoint()
    decreases *
  {
    var site := TestTests.Open();
    var ok := Testing.Holds(site, TestTests.NamesTheEndpoint());
    expect ok, "see above";
  }

  method {:test} LooksAtSomePlaces()
    decreases *
  {
    var site := TestTests.Open();
    var ok := Testing.Holds(site, TestTests.LooksAtSomePlaces());
    expect ok, "see above";
  }

  method {:test} UsesTheLastAnswer()
    decreases *
  {
    var site := TestTests.Open();
    var ok := Testing.Holds(site, TestTests.UsesTheLastAnswer());
    expect ok, "see above";
  }

  method {:test} KnowsWhoAsks()
    decreases *
  {
    var site := TestTests.Open();
    var ok := Testing.Holds(site, TestTests.KnowsWhoAsks());
    expect ok, "see above";
  }

  method {:test} TakesNames()
    decreases *
  {
    var all: seq<(string, nat)> := [("a", 201), (@"\""]", 201), ("a,(", 201), ("", 422), (@"{""a"":[", 422)];
    var texts := ["(\"a\", 201)", "(@\"\\\"\"]\", 201)", "(\"a,(\", 201)", "(\"\", 422)", "(@\"{\"\"a\"\":[\", 422)"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (name, status) := all[i];
      var site := TestTests.Open();
      var ok := Testing.Holds(site, TestTests.TakesNames(name, status), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} RefusesBrokenJson()
    decreases *
  {
    var all: seq<string> := BrokenBodies;
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var body := all[i];
      var site := TestTests.Open();
      var ok := Testing.Holds(site, TestTests.RefusesBrokenJson(body), Report.Case(i, [Report.OfText(body)]));
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} NothingBreaks()
    decreases *
  {
    var site := TestTests.Open();
    var ok := Testing.Holds(site, TestTests.NothingBreaks());
    expect ok, "see above";
  }
}
