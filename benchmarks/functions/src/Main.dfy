// Times the functions of the packages: functions [--least MILLISECONDS] [PART OF A NAME]
//
// Each one runs on input of three sizes, each four times the one before. The last column says how the time grows: 1 is a
// function whose time is in proportion to its input, 4 one that takes 16 times as long for 4 times as much.

module BenchMain {
  import opened Std.Wrappers
  import opened BenchFunctions
  import Plus.Clock
  import Plus.Console
  import Plus.Env
  import Plus.Format
  import Plus.Parse
  import Plus.Text

  // The fastest of several runs, in nanoseconds. It stops after `least` milliseconds, and at least five runs, or one of a second.
  method Fastest(work: Work, least: nat) returns (nanoseconds: nat, result: int)
    decreases *
  {
    var began := Clock.Monotonic();
    var runs := 0;
    nanoseconds := 0;
    result := work();
    while true
      decreases *
    {
      var start := Clock.Monotonic();
      result := work();
      var end := Clock.Monotonic();
      var took := Clock.NanosecondsBetween(start, end);
      if took > 0 && (runs == 0 || took < nanoseconds) { nanoseconds := took; }
      runs := runs + 1;
      var all := Clock.MillisecondsBetween(began, end);
      if (runs >= 5 && all >= least) || all >= 1000 { return; }
    }
  }

  // Nanoseconds for each unit, with one digit after the point.
  function Each(nanoseconds: nat, units: nat): string { Format.Decimal(nanoseconds * 10 / (units + 1), 1) }

  // How much more one unit costs when there are four times as many.
  function Growth(before: nat, after: nat): string { Format.Decimal(after * 10 / (before * 4 + 1), 1) }

  method Time(c: Case, least: nat)
    decreases *
  {
    var small := c.prepare(c.size);
    var a, x := Fastest(small, least);
    var large := c.prepare(c.size * 4);
    var b, y := Fastest(large, least);
    var line := [c.name, c.unit, Format.Nat(c.size), Each(a, c.size), Each(b, c.size * 4)];
    if b < 150_000_000 {
      var largest := c.prepare(c.size * 16);
      var d, z := Fastest(largest, least);
      line := line + [Each(d, c.size * 16), Growth(b, d)];
      y := z;
    } else {
      line := line + ["", Growth(a, b)];
    }
    if x < 0 || y < 0 { line := line + ["FAILED"]; }
    var _ := Console.WriteLine(Text.Join(line, "\t"));
    var _ := Console.Flush();
  }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    var least, wanted := 100, "";
    if |arguments| >= 2 && arguments[0] == "--least" {
      least := Parse.Nat(arguments[1]).GetOr(100);
      arguments := arguments[2..];
    }
    if |arguments| >= 1 { wanted := arguments[0]; }
    var cases := All;
    for i := 0 to |cases| {
      if Text.Contains(cases[i].name, wanted) { Time(cases[i], least); }
    }
  }
}
