// Written by derive, from the scenarios in PageTests.dfy. Change those, and run it again.
module JarsPageTestsScenarios {
  import opened JarsPageTests
  import opened Plus.PageTest
  import opened JarsModel
  import opened JarsModelDerived
  import Like = Plus.Like
  import JarsPage
  import Testing = Plus.PageTestRun
  import Report = Plus.TestReport

  method {:test} ShowsTheMonth()
    decreases *
  {
    var site := JarsPageTests.Open();
    var ok := Testing.Holds(site, JarsPageTests.ShowsTheMonth());
    expect ok, "see above";
  }

  method {:test} TakesOutOfAJar()
    decreases *
  {
    var site := JarsPageTests.Open();
    var ok := Testing.Holds(site, JarsPageTests.TakesOutOfAJar());
    expect ok, "see above";
  }

  method {:test} RefusesAmounts()
    decreases *
  {
    var all: seq<string> := ["many", "0", "-3", "1.234"];
    var texts := ["\"many\"", "\"0\"", "\"-3\"", "\"1.234\""];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var amount := all[i];
      var site := JarsPageTests.Open();
      var ok := Testing.Holds(site, JarsPageTests.RefusesAmounts(amount), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} KeepsWhatWasTyped()
    decreases *
  {
    var site := JarsPageTests.Open();
    var ok := Testing.Holds(site, JarsPageTests.KeepsWhatWasTyped());
    expect ok, "see above";
  }

  method {:test} SaysWhyItCannotOpen()
    decreases *
  {
    var site := JarsPageTests.Open();
    var ok := Testing.Holds(site, JarsPageTests.SaysWhyItCannotOpen());
    expect ok, "see above";
  }

  method {:test} IsReadyToType()
    decreases *
  {
    var site := JarsPageTests.Open();
    var ok := Testing.Holds(site, JarsPageTests.IsReadyToType());
    expect ok, "see above";
  }
}
