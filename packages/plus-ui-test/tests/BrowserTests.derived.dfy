// Written by derive, from the scenarios in BrowserTests.dfy. Change those, and run it again.
module BrowserTestsScenarios {
  import opened BrowserTests
  import opened Plus.PageTest
  import Views = PageViews
  import Testing = Plus.PageTestRun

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
}
