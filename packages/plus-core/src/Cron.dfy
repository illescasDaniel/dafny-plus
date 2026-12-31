// Plus.Cron: when something is to be done again and again, as the program cron of Unix says it: "30 2 * * MON-FRI". Pure and verified.
module Plus.Cron {
  import opened Std.Wrappers
  import Date
  import Format
  import P = Parse
  import Text
  import Zone

  // Which minutes, hours and so on are meant: minutes[30] says whether the 30th is. Use the type Schedule.
  datatype Fields = Fields(minutes: seq<bool>, hours: seq<bool>, days: seq<bool>, months: seq<bool>, weekdays: seq<bool>,
                           // Whether the field began with a *: see DayMatches and RunsWith.
                           everyHour: bool, everyDay: bool, everyWeekday: bool) {
    predicate Valid() { |minutes| == 60 && |hours| == 24 && |days| == 32 && |months| == 13 && |weekdays| == 7 }
  }

  type Schedule = f: Fields | f.Valid() witness Hourly(0)

  // ---------------------------------------------------------------- the usual ones, which need no text

  // At this minute of each hour.
  function Hourly(minute: nat := 0): Fields
    requires minute < 60
    ensures Hourly(minute).Valid()
  { Fields(Only(minute, 60), From(0, 24), From(1, 32), From(1, 13), From(0, 7), true, true, true) }

  function Daily(hour: nat, minute: nat := 0): Schedule
    requires hour < 24 && minute < 60
  { Hourly(minute).(hours := Only(hour, 24), everyHour := false) }

  // 0 is Sunday, 6 is Saturday.
  function Weekly(weekday: nat, hour: nat, minute: nat := 0): Schedule
    requires weekday < 7 && hour < 24 && minute < 60
  { Daily(hour, minute).(weekdays := Only(weekday, 7), everyWeekday := false) }

  // Up to 28, since every month has such a day.
  function Monthly(day: nat, hour: nat, minute: nat := 0): Schedule
    requires 1 <= day <= 28 && hour < 24 && minute < 60
  { Daily(hour, minute).(days := Only(day, 32), everyDay := false) }

  function From(least: nat, n: nat): (r: seq<bool>) ensures |r| == n { seq(n, i => i >= least) }
  function Only(k: nat, n: nat): (r: seq<bool>) ensures |r| == n { seq(n, i => i == k) }

  // ---------------------------------------------------------------- when

  // Whether something is to be done at this instant, in milliseconds since 1970.
  predicate IsTime(schedule: Schedule, instant: int, zone: Zone.Zone := Zone.Utc) { instant % 1000 == 0 && Runs(schedule, zone, instant / 1000) }

  // How far Next looks: more than eight years, the longest time between two 29th of February.
  const Horizon := 3000 * 86400

  // The first instant after this one at which something is to be done. None when there is none for more than eight years,
  // as with "0 0 29 2 */7", a 29th of February that is a Sunday; days that never come are refused by Parse.
  function Next(schedule: Schedule, after: int, zone: Zone.Zone := Zone.Utc): (r: Option<int>)
    ensures r.Some? ==> r.value > after && IsTime(schedule, r.value, zone)
    ensures r.Some? ==> forall t | after < t < r.value :: !IsTime(schedule, t, zone)
    ensures r.None? ==> forall t | after < t <= after + 1000 * Horizon :: !IsTime(schedule, t, zone)
  {
    hide *;
    var from := after / 1000 + 1;
    var found := Search(schedule, zone, from, from + Horizon);
    NextIsRight(schedule, after, zone, found);
    if found.Some? then Some(1000 * found.value) else None
  }

  lemma NextIsRight(schedule: Schedule, after: int, zone: Zone.Zone, found: Option<int>)
    requires found.Some? ==> after / 1000 + 1 <= found.value && Runs(schedule, zone, found.value) && forall s | after / 1000 + 1 <= s < found.value :: !Runs(schedule, zone, s)
    requires found.None? ==> forall s | after / 1000 + 1 <= s < after / 1000 + 1 + Horizon :: !Runs(schedule, zone, s)
    ensures found.Some? ==> 1000 * found.value > after && IsTime(schedule, 1000 * found.value, zone)
    ensures found.Some? ==> forall t | after < t < 1000 * found.value :: !IsTime(schedule, t, zone)
    ensures found.None? ==> forall t | after < t <= after + 1000 * Horizon :: !IsTime(schedule, t, zone)
  {
    hide Runs;
    if found.Some? {
      WholeSeconds(found.value);
      forall t | after < t < 1000 * found.value ensures !IsTime(schedule, t, zone) {
        if t % 1000 == 0 { Second(after, t); assert !Runs(schedule, zone, t / 1000); }
      }
    } else {
      forall t | after < t <= after + 1000 * Horizon ensures !IsTime(schedule, t, zone) {
        if t % 1000 == 0 { Second(after, t); assert !Runs(schedule, zone, t / 1000); }
      }
    }
  }

  lemma WholeSeconds(second: int)
    ensures 1000 * second % 1000 == 0 && 1000 * second / 1000 == second
  {}

  lemma Second(after: int, t: int)
    requires after < t && t % 1000 == 0
    ensures after / 1000 + 1 <= t / 1000 && t == 1000 * (t / 1000)
  {}

  // ---------------------------------------------------------------- which instants

  // `local`: what the clocks show, in seconds as if they were those of UTC.
  predicate Matches(s: Schedule, local: int) {
    && local % 60 == 0
    && s.minutes[local / 60 % 60]
    && s.hours[local / 3600 % 24]
    && DayMatches(s, local / 86400)
  }

  // Days since 1970, which began with a Thursday. As cron has it: when both the days of the month and those of the week are named, one of the two is enough.
  predicate DayMatches(s: Schedule, day: int) {
    var date := Date.OfDays(day);
    var isDay, isWeekday := s.days[date.day], s.weekdays[(day + 4) % 7];
    s.months[date.month] && (if s.everyDay || s.everyWeekday then isDay && isWeekday else isDay || isWeekday)
  }

  // When the clocks are changed: with a * for the hour, whenever they show a time that is meant, so every ten minutes are ten minutes also then. Otherwise once for each
  // time: the first time when they show it twice, and as much later as they jump when they jump over it.
  predicate RunsWith(s: Schedule, zone: Zone.Zone, second: int, offset: int) {
    Matches(s, second + offset) && if s.everyHour then zone.Offset(1000 * second) == offset else zone.AtClock(1000 * (second + offset)) == 1000 * second
  }

  predicate Runs(s: Schedule, zone: Zone.Zone, second: int) { exists o <- zone.offsets :: RunsWith(s, zone, second, o) }

  // ---------------------------------------------------------------- finding the next one

  ghost predicate NoneBetween(s: Schedule, from: int, to: int) { forall t | from < t < to :: !Matches(s, t) }

  // So many seconds later there can be a match again, and not before.
  function Gap(s: Schedule, local: int): (r: int)
    ensures 1 <= r <= 86400
    ensures NoneBetween(s, local, local + r)
  {
    hide DayMatches, Matches;
    if !DayMatches(s, local / 86400) then NotThisDay(s, local); 86400 - local % 86400
    else if !s.hours[local / 3600 % 24] then NotThisHour(s, local); 3600 - local % 3600
    else NotThisMinute(s, local); 60 - local % 60
  }

  lemma NotThisDay(s: Schedule, local: int)
    requires !DayMatches(s, local / 86400)
    ensures NoneBetween(s, local, local + 86400 - local % 86400)
  {
    hide DayMatches;
    forall t | local < t < local + 86400 - local % 86400 ensures !Matches(s, t) { assert t / 86400 == local / 86400; }
  }

  lemma NotThisHour(s: Schedule, local: int)
    requires !s.hours[local / 3600 % 24]
    ensures NoneBetween(s, local, local + 3600 - local % 3600)
  {
    hide DayMatches;
    forall t | local < t < local + 3600 - local % 3600 ensures !Matches(s, t) { assert t / 3600 == local / 3600; }
  }

  lemma NotThisMinute(s: Schedule, local: int)
    ensures NoneBetween(s, local, local + 60 - local % 60)
  {
    hide DayMatches;
    forall t | local < t < local + 60 - local % 60 ensures !Matches(s, t) { assert t % 60 != 0; }
  }

  function LeastGap(s: Schedule, second: int, offsets: seq<int>, least: int): (r: int)
    requires 1 <= least
    ensures 1 <= r <= least
    ensures forall o <- offsets :: NoneBetween(s, second + o, second + o + r)
    decreases |offsets|
  {
    if offsets == [] then least
    else
      var gap := Gap(s, second + offsets[0]);
      var r := LeastGap(s, second, offsets[1..], if gap < least then gap else least);
      assert forall o <- offsets :: o == offsets[0] || o in offsets[1..];
      r
  }

  function {:tailrecursion} Search(s: Schedule, zone: Zone.Zone, from: int, end: int): (r: Option<int>)
    requires from <= end
    ensures r.Some? ==> from <= r.value < end && Runs(s, zone, r.value) && forall t | from <= t < r.value :: !Runs(s, zone, t)
    ensures r.None? ==> forall t | from <= t < end :: !Runs(s, zone, t)
    decreases end - from
  {
    hide *;
    if from == end then None
    else if Runs(s, zone, from) then Some(from)
    else
      var gap := LeastGap(s, from, zone.offsets, 86400);
      NoneRuns(s, zone, from, gap);
      Search(s, zone, if from + gap < end then from + gap else end, end)
  }

  lemma NoneRuns(s: Schedule, zone: Zone.Zone, from: int, gap: int)
    requires forall o <- zone.offsets :: NoneBetween(s, from + o, from + o + gap)
    ensures forall t | from < t < from + gap :: !Runs(s, zone, t)
  {
    hide Matches;
    forall t | from < t < from + gap ensures !Runs(s, zone, t) {
      forall o <- zone.offsets ensures !RunsWith(s, zone, t, o) { assert NoneBetween(s, from + o, from + o + gap); }
    }
  }

  // ---------------------------------------------------------------- the text

  // Five fields, with spaces between them: minute, hour, day of the month, month, day of the week. Each is *, a number or a name (JAN, MON), from-to, any of them with /step,
  // or several with commas. Sunday is 0 and 7. Or one of @hourly @daily @weekly @monthly @yearly.
  function Parse(text: string): Result<Schedule, string> {
    var fields := Text.Words(text);
    if |fields| == 1 && fields[0] in Names then ParseFields(Text.Words(Names[fields[0]]))
    else if |fields| != 5 then Failure("a schedule has five fields: minute, hour, day of the month, month, day of the week")
    else ParseFields(fields)
  }

  const Names := map["@hourly" := "0 * * * *", "@daily" := "0 0 * * *", "@midnight" := "0 0 * * *", "@weekly" := "0 0 * * 0",
                     "@monthly" := "0 0 1 * *", "@yearly" := "0 0 1 1 *", "@annually" := "0 0 1 1 *"]

  const Months := ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
  const Weekdays := ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]

  function ParseFields(fields: seq<string>): Result<Schedule, string> {
    if |fields| != 5 then Failure("five fields")
    else
      var minutes :- Field(fields[0], "minute", 0, 59, []);
      var hours :- Field(fields[1], "hour", 0, 23, []);
      var days :- Field(fields[2], "day of the month", 1, 31, []);
      var months :- Field(fields[3], "month", 1, 12, Months);
      var weekdays :- Field(fields[4], "day of the week", 0, 7, Weekdays);
      var everyDay, everyWeekday := fields[2][..1] == "*", fields[4][..1] == "*";
      if everyWeekday && !SomeDay(months, days) then
        Result<Schedule, string>.Failure("there is no such day in any of these months: " + fields[2] + " " + fields[3])
      else
        Success(Fields(minutes, hours, days, months, [weekdays[0] || weekdays[7]] + weekdays[1..7], fields[1][..1] == "*", everyDay, everyWeekday))
  }

  // February has 29 days in some years.
  predicate SomeDay(months: seq<bool>, days: seq<bool>)
    requires |months| == 13 && |days| == 32
  { exists m | 1 <= m <= 12 :: months[m] && SomeDayIn(days, Date.DaysInMonth(2024, m)) }

  predicate SomeDayIn(days: seq<bool>, last: nat)
    requires last < |days|
  { exists d | 1 <= d <= last :: days[d] }

  // "10-40/15" is Steps(10, 40, 15).
  datatype Steps = Steps(from: nat, to: nat, step: nat) {
    predicate Has(n: nat) { step > 0 && from <= n <= to && (n - from) % step == 0 }
  }

  function Field(text: string, what: string, least: nat, most: nat, names: seq<string>): (r: Result<seq<bool>, string>)
    requires least <= most
    ensures r.Success? ==> |r.value| == most + 1
  {
    var all :- StepsOf(Text.Split(text, ','), what, least, most, names, []);
    Success(seq(most + 1, n requires 0 <= n <= most => exists steps <- all :: steps.Has(n)))
  }

  function {:tailrecursion} StepsOf(parts: seq<string>, what: string, least: nat, most: nat, names: seq<string>, done: seq<Steps>): Result<seq<Steps>, string>
    decreases |parts|
  {
    if parts == [] then Success(done)
    else
      var steps :- OnePart(parts[0], what, least, most, names);
      StepsOf(parts[1..], what, least, most, names, done + [steps])
  }

  // *, 5, 1-5, */10, 10-40/15; 5/15 is from 5 on.
  function OnePart(text: string, what: string, least: nat, most: nat, names: seq<string>): Result<Steps, string> {
    var halves := Text.Split(text, '/');
    var ends := Text.Split(halves[0], '-');
    if |halves| > 2 || |ends| > 2 then Failure(what + ": " + Text.Printable(text) + " is not *, a number, from-to, or one of these with /step")
    else
      var from :- if halves[0] == "*" then Success(least) else Value(ends[0], what, least, most, names);
      var to :- if |ends| == 2 then Value(ends[1], what, least, most, names) else Success(if halves[0] == "*" || |halves| == 2 then most else from);
      if from > to then Failure(what + ": " + Text.Printable(halves[0]) + " goes backwards")
      else
        var step :- if |halves| == 1 then Success(1) else Number(halves[1], what + ", the step", 1, most);
        Success(Steps(from, to, step))
  }

  function Value(text: string, what: string, least: nat, most: nat, names: seq<string>): Result<nat, string> {
    var name := Text.ToUpperAscii(text);
    if name in names then (var i := IndexIn(names, name); Success(least + i)) else Number(text, what, least, most)
  }

  function IndexIn(names: seq<string>, name: string): (r: nat)
    requires name in names
    ensures r < |names| && names[r] == name
  { if names[0] == name then 0 else 1 + IndexIn(names[1..], name) }

  function Number(text: string, what: string, least: nat, most: nat): (r: Result<nat, string>)
    ensures r.Success? ==> least <= r.value <= most
  {
    match P.Nat(text)
    case Success(n) => if least <= n <= most then Success(n) else Failure(what + ": " + Text.Printable(text) + " is not between " + Format.Nat(least) + " and " + Format.Nat(most))
    case Failure(_) => Failure(what + ": " + Text.Printable(text) + " is no number")
  }
}
