// Written by derive, from the scenarios in ApiTests.dfy. Change those, and run it again.
module TasksApiTestsScenarios {
  import opened TasksApiTests
  import opened Plus.Like
  import opened Plus.Test
  import opened TasksApi
  import opened TasksModel
  import opened TasksModelDerived
  import Plus.Sqlite
  import Testing = Plus.TestRun
  import Report = Plus.TestReport

  method {:test} NamesAreTaken()
    decreases *
  {
    var site := TasksApiTests.Open();
    var ok := Testing.Holds(site, TasksApiTests.NamesAreTaken());
    expect ok, "see above";
  }

  method {:test} AddsATask()
    decreases *
  {
    var site := TasksApiTests.Open();
    var ok := Testing.Holds(site, TasksApiTests.AddsATask());
    expect ok, "see above";
  }

  method {:test} KeepsTasksApart()
    decreases *
  {
    var all: seq<Step> := [Get("/tasks/1"), PatchText("/tasks/1", "{\"done\":true}"), Delete("/tasks/1"), Get("/tasks/1/files/1")];
    var texts := ["Get(\"/tasks/1\")", "PatchText(\"/tasks/1\", \"{\\\"done\\\":true}\")", "Delete(\"/tasks/1\")", "Get(\"/tasks/1/files/1\")"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var step := all[i];
      var site := TasksApiTests.Open();
      var ok := Testing.Holds(site, TasksApiTests.KeepsTasksApart(step), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} KeepsFiles()
    decreases *
  {
    var site := TasksApiTests.Open();
    var ok := Testing.Holds(site, TasksApiTests.KeepsFiles());
    expect ok, "see above";
  }

  method {:test} KnowsItsTokens()
    decreases *
  {
    var site := TasksApiTests.Open();
    var ok := Testing.Holds(site, TasksApiTests.KnowsItsTokens());
    expect ok, "see above";
  }

  method {:test} NothingBreaks()
    decreases *
  {
    var site := TasksApiTests.Open();
    var ok := Testing.Holds(site, TasksApiTests.NothingBreaks());
    expect ok, "see above";
  }
}
