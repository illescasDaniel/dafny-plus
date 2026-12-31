// Plus.Zone: what the clocks show in Madrid when it is noon in Tokyo. Pure and verified. Plus.Zones in plus-sys finds the zones of the system by name.
//
//   zone.Local(instant)                 the date and the time of day there
//   zone.Instants(local)                when that is: once, never (a clock jumped over it) or twice (it was set back); lemma InstantsAreAll
//   zone.At(local)                      one instant in every case
//   zone.Format(instant)                "2026-07-01T14:00:00+02:00"
//
// Instants are milliseconds since 1970, as in Plus.Date and Plus.Clock. Offsets are seconds that the clocks are ahead of UTC.
module Plus.Zone {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Date
  import F = Format
  import Text

  // What holds between two changes: 7200, "CEST", true.
  datatype Period = Period(offset: int, name: string, isSummer: bool)

  // From this second on.
  datatype Change = Change(second: int, period: Period)

  // A day of the year, and seconds from its beginning, by the clocks from before the change.
  datatype Day =
    // The last (week 5) or another Sunday (0) of a month...
    | Weekday(month: int, week: int, day: int)
    // Of a year without 29 February: 60 is always 1 March.
    | OfYear(day: int)
    // Of any year, from 0.
    | FromStart(day: int)

  datatype When = When(day: Day, time: int)

  // What happens in each year from now on.
  datatype Rule = Always(period: Period) | Yearly(winter: Period, summer: Period, start: When, end: When)

  // Use the type Zone. offsets: all that there are, for Instants.
  datatype Clocks = Clocks(name: string, first: Period, changes: seq<Change>, rule: Option<Rule>, offsets: seq<int>) {
    predicate Valid() {
      && AreInOrder(changes)
      && IsDistinct(offsets)
      && first.offset in offsets && (forall c <- changes :: c.period.offset in offsets)
      && (rule.Some? ==> match rule.value case Always(p) => p.offset in offsets case Yearly(w, s, _, _) => w.offset in offsets && s.offset in offsets)
    }

    function Period(instant: int): Period { PeriodAt(this, instant / 1000) }

    function Offset(instant: int): (r: int)
      requires Valid()
      ensures r in offsets
    { OffsetIsKnown(this, instant / 1000); Period(instant).offset }

    function Local(instant: int): (r: Date.DateTime)
      requires Valid()
      ensures r.Valid()
    { Date.OfUnixMilliseconds(instant + 1000 * Offset(instant)) }

    // All instants at which the clocks show this: mostly one. None when they were put forward over it, and two when they were put back.
    function Instants(local: Date.DateTime): seq<int>
      requires Valid()
    { Those(this, Date.ToUnixMilliseconds(local), offsets) }

    // One of them, the first when there are two. When the clocks jumped over it: as much later as they jumped, so 2:30 becomes 3:30.
    function At(local: Date.DateTime): int
      requires Valid()
    { AtClock(Date.ToUnixMilliseconds(local)) }

    // The same for a time that is given as if it were one of UTC: milliseconds since the clocks showed the beginning of 1970.
    function AtClock(wanted: int): (r: int)
      requires Valid()
      ensures exists o <- offsets :: r == wanted - 1000 * o
    {
      var all := Those(this, wanted, offsets);
      OneOfThose(this, wanted, offsets);
      assert all == [] || all[0] in all;
      assert |all| <= 1 || all[1] in all;
      if all == [] then wanted - 1000 * Offset(wanted - 1000 * 86400) else if |all| > 1 && all[1] < all[0] then all[1] else all[0]
    }

    // The same time of day, so many days later. That can be 23 or 25 hours.
    function PlusDays(instant: int, days: int): int
      requires Valid()
    { var t := Local(instant); At(t.(date := Date.OfDays(Date.ToDays(t.date) + days))) }

    // "2026-07-01T14:00:00+02:00", which Date.ParseUnix reads.
    function Format(instant: int): string
      requires Valid()
    {
      var utc := Date.FormatTime(Local(instant));
      (if utc == "" then "" else utc[..|utc| - 1]) + FormatOffset(Offset(instant))
    }
  }

  const Utc: Clocks := Clocks("UTC", Period(0, "UTC", false), [], None, [0])

  type Zone = z: Clocks | z.Valid() witness Utc

  predicate AreInOrder(changes: seq<Change>) {
    forall i, j | 0 <= i < j < |changes| :: changes[i].second < changes[j].second
  } by method {
    for k := 0 to |changes|
      invariant forall i, j | 0 <= i < j < k :: changes[i].second < changes[j].second
    { if k > 0 && changes[k - 1].second >= changes[k].second { return false; } }
    return true;
  }

  predicate IsDistinct(xs: seq<int>) { forall i, j | 0 <= i < j < |xs| :: xs[i] != xs[j] }

  // A zone where nothing ever changes: Fixed(5 * 3600 + 1800)
  function Fixed(offset: int): Zone { Clocks(FormatOffset(offset), Period(offset, FormatOffset(offset), false), [], None, [offset]) }

  // "+02:00", "-03:30", "Z" for none; a rest of seconds, as before 1900, is left out.
  function FormatOffset(offset: int): string {
    if offset == 0 then "Z"
    else
      var minutes: nat := (if offset < 0 then -offset else offset) / 60;
      (if offset < 0 then "-" else "+") + (if minutes / 60 < 10 then "0" else "") + F.Nat(minutes / 60) + ":" + F.Fixed(minutes % 60, 2)
  }

  // ---------------------------------------------------------------- which period

  function PeriodAt(z: Clocks, second: int): Period {
    var k := Passed(z.changes, second, |z.changes|);
    if k == |z.changes| && z.rule.Some? then ByRule(z.rule.value, second)
    else if k == 0 then z.first else z.changes[k - 1].period
  }

  // How many changes there were until then: the last one that is not later, plus 1.
  function Passed(changes: seq<Change>, second: int, k: nat): (r: nat)
    requires k <= |changes|
    ensures r <= k
  {
    if k == 0 || changes[k - 1].second <= second then k else Passed(changes, second, k - 1)
  }

  function ByRule(rule: Rule, second: int): Period {
    match rule
    case Always(period) => period
    case Yearly(winter, summer, start, end) =>
      var year := Date.OfDays((second + winter.offset) / 86400).year;
      var from, to := SecondOf(start, year, winter.offset), SecondOf(end, year, summer.offset);
      if from <= to then (if from <= second < to then summer else winter)
      // The south, where the year begins in summer.
      else if to <= second < from then winter else summer
  }

  // `offset`: of the clocks before the change.
  function SecondOf(when_: When, year: int, offset: int): int { DayOf(when_.day, year) * 86400 + when_.time - offset }

  // Days since 1970.
  function DayOf(day: Day, year: int): int {
    match day
    case OfYear(n) => Date.ToDays(Date.Date(year, 1, 1)) + n - 1 + (if Date.IsLeapYear(year) && n >= 60 then 1 else 0)
    case FromStart(n) => Date.ToDays(Date.Date(year, 1, 1)) + n
    case Weekday(month, week, weekday) =>
      var first := Date.ToDays(Date.Date(year, month, 1));
      // Here 0 is Sunday, and 1970-01-01 was a Thursday.
      var day := (weekday - (first + 4) % 7 + 7) % 7 + 7 * (week - 1);
      first + (if day >= Date.DaysInMonth(year, month) then day - 7 else day)
  }

  function Those(z: Clocks, wanted: int, offsets: seq<int>): seq<int>
    decreases |offsets|
  {
    if offsets == [] then []
    else
      var instant := wanted - 1000 * offsets[0];
      (if PeriodAt(z, instant / 1000).offset == offsets[0] then [instant] else []) + Those(z, wanted, offsets[1..])
  }

  // ---------------------------------------------------------------- proofs

  lemma OffsetIsKnown(z: Clocks, second: int)
    requires z.Valid()
    ensures PeriodAt(z, second).offset in z.offsets
  { var k := Passed(z.changes, second, |z.changes|); if k > 0 { assert z.changes[k - 1] in z.changes; } }

  // Instants finds exactly the instants at which the clocks show `local`, each once.
  lemma InstantsAreAll(z: Zone, local: Date.DateTime, instant: int)
    requires local.Valid()
    ensures instant in z.Instants(local) <==> z.Local(instant) == local
    ensures IsDistinct(z.Instants(local))
  {
    var wanted := Date.ToUnixMilliseconds(local);
    Date.OfUnixToUnix(local);
    ThoseAre(z, wanted, z.offsets, instant);
    if z.Local(instant) == local {
      var o := z.Offset(instant);
      assert instant + 1000 * o == wanted;
      assert instant in Those(z, wanted, z.offsets);
    }
    if instant in Those(z, wanted, z.offsets) { assert instant + 1000 * PeriodAt(z, instant / 1000).offset == wanted; }
  }

  lemma ThoseAre(z: Clocks, wanted: int, offsets: seq<int>, instant: int)
    requires IsDistinct(offsets)
    ensures instant in Those(z, wanted, offsets) <==> exists o <- offsets :: instant == wanted - 1000 * o && PeriodAt(z, instant / 1000).offset == o
    ensures IsDistinct(Those(z, wanted, offsets))
    decreases |offsets|
  {
    if offsets != [] {
      var first, rest := wanted - 1000 * offsets[0], Those(z, wanted, offsets[1..]);
      ThoseAre(z, wanted, offsets[1..], instant);
      var isIt := PeriodAt(z, first / 1000).offset == offsets[0];
      assert instant in Those(z, wanted, offsets) <==> (instant == first && isIt) || instant in rest;
      if o :| o in offsets && instant == wanted - 1000 * o && PeriodAt(z, instant / 1000).offset == o { assert o == offsets[0] || o in offsets[1..]; }
      assert offsets[0] in offsets && forall o <- offsets[1..] :: o in offsets;
      ThoseAre(z, wanted, offsets[1..], first);
      if first in rest { var o :| o in offsets[1..] && first == wanted - 1000 * o; var j :| 0 <= j < |offsets[1..]| && offsets[1..][j] == o; assert offsets[j + 1] == offsets[0]; }
    }
  }

  lemma OneOfThose(z: Clocks, wanted: int, offsets: seq<int>)
    ensures forall instant <- Those(z, wanted, offsets) :: exists o <- offsets :: instant == wanted - 1000 * o
    decreases |offsets|
  {
    if offsets != [] {
      OneOfThose(z, wanted, offsets[1..]);
      forall instant <- Those(z, wanted, offsets) ensures exists o <- offsets :: instant == wanted - 1000 * o {
        if instant in Those(z, wanted, offsets[1..]) { var o :| o in offsets[1..] && instant == wanted - 1000 * o; assert o in offsets; }
        else { assert offsets[0] in offsets; }
      }
    }
  }

  // At is one of the instants whenever there is one.
  lemma AtShows(z: Zone, local: Date.DateTime)
    requires local.Valid() && z.Instants(local) != []
    ensures z.Local(z.At(local)) == local
  { InstantsAreAll(z, local, z.At(local)); }

  // ---------------------------------------------------------------- the files of the system
  // RFC 9636: a table of changes, and a line of text for the years after it.

  const Damaged := "this is no file of a time zone"

  function U32(b: seq<uint8>, i: nat): (r: nat)
    requires i + 4 <= |b|
  { ((b[i] as nat * 256 + b[i + 1] as nat) * 256 + b[i + 2] as nat) * 256 + b[i + 3] as nat }

  function I32(b: seq<uint8>, i: nat): int
    requires i + 4 <= |b|
  { var n := U32(b, i); if n >= 0x8000_0000 then n - 0x1_0000_0000 else n }

  function I64(b: seq<uint8>, i: nat): int
    requires i + 8 <= |b|
  { I32(b, i) * 0x1_0000_0000 + U32(b, i + 4) }

  datatype Counts = Counts(utc: nat, standard: nat, leaps: nat, changes: nat, types: nat, letters: nat) {
    // How long the part behind the header is, when an instant has so many bytes.
    // The largest files of the system have some hundred changes, and about ten types. Without a limit, a small file could take gigabytes.
    predicate IsUsual() { changes <= 2000 && types <= 256 && letters <= 1000 }

    function Size(wide: nat): nat { changes * wide + changes + types * 6 + letters + leaps * (wide + 4) + standard + utc }
  }

  function HeaderAt(b: seq<uint8>, i: nat): Option<Counts> {
    if i + 44 > |b| || b[i..i + 4] != ['T' as uint8, 'Z' as uint8, 'i' as uint8, 'f' as uint8] then None
    else Some(Counts(U32(b, i + 20), U32(b, i + 24), U32(b, i + 28), U32(b, i + 32), U32(b, i + 36), U32(b, i + 40)))
  }

  function Parse(name: string, bytes: seq<uint8>): Result<Zone, string> {
    match HeaderAt(bytes, 0)
    case None => Failure(Damaged)
    case Some(old_) =>
      // Since 1996 there is a second table, with more years.
      if bytes[4] == 0 then ParseTable(name, bytes, 44, old_, 4)
      else match HeaderAt(bytes, 44 + old_.Size(4)) case None => Failure(Damaged) case Some(counts) => ParseTable(name, bytes, 44 + old_.Size(4) + 44, counts, 8)
  }

  function ParseTable(name: string, b: seq<uint8>, at: nat, counts: Counts, wide: nat): Result<Zone, string>
    requires wide == 4 || wide == 8
  {
    var types := at + counts.changes * (wide + 1);
    var letters := types + counts.types * 6;
    var end := at + counts.Size(wide);
    if end > |b| || counts.types == 0 || !counts.IsUsual() then Failure(Damaged)
    else
      assert letters + counts.letters <= end;
      var first :- PeriodIn(b, types, letters, counts, 0);
      var changes :- ChangesIn(b, at, counts, wide, 0, []);
      var rule :- if wide == 8 && end < |b| && b[end] == 10 then RuleOf(TextTo(b, end + 1)) else Success(None);
      var offsets := Offsets(changes, [first.offset] + (match rule case None => [] case Some(Always(p)) => [p.offset] case Some(Yearly(w, s, _, _)) => [w.offset, s.offset]));
      var clocks := Clocks(name, first, changes, rule, offsets);
      if clocks.Valid() then Success(clocks) else Failure(Damaged)
  }

  function PeriodIn(b: seq<uint8>, types: nat, letters: nat, counts: Counts, k: nat): Result<Period, string>
    requires types + counts.types * 6 <= letters && letters + counts.letters <= |b|
  {
    if k >= counts.types then Failure(Damaged)
    else
      assert types + 6 * k + 6 <= letters;
      var from := b[types + 6 * k + 5] as nat;
      if from >= counts.letters then Failure(Damaged)
      else Success(Period(I32(b, types + 6 * k), Letters(b[letters + from..letters + counts.letters]), b[types + 6 * k + 4] != 0))
  }

  function Letters(b: seq<uint8>): string
    decreases |b|
  { if b == [] || b[0] == 0 || b[0] >= 127 then "" else [b[0] as char] + Letters(b[1..]) }

  function {:tailrecursion} ChangesIn(b: seq<uint8>, at: nat, counts: Counts, wide: nat, k: nat, done: seq<Change>): Result<seq<Change>, string>
    requires (wide == 4 || wide == 8) && at + counts.Size(wide) <= |b| && k <= counts.changes
    decreases counts.changes - k
  {
    if k == counts.changes then Success(done)
    else
      var types := at + counts.changes * (wide + 1);
      assert at + k * wide + wide <= at + counts.changes * wide by { assert (k + 1) * wide <= counts.changes * wide; }
      var second := if wide == 8 then I64(b, at + 8 * k) else I32(b, at + 4 * k);
      match PeriodIn(b, types, types + counts.types * 6, counts, b[at + counts.changes * wide + k] as nat)
      case Failure(e) => Failure(e)
      case Success(period) => ChangesIn(b, at, counts, wide, k + 1, done + [Change(second, period)])
  }

  function {:tailrecursion} Offsets(changes: seq<Change>, done: seq<int>): seq<int>
    decreases |changes|
  {
    if changes == [] then Distinct(done, [])
    else Offsets(changes[1..], if changes[0].period.offset in done then done else done + [changes[0].period.offset])
  }

  function {:tailrecursion} Distinct(xs: seq<int>, done: seq<int>): (r: seq<int>)
    requires IsDistinct(done)
    ensures IsDistinct(r) && (forall x <- done :: x in r) && forall x <- xs :: x in r
    decreases |xs|
  { if xs == [] then done else Distinct(xs[1..], if xs[0] in done then done else done + [xs[0]]) }

  function TextTo(b: seq<uint8>, i: nat): string
    decreases |b| - i
  { if i >= |b| || b[i] == 10 || b[i] >= 127 then "" else [b[i] as char] + TextTo(b, i + 1) }

  // ---------------------------------------------------------------- the rule: CET-1CEST,M3.5.0,M10.5.0/3

  // "" is no rule: what held last holds on.
  function RuleOf(text: string): Result<Option<Rule>, string> {
    if text == "" then Success(None)
    else
      var (standard, i) :- NameAt(text, 0);
      var (behind, j) :- TimeAt(text, i);
      var winter := Period(-behind, standard, false);
      if j == |text| then Success(Some(Always(winter)))
      else
        var (summerName, k) :- NameAt(text, j);
        var (summerBehind, l) :- if k < |text| && text[k] != ',' then TimeAt(text, k) else Success((behind - 3600, k));
        // Without its days, as in EST5EDT, it is the rule of the United States, here as in other systems.
        var (start, m) :- if l == |text| then Success((When(Weekday(3, 2, 0), 7200), l)) else WhenAt(text, l);
        var (end, n) :- if l == |text| then Success((When(Weekday(11, 1, 0), 7200), l)) else WhenAt(text, m);
        if n == |text| then Success(Some(Yearly(winter, Period(-summerBehind, summerName, true), start, end))) else Failure(Damaged)
  }

  // "EST5EDT,M3.2.0,M11.1.0", as in the variable TZ.
  function OfRule(text: string): Result<Zone, string> {
    var rule := RuleOf(text);
    if rule.Failure? || rule.value.None? then Failure("this is no rule of a time zone: " + Text.Printable(text))
    else
      var r := rule.value.value;
      var first := match r case Always(p) => p case Yearly(winter, _, _, _) => winter;
      Success(Clocks(text, first, [], Some(r), Distinct(match r case Always(p) => [p.offset] case Yearly(w, s, _, _) => [w.offset, s.offset], [])))
  }

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' }

  // CET, or <+0330>
  function NameAt(s: string, i: nat): (r: Result<(string, nat), string>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    if i < |s| && s[i] == '<' then
      var end := EndOf(s, i + 1, c => c != '>');
      if end < |s| then Success((s[i + 1..end], end + 1)) else Failure(Damaged)
    else
      var end := EndOf(s, i, IsLetter);
      if end >= i + 3 then Success((s[i..end], end)) else Failure(Damaged)
  }

  function EndOf(s: string, i: nat, p: char -> bool): (r: nat)
    requires i <= |s|
    ensures i <= r <= |s|
    decreases |s| - i
  { if i < |s| && p(s[i]) then EndOf(s, i + 1, p) else i }

  function NumberAt(s: string, i: nat): (r: Result<(nat, nat), string>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    if i < |s| && '0' <= s[i] <= '9' then
      var first := s[i] as nat - '0' as nat;
      if i + 1 < |s| && '0' <= s[i + 1] <= '9' then
        var second := 10 * first + s[i + 1] as nat - '0' as nat;
        if i + 2 < |s| && '0' <= s[i + 2] <= '9' then Success((10 * second + s[i + 2] as nat - '0' as nat, i + 3)) else Success((second, i + 2))
      else Success((first, i + 1))
    else Failure(Damaged)
  }

  // Seconds of -3:30:15
  function TimeAt(s: string, i: nat): (r: Result<(int, nat), string>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    var isMinus := i < |s| && s[i] == '-';
    var (hours, j) :- NumberAt(s, if i < |s| && s[i] in "+-" then i + 1 else i);
    var (minutes, k) :- if j < |s| && s[j] == ':' then NumberAt(s, j + 1) else Success((0, j));
    var (seconds, l) :- if k < |s| && s[k] == ':' then NumberAt(s, k + 1) else Success((0, k));
    var all := (hours * 60 + minutes) * 60 + seconds;
    Success((if isMinus then -all else all, l))
  }

  // ,M3.5.0/2
  function WhenAt(s: string, i: nat): (r: Result<(When, nat), string>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    if i + 1 >= |s| || s[i] != ',' then Failure(Damaged)
    else
      var (day, j) :- DayAt(s, i + 1);
      var (time, k) :- if j < |s| && s[j] == '/' then TimeAt(s, j + 1) else Success((7200, j));
      Success((When(day, time), k))
  }

  function DayAt(s: string, i: nat): (r: Result<(Day, nat), string>)
    requires i < |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    if s[i] == 'J' then var (n, j) :- NumberAt(s, i + 1); if 1 <= n <= 365 then Success((OfYear(n), j)) else Failure(Damaged)
    else if s[i] != 'M' then var (n, j) :- NumberAt(s, i); if n <= 365 then Success((FromStart(n), j)) else Failure(Damaged)
    else
      var (month, j) :- NumberAt(s, i + 1);
      if j >= |s| || s[j] != '.' then Failure(Damaged)
      else
        var (week, k) :- NumberAt(s, j + 1);
        if k >= |s| || s[k] != '.' then Failure(Damaged)
        else
          var (day, l) :- NumberAt(s, k + 1);
          if 1 <= month <= 12 && 1 <= week <= 5 && day <= 6 then Success((Weekday(month, week, day), l)) else Failure(Damaged)
  }
}
