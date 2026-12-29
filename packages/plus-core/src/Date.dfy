// Plus.Date: calendar dates and times of day in UTC, and their ISO 8601 / RFC 3339 text.
// Pure and verified: days and dates, and milliseconds and date-times, convert back and forth exactly.
// The Gregorian calendar is used for all years, also before 1582; there are no leap seconds.
module Plus.Date {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Parse_ = Parse

  datatype Date = Date(year: int, month: int, day: int)
  {
    predicate Valid() {
      1 <= month <= 12 && 1 <= day <= DaysInMonth(year, month)
    }
  }

  datatype DateTime = DateTime(date: Date, hour: int, minute: int, second: int, millisecond: int)
  {
    predicate Valid() {
      date.Valid() && 0 <= hour < 24 && 0 <= minute < 60 && 0 <= second < 60 && 0 <= millisecond < 1000
    }
  }

  datatype Error =
    // Not written as YYYY-MM-DD, or as YYYY-MM-DDTHH:MM:SS[.fraction](Z|+HH:MM|-HH:MM).
    | Malformed
    // Written well, but there is no such day or time: 2025-02-29, 25:00.
    | NoSuchTime

  // ---------------------------------------------------------------- the calendar

  predicate IsLeapYear(year: int) {
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  }

  function DaysInMonth(year: int, month: int): int {
    if month == 2 then (if IsLeapYear(year) then 29 else 28)
    else if month == 4 || month == 6 || month == 9 || month == 11 then 30
    else 31
  }

  // Days from 0001-01-01 to the first day of the year; negative for earlier years.
  function DaysBeforeYear(year: int): int {
    var y := year - 1;
    365 * y + y / 4 - y / 100 + y / 400
  }

  // Days from the first day of the year to the first day of the month.
  function DaysBeforeMonth(year: int, month: int): int
    decreases month
  {
    if month <= 1 then 0 else DaysBeforeMonth(year, month - 1) + DaysInMonth(year, month - 1)
  }

  // DaysBeforeYear(1970)
  const EpochDays := 719162

  // Days since 1970-01-01.
  function ToDays(date: Date): int {
    DaysBeforeYear(date.year) + DaysBeforeMonth(date.year, date.month) + date.day - 1 - EpochDays
  }

  lemma YearLength(year: int)
    ensures DaysBeforeYear(year + 1) - DaysBeforeYear(year) == DaysBeforeMonth(year, 13)
    ensures DaysBeforeMonth(year, 13) == if IsLeapYear(year) then 366 else 365
  {
    var y := year - 1;
    assert (y + 1) / 4 - y / 4 == if year % 4 == 0 then 1 else 0;
    assert (y + 1) / 100 - y / 100 == if year % 100 == 0 then 1 else 0;
    assert (y + 1) / 400 - y / 400 == if year % 400 == 0 then 1 else 0;
    MonthTable(year);
  }

  lemma MonthTable(year: int)
    ensures var f := if IsLeapYear(year) then 1 else 0;
            && DaysBeforeMonth(year, 1) == 0 && DaysBeforeMonth(year, 2) == 31
            && DaysBeforeMonth(year, 3) == 59 + f && DaysBeforeMonth(year, 4) == 90 + f
            && DaysBeforeMonth(year, 5) == 120 + f && DaysBeforeMonth(year, 6) == 151 + f
            && DaysBeforeMonth(year, 7) == 181 + f && DaysBeforeMonth(year, 8) == 212 + f
            && DaysBeforeMonth(year, 9) == 243 + f && DaysBeforeMonth(year, 10) == 273 + f
            && DaysBeforeMonth(year, 11) == 304 + f && DaysBeforeMonth(year, 12) == 334 + f
            && DaysBeforeMonth(year, 13) == 365 + f
  {}

  function Distance(days: int, year: int): nat {
    var d := days - DaysBeforeYear(year);
    if d < 0 then -d else d
  }

  // The year that contains the day, looking from `guess`. The guess decides only how long it takes.
  function YearFrom(days: int, guess: int): (year: int)
    ensures DaysBeforeYear(year) <= days < DaysBeforeYear(year + 1)
    decreases Distance(days, guess)
  {
    YearLength(guess);
    YearLength(guess - 1);
    if days < DaysBeforeYear(guess) then
      if days >= DaysBeforeYear(guess - 1) then guess - 1 else YearFrom(days, guess - 1)
    else if days >= DaysBeforeYear(guess + 1) then YearFrom(days, guess + 1)
    else guess
  }

  // The month that contains a day of the year, at or after `month`.
  function MonthFrom(year: int, days: int, month: int): (r: int)
    requires 1 <= month <= 12 && DaysBeforeMonth(year, month) <= days < DaysBeforeMonth(year, 13)
    ensures month <= r <= 12 && DaysBeforeMonth(year, r) <= days < DaysBeforeMonth(year, r + 1)
    decreases 12 - month
  {
    if month == 12 || days < DaysBeforeMonth(year, month + 1) then month else MonthFrom(year, days, month + 1)
  }

  // The date that is `days` after 1970-01-01.
  function OfDays(days: int): (date: Date)
    ensures date.Valid() && ToDays(date) == days
  {
    SearchedDate(days)
  } by method {
    if -EpochDays <= days <= 3_652_058 - EpochDays {   // the years 1 to 9999
      var year, month, day := SmallOfDays((days + EpochDays) as uint32);
      return Date(year as int, month as int, day as int);
    } else {
      date := SearchedDate(days);
    }
  }

  function SearchedDate(days: int): (date: Date)
    ensures date.Valid() && ToDays(date) == days
  {
    var n := days + EpochDays;
    var year := YearFrom(n, n * 400 / 146097 + 1);
    YearLength(year);
    var inYear := n - DaysBeforeYear(year);
    var month := MonthFrom(year, inYear, 1);
    Date(year, month, inYear - DaysBeforeMonth(year, month) + 1)
  }

  // SearchedDate in machine integers. `n` counts from 0001-01-01.
  method SmallOfDays(n: uint32) returns (year: uint32, month: uint32, day: uint32)
    requires n <= 3_652_058
    ensures 1 <= year <= 9999 && month <= 12 && day <= 31
    ensures Date(year as int, month as int, day as int) == SearchedDate(n as int - EpochDays)
  {
    year := n * 400 / 146097 + 1;   // it, or one beside it
    while n < SmallDaysBeforeYear(year)
      invariant 1 <= year <= 9999
    {
      year := year - 1;
    }
    while n >= SmallDaysBeforeYear(year + 1)
      invariant 1 <= year <= 9999 && SmallDaysBeforeYear(year) <= n
      decreases 9999 - year
    {
      year := year + 1;
    }
    YearLength(year as int);
    MonthTable(year as int);
    month := 1;
    var before: uint32, left := 0, n - SmallDaysBeforeYear(year);
    var length := 31;
    while left - before >= length
      invariant 1 <= month <= 12 && before <= left < 366
      invariant left as int < DaysBeforeMonth(year as int, 13)
      invariant before as int == DaysBeforeMonth(year as int, month as int)
      invariant length as int == DaysInMonth(year as int, month as int)
      decreases 12 - month
    {
      assert month < 12;
      month, before := month + 1, before + length;
      length := if month == 2 then (if year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) then 29 else 28)
                else if month == 4 || month == 6 || month == 9 || month == 11 then 30 else 31;
    }
    day := left - before + 1;
    ghost var date := Date(year as int, month as int, day as int);
    assert date.Valid() && ToDays(date) + EpochDays == n as int;
    SameDate(date, SearchedDate(n as int - EpochDays));
  }

  function SmallDaysBeforeYear(year: uint32): (days: uint32)
    requires 1 <= year <= 10_001
    ensures days as int == DaysBeforeYear(year as int)
  {
    var y := year - 1;
    365 * y + y / 4 - y / 100 + y / 400
  }

  lemma LaterYears(a: int, b: int)
    requires a < b
    ensures DaysBeforeYear(a + 1) <= DaysBeforeYear(b)
    decreases b - a
  {
    if a + 1 < b {
      YearLength(b - 1);
      LaterYears(a, b - 1);
    }
  }

  lemma LaterMonths(year: int, a: int, b: int)
    requires 1 <= a < b
    ensures DaysBeforeMonth(year, a + 1) <= DaysBeforeMonth(year, b)
    decreases b
  {
    if a + 1 < b {
      LaterMonths(year, a, b - 1);
    }
  }

  lemma InsideYear(date: Date)
    requires date.Valid()
    ensures DaysBeforeYear(date.year) <= ToDays(date) + EpochDays < DaysBeforeYear(date.year + 1)
    ensures DaysBeforeMonth(date.year, date.month) >= 0
  {
    YearLength(date.year);
    MonthTable(date.year);
  }

  // OfDays undoes ToDays.
  lemma OfDaysToDays(date: Date)
    requires date.Valid()
    ensures OfDays(ToDays(date)) == date
  {
    SameDate(date, OfDays(ToDays(date)));
  }

  // Different dates are different days.
  lemma SameDate(date: Date, other: Date)
    requires date.Valid() && other.Valid() && ToDays(date) == ToDays(other)
    ensures date == other
  {
    InsideYear(date);
    InsideYear(other);
    if other.year < date.year { LaterYears(other.year, date.year); }
    if date.year < other.year { LaterYears(date.year, other.year); }
    var year := date.year;
    assert other.year == year;
    if other.month < date.month { LaterMonths(year, other.month, date.month); }
    if date.month < other.month { LaterMonths(year, date.month, other.month); }
  }

  // 0 is Monday, 6 is Sunday.
  function DayOfWeek(date: Date): (d: int)
    ensures 0 <= d < 7
  {
    (ToDays(date) + 3) % 7
  }

  // ---------------------------------------------------------------- times

  const DayMilliseconds := 86_400_000

  // Milliseconds since 1970-01-01T00:00:00Z, as in Plus.Clock.Instant.
  function ToUnixMilliseconds(t: DateTime): int {
    ToDays(t.date) * DayMilliseconds + ((t.hour * 60 + t.minute) * 60 + t.second) * 1000 + t.millisecond
  }

  function OfUnixMilliseconds(milliseconds: int): (t: DateTime)
    ensures t.Valid() && ToUnixMilliseconds(t) == milliseconds
  {
    var inDay := milliseconds % DayMilliseconds;
    var seconds := inDay / 1000;
    DateTime(OfDays(milliseconds / DayMilliseconds), seconds / 3600, seconds / 60 % 60, seconds % 60, inDay % 1000)
  }

  lemma OfUnixToUnix(t: DateTime)
    requires t.Valid()
    ensures OfUnixMilliseconds(ToUnixMilliseconds(t)) == t
  {
    var inDay := ((t.hour * 60 + t.minute) * 60 + t.second) * 1000 + t.millisecond;
    assert 0 <= inDay < DayMilliseconds;
    assert (ToDays(t.date) * DayMilliseconds + inDay) / DayMilliseconds == ToDays(t.date);
    OfDaysToDays(t.date);
  }

  // ---------------------------------------------------------------- text

  function Digits(n: int, width: nat): string {
    if n < 0 then "-" + Digits_(-n, width) else Digits_(n, width)
  }

  function Digits_(n: nat, width: nat): string {
    var text := Format.Nat(n);
    if |text| >= width then text else seq(width - |text|, _ => '0') + text
  }

  // "2026-01-31". Years beyond 9999 get more digits, and years before 0 a minus sign.
  function FormatDate(date: Date): string {
    Digits(date.year, 4) + "-" + Digits(date.month, 2) + "-" + Digits(date.day, 2)
  }

  // "2026-01-31T09:05:00Z", with milliseconds only when there are any: "2026-01-31T09:05:00.250Z".
  function FormatTime(t: DateTime): (s: string) {
    FormatDate(t.date) + "T" + Digits(t.hour, 2) + ":" + Digits(t.minute, 2) + ":" + Digits(t.second, 2)
    + (if t.millisecond == 0 then "" else "." + Digits(t.millisecond, 3)) + "Z"
  } by method {
    if !t.Valid() || t.date.year < 0 || t.date.year > 9999 {
      return FormatDate(t.date) + "T" + Digits(t.hour, 2) + ":" + Digits(t.minute, 2) + ":" + Digits(t.second, 2)
        + (if t.millisecond == 0 then "" else "." + Digits(t.millisecond, 3)) + "Z";
    }
    s := WriteTime(t.date.year as uint32, t.date.month as uint32, t.date.day as uint32,
                   t.hour as uint32, t.minute as uint32, t.second as uint32, t.millisecond as uint32);
  }

  // FormatTime in machine integers.
  method WriteTime(year: uint32, month: uint32, day: uint32, hour: uint32, minute: uint32, second: uint32, millisecond: uint32)
    returns (s: string)
    requires year <= 9999 && month < 100 && day < 100 && hour < 100 && minute < 100 && second < 100 && millisecond < 1000
    ensures s == FormatTime(DateTime(Date(year as int, month as int, day as int), hour as int, minute as int, second as int, millisecond as int))
  {
    Sizes();
    ghost var date := Date(year as int, month as int, day as int);
    var out := new Buffer<char>(32);
    PutDigits(out, year, 4);
    PutPart(out, '-', month, 2);
    PutPart(out, '-', day, 2);
    assert out.all == FormatDate(date);
    PutPart(out, 'T', hour, 2);
    PutPart(out, ':', minute, 2);
    PutPart(out, ':', second, 2);
    if millisecond != 0 { PutPart(out, '.', millisecond, 3); }
    out.Put('Z');
    s := out.Contents();
  }

  method PutPart(out: Buffer<char>, mark: char, n: uint32, width: uint32)
    requires out.Valid() && 2 <= width <= 4 && n as nat < Parse_.Power(10, width as nat)
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own()))
    ensures out.all == old(out.all) + [mark] + Digits(n as nat, width as nat)
  {
    out.Put(mark);
    PutDigits(out, n, width);
  }

  // Writes Digits(n, width), for up to four digits.
  method PutDigits(out: Buffer<char>, n: uint32, width: uint32)
    requires out.Valid() && 2 <= width <= 4 && n as nat < Parse_.Power(10, width as nat)
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Digits(n as nat, width as nat)
  {
    ghost var all := n as nat;
    Sizes();
    Format.FixedInOfNatIn(all, width as nat, 10);
    assert Digits(all, width as nat) == Format.FixedIn(all, width as nat, 10);
    FourDigits(all);
    if width == 4 { out.Put(Format.Digit((n / 1000 % 10) as uint64)); }
    if width >= 3 { out.Put(Format.Digit((n / 100 % 10) as uint64)); }
    out.Put(Format.Digit((n / 10 % 10) as uint64));
    out.Put(Format.Digit((n % 10) as uint64));
  }

  lemma FourDigits(n: nat)
    ensures Format.FixedIn(n, 2, 10) == [Format.DigitChar(n / 10 % 10), Format.DigitChar(n % 10)]
    ensures Format.FixedIn(n, 3, 10) == [Format.DigitChar(n / 100 % 10)] + Format.FixedIn(n, 2, 10)
    ensures Format.FixedIn(n, 4, 10) == [Format.DigitChar(n / 1000 % 10)] + Format.FixedIn(n, 3, 10)
  {
    var a, b, c := n / 10, n / 100, n / 1000;
    assert a / 10 == b && b / 10 == c;
    assert Format.FixedIn(c, 1, 10) == Format.FixedIn(c / 10, 0, 10) + [Format.DigitChar(c % 10)];
    assert Format.FixedIn(b, 1, 10) == Format.FixedIn(b / 10, 0, 10) + [Format.DigitChar(b % 10)];
    assert Format.FixedIn(a, 1, 10) == Format.FixedIn(a / 10, 0, 10) + [Format.DigitChar(a % 10)];
    assert Format.FixedIn(b, 2, 10) == Format.FixedIn(c, 1, 10) + [Format.DigitChar(b % 10)];
    assert Format.FixedIn(a, 2, 10) == Format.FixedIn(b, 1, 10) + [Format.DigitChar(a % 10)];
    assert Format.FixedIn(a, 3, 10) == Format.FixedIn(b, 2, 10) + [Format.DigitChar(a % 10)];
  }

  // The text of a number of milliseconds since 1970: FormatUnix(0) is "1970-01-01T00:00:00Z".
  function FormatUnix(milliseconds: int): (s: string) {
    FormatTime(OfUnixMilliseconds(milliseconds))
  } by method {
    if !IsSmall(milliseconds) { return FormatTime(OfUnixMilliseconds(milliseconds)); }
    var all := (milliseconds + EpochDays * DayMilliseconds) as uint64;   // from 0001-01-01 on
    var days, inDay := all / 86_400_000, all % 86_400_000;
    assert milliseconds == (days as int - EpochDays) * DayMilliseconds + inDay as int;
    assert days as int - EpochDays == milliseconds / DayMilliseconds && inDay as int == milliseconds % DayMilliseconds;
    var year, month, day := SmallOfDays(days as uint32);
    var seconds := inDay / 1000;
    s := WriteTime(year, month, day, (seconds / 3600) as uint32, (seconds / 60 % 60) as uint32, (seconds % 60) as uint32, (inDay % 1000) as uint32);
  }

  // Times in the years 1 to 9999.
  predicate IsSmall(milliseconds: int) {
    -62_135_596_800_000 <= milliseconds < 253_402_300_800_000
  }

  // The number that `count` digits at `i` stand for.
  function NumberAt(s: string, i: nat, count: nat): (r: Option<nat>)
    decreases count
  {
    if i + count > |s| then None
    else if count == 0 then Some(0)
    else
      var before :- NumberAt(s, i, count - 1);
      var last := s[i + count - 1];
      if Parse_.IsDigit(last) then Some(10 * before + Parse_.DigitValue(last)) else None
  } by method {
    if i + count > |s| { return None; }
    if count > 8 {
      var before := NumberAt(s, i, count - 1);
      var last := s[i + count - 1];
      return if before.Some? && Parse_.IsDigit(last) then Some(10 * before.value + Parse_.DigitValue(last)) else None;
    }
    var length := Size(s);
    var at, k: uint32, n: uint32 := i as uint32, 0, 0;
    ghost var most: uint32 := 1;
    while k < count as uint32
      invariant k as nat <= count && NumberAt(s, i, k as nat) == Some(n as nat)
      invariant n < most && most as nat == [1, 10, 100, 1000, 10_000, 100_000, 1_000_000, 10_000_000, 100_000_000][k]
    {
      var c := s[at + k];
      if !Parse_.IsDigit(c) {
        NotANumber(s, i, k as nat + 1, count);
        return None;
      }
      n, most, k := 10 * n + Parse_.SmallDigit(c), 10 * most, k + 1;
    }
    return Some(n as nat);
  }

  lemma NotANumber(s: string, i: nat, part: nat, count: nat)
    requires part <= count && i + count <= |s| && NumberAt(s, i, part).None?
    ensures NumberAt(s, i, count).None?
    decreases count - part
  {
    if part < count { NotANumber(s, i, part, count - 1); }
  }

  predicate IsAt(s: string, i: nat, c: char) {
    i < |s| && s[i] == c
  }

  function DateAt(s: string): Result<Date, Error> {
    match (NumberAt(s, 0, 4), NumberAt(s, 5, 2), NumberAt(s, 8, 2))
    case (Some(year), Some(month), Some(day)) =>
      if !IsAt(s, 4, '-') || !IsAt(s, 7, '-') then Failure(Malformed)
      else
        var date := Date(year, month, day);
        if date.Valid() then Success(date) else Failure(NoSuchTime)
    case _ => Failure(Malformed)
  }

  // "2026-01-31", years 0000 to 9999.
  function ParseDate(s: string): (r: Result<Date, Error>)
    ensures r.Success? ==> r.value.Valid()
  {
    if |s| != 10 then Failure(Malformed) else DateAt(s)
  }

  // Where the digits from `i` on end.
  function DigitsEnd(s: string, i: nat): (end: nat)
    requires i <= |s|
    ensures i <= end <= |s|
    decreases |s| - i
  {
    if i < |s| && Parse_.IsDigit(s[i]) then DigitsEnd(s, i + 1) else i
  }

  // Minutes east of UTC, from "Z" or "+02:00".
  function OffsetAt(s: string, i: nat): Result<int, Error> {
    if i + 1 == |s| && (s[i] == 'Z' || s[i] == 'z') then Success(0)
    else if i + 6 != |s| || !(s[i] == '+' || s[i] == '-') || s[i + 3] != ':' then Failure(Malformed)
    else
      match (NumberAt(s, i + 1, 2), NumberAt(s, i + 4, 2))
      case (Some(hours), Some(minutes)) =>
        if hours > 23 || minutes > 59 then Failure(NoSuchTime)
        else
          var east: int := hours * 60 + minutes;
          Success(if s[i] == '-' then -east else east)
      case _ => Failure(Malformed)
  }

  // Milliseconds since 1970 of an RFC 3339 time: "2026-01-31T09:05:00Z", "2026-01-31T11:05:00.25+02:00".
  // Digits of the second beyond milliseconds are dropped. A time without an offset is Malformed: nobody
  // can tell when it was. The leap second :60 is NoSuchTime.
  function ParseUnix(s: string): Result<int, Error> {
    if |s| < 20 || !(s[10] in "Tt ") || s[13] != ':' || s[16] != ':' then Failure(Malformed)
    else
      var fractionEnd := if s[19] == '.' then DigitsEnd(s, 20) else 19;
      if fractionEnd == 20 then Failure(Malformed)
      else
        match (DateAt(s), NumberAt(s, 11, 2), NumberAt(s, 14, 2), NumberAt(s, 17, 2), OffsetAt(s, fractionEnd))
        case (Failure(error), _, _, _, _) => Failure(error)
        case (_, _, _, _, Failure(error)) => Failure(error)
        case (Success(date), Some(hour), Some(minute), Some(second), Success(offset)) =>
          var millisecond := if fractionEnd == 19 then 0 else MillisecondsOf(s[20..fractionEnd]);
          var t := DateTime(date, hour, minute, second, millisecond);
          if t.Valid() then Success(ToUnixMilliseconds(t) - offset * 60_000) else Failure(NoSuchTime)
        case _ => Failure(Malformed)
  }

  // "25" is 250.
  function MillisecondsOf(fraction: string): int {
    match NumberAt(fraction + "00", 0, 3)
    case Some(n) => n
    case None => 0
  }

  // Times in the years 0000 to 9999: those that FormatUnix writes in the form that everybody reads.
  predicate HasUsualYear(milliseconds: int) {
    0 <= OfUnixMilliseconds(milliseconds).date.year <= 9999
  } by method {
    if IsSmall(milliseconds) {
      SmallHasUsualYear(milliseconds);
      return true;
    }
    return 0 <= OfUnixMilliseconds(milliseconds).date.year <= 9999;
  }

  lemma SmallHasUsualYear(milliseconds: int)
    requires IsSmall(milliseconds)
    ensures HasUsualYear(milliseconds)
  {
    var t := OfUnixMilliseconds(milliseconds);
    var days := milliseconds / DayMilliseconds;
    assert 0 <= days + EpochDays <= 3_652_058;
    InsideYear(t.date);
    if t.date.year < 1 { LaterYears(t.date.year, 1); }
    if t.date.year > 9999 { LaterYears(9999, t.date.year); }
  }

  // ---------------------------------------------------------------- there and back

  lemma ParseFormatUnix(milliseconds: int)
    requires HasUsualYear(milliseconds)
    ensures ParseUnix(FormatUnix(milliseconds)) == Success(milliseconds)
  {
    var t := OfUnixMilliseconds(milliseconds);
    var s := FormatUnix(milliseconds);
    FormattedTime(t);
    if t.millisecond != 0 {
      FormattedFraction(t);
    }
  }

  // What FormatTime writes, as Layout takes it apart: all up to the seconds, and the rest.
  lemma FormattedInTwo(t: DateTime)
    ensures FormatTime(t) == Digits(t.date.year, 4) + "-" + Digits(t.date.month, 2) + "-" + Digits(t.date.day, 2)
                             + "T" + Digits(t.hour, 2) + ":" + Digits(t.minute, 2) + ":" + Digits(t.second, 2)
                             + ((if t.millisecond == 0 then "" else "." + Digits(t.millisecond, 3)) + "Z")
  {
    hide *;
    reveal FormatTime, FormatDate;
    InTwo(FormatDate(t.date) + "T" + Digits(t.hour, 2) + ":" + Digits(t.minute, 2) + ":" + Digits(t.second, 2),
          if t.millisecond == 0 then "" else "." + Digits(t.millisecond, 3), "Z");
  }

  lemma InTwo(a: string, b: string, c: string)
    ensures a + b + c == a + (b + c)
  {}

  // What FormatTime writes, field by field.
  lemma FormattedTime(t: DateTime)
    requires t.Valid() && 0 <= t.date.year <= 9999
    ensures var s := FormatTime(t);
      && |s| == (if t.millisecond == 0 then 20 else 24)
      && DateAt(s) == Success(t.date) && NumberAt(s, 11, 2) == Some(t.hour)
      && NumberAt(s, 14, 2) == Some(t.minute) && NumberAt(s, 17, 2) == Some(t.second)
      && s[10] == 'T' && s[13] == ':' && s[16] == ':' && (t.millisecond == 0 ==> s[19] == 'Z')
  {
    var s := FormatTime(t);
    var end := (if t.millisecond == 0 then "" else "." + Digits(t.millisecond, 3)) + "Z";
    FormattedInTwo(t);
    hide FormatTime, FormatDate, Digits_;
    Sizes();
    DigitsAreDigits(t.date.year, 4);
    DigitsAreDigits(t.date.month, 2);
    DigitsAreDigits(t.date.day, 2);
    DigitsAreDigits(t.hour, 2);
    DigitsAreDigits(t.minute, 2);
    DigitsAreDigits(t.second, 2);
    DigitsAreDigits(t.millisecond, 3);
    Layout(Digits(t.date.year, 4), Digits(t.date.month, 2), Digits(t.date.day, 2), Digits(t.hour, 2),
           Digits(t.minute, 2), Digits(t.second, 2), end);
    NumberAtDigits(s, 0, t.date.year, 4);
    NumberAtDigits(s, 5, t.date.month, 2);
    NumberAtDigits(s, 8, t.date.day, 2);
    NumberAtDigits(s, 11, t.hour, 2);
    NumberAtDigits(s, 14, t.minute, 2);
    NumberAtDigits(s, 17, t.second, 2);
  }

  lemma FormattedFraction(t: DateTime)
    requires t.Valid() && 0 <= t.date.year <= 9999 && t.millisecond != 0
    ensures var s := FormatTime(t);
      |s| == 24 && s[19] == '.' && s[23] == 'Z' && DigitsEnd(s, 20) == 23 && MillisecondsOf(s[20..23]) == t.millisecond
  {
    var s, digits := FormatTime(t), Digits(t.millisecond, 3);
    FormattedInTwo(t);
    hide FormatTime, FormatDate, Digits_;
    Sizes();
    DigitsAreDigits(t.date.year, 4);
    DigitsAreDigits(t.date.month, 2);
    DigitsAreDigits(t.date.day, 2);
    DigitsAreDigits(t.hour, 2);
    DigitsAreDigits(t.minute, 2);
    DigitsAreDigits(t.second, 2);
    DigitsAreDigits(t.millisecond, 3);
    var end := "." + digits + "Z";
    Layout(Digits(t.date.year, 4), Digits(t.date.month, 2), Digits(t.date.day, 2), Digits(t.hour, 2),
           Digits(t.minute, 2), Digits(t.second, 2), end);
    assert s[19..] == end;
    assert s[20..23] == end[1..4] == digits;
    assert s[19] == end[0] && s[23] == end[4];
    assert digits[0] in digits && digits[1] in digits && digits[2] in digits;
    assert s[20] == digits[0] && s[21] == digits[1] && s[22] == digits[2];
    assert DigitsEnd(s, 23) == 23;
    assert DigitsEnd(s, 22) == 23;
    assert DigitsEnd(s, 21) == 23;
    var padded := digits + "00";
    assert padded[0..3] == digits;
    NumberAtDigits(padded, 0, t.millisecond, 3);
  }

  // Where the parts of a time are.
  lemma Layout(year: string, month: string, day: string, hour: string, minute: string, second: string, end: string)
    requires |year| == 4 && |month| == |day| == |hour| == |minute| == |second| == 2
    ensures var s := year + "-" + month + "-" + day + "T" + hour + ":" + minute + ":" + second + end;
      && |s| == 19 + |end| && s[0..4] == year && s[5..7] == month && s[8..10] == day && s[11..13] == hour
      && s[14..16] == minute && s[17..19] == second && s[19..] == end
      && s[4] == '-' && s[7] == '-' && s[10] == 'T' && s[13] == ':' && s[16] == ':'
  {}

  lemma Sizes()
    ensures Parse_.Power(10, 2) == 100 && Parse_.Power(10, 3) == 1000 && Parse_.Power(10, 4) == 10000
  {
    assert Parse_.Power(10, 1) == 10 * Parse_.Power(10, 0);
    assert Parse_.Power(10, 2) == 10 * Parse_.Power(10, 1);
    assert Parse_.Power(10, 3) == 10 * Parse_.Power(10, 2);
    assert Parse_.Power(10, 4) == 10 * Parse_.Power(10, 3);
  }

  lemma DigitsAreDigits(n: nat, width: nat)
    requires n < Parse_.Power(10, width) && width > 0
    ensures |Digits(n, width)| == width && forall c <- Digits(n, width) :: Parse_.IsDigit(c)
  {
    Format.FixedInOfNatIn(n, width, 10);
    assert Digits(n, width) == Format.FixedIn(n, width, 10);
    assert forall c <- Digits(n, width) :: Parse_.IsDigitIn(c, 10);
  }

  lemma NumberAtDigits(s: string, i: nat, n: nat, width: nat)
    requires n < Parse_.Power(10, width) && width > 0
    requires i + width <= |s| && s[i..i + width] == Digits(n, width)
    ensures NumberAt(s, i, width) == Some(n)
  {
    Format.FixedInOfNatIn(n, width, 10);
    assert Digits(n, width) == Format.FixedIn(n, width, 10);
    Format.ValueOfFixedIn(n, width, 10);
    NumberAtIsValue(s, i, width, Digits(n, width));
  }

  lemma NumberAtIsValue(s: string, i: nat, count: nat, digits: string)
    requires i + count <= |s| && s[i..i + count] == digits
    requires forall c <- digits :: Parse_.IsDigitIn(c, 10)
    ensures NumberAt(s, i, count) == Some(Parse_.ValueIn(digits, 10))
  {
    if count > 0 {
      var last := digits[count - 1];
      assert s[i + count - 1] == last;
      assert last in digits && Parse_.IsDigitIn(last, 10);
      assert s[i..i + (count - 1)] == digits[..count - 1];
      NumberAtIsValue(s, i, count - 1, digits[..count - 1]);
    }
  }

  function Describe(error: Error): string {
    match error
    case Malformed => "must be a time such as 2026-01-31T09:05:00Z"
    case NoSuchTime => "is not a time that exists"
  }
}
