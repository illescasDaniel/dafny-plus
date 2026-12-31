module PlusZoneTests {
  import Plus.Date
  import Plus.Zone
  import opened Std.BoundedInts
  import opened Std.Wrappers

  function At(month: int, day: int, hour: int, minute: int): Date.DateTime { Date.DateTime(Date.Date(2026, month, day), hour, minute, 0, 0) }

  function Unix(text: string): int { Date.ParseUnix(text).GetOr(0) }

  // Clocks go from 2:00 to 3:00 on 29 March, and from 3:00 to 2:00 on 25 October.
  method {:test} KnowsSummer() {
    var madrid :- expect Zone.OfRule("CET-1CEST,M3.5.0,M10.5.0/3");
    var cases := [("2026-01-01T00:00:00Z", "2026-01-01T01:00:00+01:00"), ("2026-03-29T00:59:59Z", "2026-03-29T01:59:59+01:00"), ("2026-03-29T01:00:00Z", "2026-03-29T03:00:00+02:00"),
                  ("2026-10-25T00:59:59Z", "2026-10-25T02:59:59+02:00"), ("2026-10-25T01:00:00Z", "2026-10-25T02:00:00+01:00")];
    for i := 0 to |cases| {
      var got := madrid.Format(Unix(cases[i].0));
      expect got == cases[i].1, got;
      expect Unix(got) == Unix(cases[i].0);
    }
    expect madrid.Period(Unix("2026-07-01T00:00:00Z")) == Zone.Period(7200, "CEST", true);
  }

  method {:test} FindsInstants() {
    var madrid :- expect Zone.OfRule("CET-1CEST,M3.5.0,M10.5.0/3");
    expect madrid.Instants(At(7, 1, 14, 0)) == [Unix("2026-07-01T12:00:00Z")];
    expect madrid.Instants(At(3, 29, 2, 30)) == [] && madrid.Format(madrid.At(At(3, 29, 2, 30))) == "2026-03-29T03:30:00+02:00";
    var twice := madrid.Instants(At(10, 25, 2, 30));
    expect |twice| == 2 && madrid.At(At(10, 25, 2, 30)) == Unix("2026-10-25T00:30:00Z");
    // A day later is the same time of day, also when the day had 23 hours.
    expect madrid.Format(madrid.PlusDays(Unix("2026-03-28T11:00:00Z"), 1)) == "2026-03-29T12:00:00+02:00";
  }

  method {:test} ReadsRules() {
    var newYork :- expect Zone.OfRule("EST5EDT,M3.2.0,M11.1.0");
    expect newYork.Format(Unix("2026-07-01T12:00:00Z")) == "2026-07-01T08:00:00-04:00";
    // South of the equator summer goes over the new year.
    var short :- expect Zone.OfRule("EST5EDT");
    expect short.rule == newYork.rule;
    var sydney :- expect Zone.OfRule("AEST-10AEDT,M10.1.0,M4.1.0/3");
    expect sydney.Format(Unix("2026-01-01T00:00:00Z")) == "2026-01-01T11:00:00+11:00" && sydney.Format(Unix("2026-07-01T00:00:00Z")) == "2026-07-01T10:00:00+10:00";
    var tehran :- expect Zone.OfRule("<+0330>-3:30");
    expect tehran.Format(0) == "1970-01-01T03:30:00+03:30";
    expect Zone.Fixed(-5 * 3600).Format(0) == "1969-12-31T19:00:00-05:00" && Zone.Utc.Format(0) == "1970-01-01T00:00:00Z";
    var wrong := ["CET-1CEST,M13.5.0,M10.5.0/3", "C", "CET", "CET-1CEST,M3.5.0", "CET-1x", "<CET-1"];
    for i := 0 to |wrong| { expect Zone.OfRule(wrong[i]).Failure?, wrong[i]; }
    expect Zone.Parse("x", []).Failure? && Zone.Parse("x", ['T' as uint8, 'Z' as uint8]).Failure?;
  }
}
