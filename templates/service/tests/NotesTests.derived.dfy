// Written by derive, from the scenarios in NotesTests.dfy. Change those, and run it again.
module NotesTestsScenarios {
  import opened NotesTests
  import opened Std.Wrappers
  import opened Plus.Like
  import opened Plus.Test
  import opened NotesApi
  import opened NotesModel
  import opened NotesModelDerived
  import opened Plus.Schema
  import Plus.Sqlite
  import Testing = Plus.TestRun
  import Report = Plus.TestReport

  method {:test} AddsANote()
    decreases *
  {
    var site := NotesTests.Open();
    var ok := Testing.Holds(site, NotesTests.AddsANote());
    expect ok, "see above";
  }

  method {:test} FindsNothing()
    decreases *
  {
    var site := NotesTests.Open();
    var ok := Testing.Holds(site, NotesTests.FindsNothing());
    expect ok, "see above";
  }

  method {:test} GoesOnWithTheNextPage()
    decreases *
  {
    var site := NotesTests.Open();
    var ok := Testing.Holds(site, NotesTests.GoesOnWithTheNextPage());
    expect ok, "see above";
  }

  method {:test} RefusesToRead()
    decreases *
  {
    var all: seq<string> := ["/notes?limit=1000", "/notes?after=x", "/notes/99999999999999999999"];
    var texts := ["\"/notes?limit=1000\"", "\"/notes?after=x\"", "\"/notes/99999999999999999999\""];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var path := all[i];
      var site := NotesTests.Open();
      var ok := Testing.Holds(site, NotesTests.RefusesToRead(path), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} ChecksTheText()
    decreases *
  {
    var all: seq<(string, nat)> := [("", 422), ("milk", 201)];
    var texts := ["(\"\", 422)", "(\"milk\", 201)"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (text, status) := all[i];
      var site := NotesTests.Open();
      var ok := Testing.Holds(site, NotesTests.ChecksTheText(text, status), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} RemovesANote()
    decreases *
  {
    var site := NotesTests.Open();
    var ok := Testing.Holds(site, NotesTests.RemovesANote());
    expect ok, "see above";
  }

  method {:test} NothingBreaks()
    decreases *
  {
    var site := NotesTests.Open();
    var ok := Testing.Holds(site, NotesTests.NothingBreaks());
    expect ok, "see above";
  }

  method {:test} AnswersModels()
    decreases *
  {
    var all: seq<(string, string, string)> := [("add_note", @"{""text"":""Buy milk""}", "Buy milk"), ("list_notes", @"{""limit"":0}", @"""isError"":true")];
    var texts := ["(\"add_note\", @\"{\"\"text\"\":\"\"Buy milk\"\"}\", \"Buy milk\")", "(\"list_notes\", @\"{\"\"limit\"\":0}\", @\"\"\"isError\"\":true\")"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (tool, arguments, part) := all[i];
      var site := NotesTests.Open();
      var ok := Testing.Holds(site, NotesTests.AnswersModels(tool, arguments, part), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }
}
