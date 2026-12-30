// Written by derive, from the scenarios in PageTests.dfy. Change those, and run it again.
module PageTestsScenarios {
  import opened PageTests
  import opened Plus.PageTest
  import opened Views = PageViews
  import Like = Plus.Like
  import S = Plus.Schema
  import Testing = Plus.PageTestRun
  import Report = Plus.TestReport

  method {:test} Counts()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.Counts());
    expect ok, "see above";
  }

  method {:test} FillsInAForm()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.FillsInAForm());
    expect ok, "see above";
  }

  method {:test} FindsTheRightOne()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.FindsTheRightOne());
    expect ok, "see above";
  }

  method {:test} Chooses()
    decreases *
  {
    var all: seq<(string, string)> := [("Small", "s"), ("Large", "l"), ("l", "l")];
    var texts := ["(\"Small\", \"s\")", "(\"Large\", \"l\")", "(\"l\", \"l\")"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (option, value) := all[i];
      var site := PageTests.Open();
      var ok := Testing.Holds(site, PageTests.Chooses(option, value), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} HearsKeys()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.HearsKeys());
    expect ok, "see above";
  }

  method {:test} LoadsNames()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.LoadsNames());
    expect ok, "see above";
  }

  method {:test} SendsNames()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.SendsNames());
    expect ok, "see above";
  }

  method {:test} CallsTheProgram()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.CallsTheProgram());
    expect ok, "see above";
  }

  method {:test} Ticks()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.Ticks());
    expect ok, "see above";
  }

  method {:test} HearsTheWindow()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.HearsTheWindow());
    expect ok, "see above";
  }

  method {:test} GoesBack()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.GoesBack());
    expect ok, "see above";
  }

  method {:test} Remembers()
    decreases *
  {
    var site := PageTests.Open();
    var ok := Testing.Holds(site, PageTests.Remembers());
    expect ok, "see above";
  }
}
