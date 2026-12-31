module PlusCronTests {
  import Plus.Cron
  import Plus.Date
  import Plus.Zone
  import opened Std.Wrappers

  method Follows(schedule: string, zone: Zone.Zone, times: seq<string>)
    requires |times| > 0
  {
    var s :- expect Cron.Parse(schedule);
    var at :- expect Date.ParseUnix(times[0]);
    for i := 1 to |times| {
      var next := Cron.Next(s, at, zone);
      expect next.Some?, schedule;
      at := next.value;
      expect zone.Format(at) == times[i], schedule + ": " + zone.Format(at) + " and not " + times[i];
    }
  }

  method {:test} FindsTheNext() {
    Follows("*/20 9-17 * * MON-FRI", Zone.Utc, ["2026-07-03T17:00:00Z", "2026-07-03T17:20:00Z", "2026-07-03T17:40:00Z", "2026-07-06T09:00:00Z", "2026-07-06T09:20:00Z"]);
    Follows("0 0 29 2 *", Zone.Utc, ["2026-07-03T17:00:00Z", "2028-02-29T00:00:00Z", "2032-02-29T00:00:00Z"]);
    Follows("0 0 29 2 *", Zone.Utc, ["2096-07-03T17:00:00Z", "2104-02-29T00:00:00Z"]);
    Follows("30 4 1,15 * fri", Zone.Utc, ["2026-07-01T04:29:59.999Z", "2026-07-01T04:30:00Z", "2026-07-03T04:30:00Z", "2026-07-10T04:30:00Z", "2026-07-15T04:30:00Z"]);
    Follows("0 12 */10 * 7", Zone.Utc, ["2026-01-01T00:00:00Z", "2026-01-11T12:00:00Z", "2026-02-01T12:00:00Z"]);
    Follows("@monthly", Zone.Utc, ["1969-11-30T12:00:00Z", "1969-12-01T00:00:00Z", "1970-01-01T00:00:00Z"]);
    Follows("5/25 * * * *", Zone.Utc, ["2026-07-01T00:00:00Z", "2026-07-01T00:05:00Z", "2026-07-01T00:30:00Z", "2026-07-01T00:55:00Z", "2026-07-01T01:05:00Z"]);
  }

  // Clocks go from 2:00 to 3:00 on 29 March, and from 3:00 to 2:00 on 25 October.
  method {:test} KnowsSummer() {
    var madrid :- expect Zone.OfRule("CET-1CEST,M3.5.0,M10.5.0/3");
    Follows("30 2 * * *", madrid, ["2026-03-28T00:00:00+01:00", "2026-03-28T02:30:00+01:00", "2026-03-29T03:30:00+02:00", "2026-03-30T02:30:00+02:00"]);
    Follows("30 2 * * *", madrid, ["2026-10-24T12:00:00+02:00", "2026-10-25T02:30:00+02:00", "2026-10-26T02:30:00+01:00"]);
    Follows("30 * * * *", madrid, ["2026-10-25T01:00:00+02:00", "2026-10-25T01:30:00+02:00", "2026-10-25T02:30:00+02:00", "2026-10-25T02:30:00+01:00", "2026-10-25T03:30:00+01:00"]);
    Follows("30 * * * *", madrid, ["2026-03-29T01:00:00+01:00", "2026-03-29T01:30:00+01:00", "2026-03-29T03:30:00+02:00"]);
  }

  method {:test} HasSomeWithoutText() {
    var cases := [(Cron.Hourly(5), "5 * * * *"), (Cron.Daily(3, 30), "30 3 * * *"), (Cron.Weekly(1, 8), "0 8 * * MON"), (Cron.Monthly(28, 0), "0 0 28 * *")];
    for i := 0 to |cases| { expect Cron.Parse(cases[i].1) == Success(cases[i].0), cases[i].1; }
  }

  method {:test} RefusesWhatNeverIs() {
    var cases := ["", "* * * *", "60 * * * *", "* 24 * * *", "* * 0 * *", "* * 31 2,4,6 *", "* * * 13 *", "* * * * 8", "5-1 * * * *", "*/0 * * * *", "a * * * *", "1,,2 * * * *", "* * * * MON-",
                  "* * * MON *", "1-2-3 * * * *", "1/2/3 * * * *", "-1 * * * *", "@reboot", "* * * * * *"];
    for i := 0 to |cases| {
      var got := Cron.Parse(cases[i]);
      expect got.Failure?, cases[i];
    }
    expect Cron.Parse("* 24 * * *") == Failure("hour: 24 is not between 0 and 23");
    // A day of the week is enough, so this has times.
    expect Cron.Parse("0 0 31 2 MON").Success?;
  }
}
