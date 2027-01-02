// Written by derive, from the scenarios in BrowserTests.dfy. Change those, and run it again.
module BrowserTestsScenarios {
  import opened BrowserTests
  import opened Std.Wrappers
  import opened Plus.PageStage
  import opened Plus.PageTest
  import See = Plus.Seen
  import Views = PageViews
  import Testing = Plus.PageTestRun
  import Report = Plus.TestReport

  method {:test} KnowsWhatIsVisible()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.KnowsWhatIsVisible());
    expect ok, "see above";
  }

  method {:test} MovesTheFocus()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.MovesTheFocus());
    expect ok, "see above";
  }

  method {:test} HasAMouse()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.HasAMouse());
    expect ok, "see above";
  }

  method {:test} HasAWindow()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.HasAWindow());
    expect ok, "see above";
  }

  method {:test} FollowsTheSystem()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.FollowsTheSystem());
    expect ok, "see above";
  }

  method {:test} BeginsNarrowAndDark()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.BeginsNarrowAndDark());
    expect ok, "see above";
  }

  method {:test} KnowsWhereItIs()
    decreases *
  {
    var all: seq<(string, string)> := [("UTC", "2026-12-30"), ("Pacific/Auckland", "2026-12-31"), ("America/New_York", "2026-12-30")];
    var texts := ["(\"UTC\", \"2026-12-30\")", "(\"Pacific/Auckland\", \"2026-12-31\")", "(\"America/New_York\", \"2026-12-30\")"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (zone, day) := all[i];
      var site := BrowserTests.Open();
      var ok := Testing.Holds(site, BrowserTests.KnowsWhereItIs(zone, day), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} TellsSeveralStyles()
    decreases *
  {
    var site := BrowserTests.Open();
    var ok := Testing.Holds(site, BrowserTests.TellsSeveralStyles());
    expect ok, "see above";
  }
}
