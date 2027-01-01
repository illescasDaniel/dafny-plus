// Written by derive, from the scenarios in FieldTests.dfy. Change those, and run it again.
module FieldTestsScenarios {
  import opened FieldTests
  import opened Plus.PageTest
  import opened Plus.Ui
  import Views = PageViews
  import Testing = Plus.PageTestRun
  import Report = Plus.TestReport

  method {:test} LooksAtAForm()
    decreases *
  {
    var all: seq<(string, string, string, nat)> := [("", "", "", 0), ("Ana", "", "", 1), ("Ana", "ana", "", 0), ("Ana", "ana@x.org", "17", 0), ("Ana", "ana@x.org", "121", 0), ("Ana", "ana@-x.org", "18", 0), ("Ana", "ana@x.org", "18", 1), ("Ana", "ana@x.org", "1.5", 0)];
    var texts := ["(\"\", \"\", \"\", 0)", "(\"Ana\", \"\", \"\", 1)", "(\"Ana\", \"ana\", \"\", 0)", "(\"Ana\", \"ana@x.org\", \"17\", 0)", "(\"Ana\", \"ana@x.org\", \"121\", 0)", "(\"Ana\", \"ana@-x.org\", \"18\", 0)", "(\"Ana\", \"ana@x.org\", \"18\", 1)", "(\"Ana\", \"ana@x.org\", \"1.5\", 0)"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (name, mail, age, times) := all[i];
      var site := FieldTests.Open();
      var ok := Testing.Holds(site, FieldTests.LooksAtAForm(name, mail, age, times), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} NeedsTicks()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.NeedsTicks());
    expect ok, "see above";
  }

  method {:test} SendsWithEnter()
    decreases *
  {
    var all: seq<(string, string)> := [("Alone", "1"), ("Box", "0"), ("First", "0"), ("Off", "0")];
    var texts := ["(\"Alone\", \"1\")", "(\"Box\", \"0\")", "(\"First\", \"0\")", "(\"Off\", \"0\")"];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var (field, sent) := all[i];
      var site := FieldTests.Open();
      var ok := Testing.Holds(site, FieldTests.SendsWithEnter(field, sent), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} HearsInOrder()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.HearsInOrder());
    expect ok, "see above";
  }

  method {:test} ForgetsAFieldThatIsGone()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.ForgetsAFieldThatIsGone());
    expect ok, "see above";
  }

  method {:test} KeepsAFieldThatMoves()
    decreases *
  {
    var all: seq<string> := ["one", "two", "three"];
    var texts := ["\"one\"", "\"two\"", "\"three\""];
    expect |all| > 0, "there are no cases";
    var failed := 0;
    Report.Begin();
    for i := 0 to |all| {
      var row := all[i];
      var site := FieldTests.Open();
      var ok := Testing.Holds(site, FieldTests.KeepsAFieldThatMoves(row), if i < |texts| then texts[i] else "");
      if !ok { failed := failed + 1; }
    }
    expect failed == 0, Report.Summary(failed, |all|);
  }

  method {:test} WritesAddresses()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.WritesAddresses());
    expect ok, "see above";
  }

  method {:test} EndsWithEnter()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.EndsWithEnter());
    expect ok, "see above";
  }

  method {:test} TellsNothingNew()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.TellsNothingNew());
    expect ok, "see above";
  }

  method {:test} HearsWhenItIsDone()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.HearsWhenItIsDone());
    expect ok, "see above";
  }

  method {:test} ClicksOnWords()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.ClicksOnWords());
    expect ok, "see above";
  }

  method {:test} HearsWhatIsShown()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.HearsWhatIsShown());
    expect ok, "see above";
  }

  method {:test} ChangesItsPace()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.ChangesItsPace());
    expect ok, "see above";
  }

  method {:test} WaitsForLong()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.WaitsForLong());
    expect ok, "see above";
  }

  method {:test} LoadsAgain()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.LoadsAgain());
    expect ok, "see above";
  }

  method {:test} OpensAPlace()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.OpensAPlace());
    expect ok, "see above";
  }

  method {:test} AsksFromWhereItIs()
    decreases *
  {
    var site := FieldTests.Open();
    var ok := Testing.Holds(site, FieldTests.AsksFromWhereItIs());
    expect ok, "see above";
  }
}
