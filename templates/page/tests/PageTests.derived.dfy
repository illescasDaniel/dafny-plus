// Written by derive, from the scenarios in PageTests.dfy. Change those, and run it again.
module TodoTestsScenarios {
  import opened TodoTests
  import opened Plus.PageTest
  import opened TodoModel
  import opened TodoPage
  import Plus.Ui
  import Testing = Plus.PageTestRun

  method {:test} TicksOff()
    decreases *
  {
    var site := TodoTests.Open();
    var ok := Testing.Holds(site, TodoTests.TicksOff());
    expect ok, "see above";
  }

  method {:test} Remembers()
    decreases *
  {
    var site := TodoTests.Open();
    var ok := Testing.Holds(site, TodoTests.Remembers());
    expect ok, "see above";
  }
}
