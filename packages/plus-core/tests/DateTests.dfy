module DateTests {
  import opened Std.Wrappers
  import Plus.Date

  method {:test} KnownTimes() {
    var known := [
      (0, "1970-01-01T00:00:00Z"), (951782400000, "2000-02-29T00:00:00Z"), (-1, "1969-12-31T23:59:59.999Z"),
      (1798363385007, "2026-12-27T09:23:05.007Z"), (-62135596800000, "0001-01-01T00:00:00Z"),
      (253402300799999, "9999-12-31T23:59:59.999Z"), (4107542400000, "2100-03-01T00:00:00Z")];
    for i := 0 to |known| {
      var (time, text) := known[i];
      expect Date.FormatUnix(time) == text, Date.FormatUnix(time);
      expect Date.ParseUnix(text) == Success(time), text;
    }
  }

  method {:test} Parsing() {
    var good := [
      ("2026-01-31T11:05:00.25+02:00", "2026-01-31T09:05:00.250Z"), ("2026-01-31t09:05:00z", "2026-01-31T09:05:00Z"),
      ("2026-01-31 00:00:00.123456789-00:30", "2026-01-31T00:30:00.123Z")];
    for i := 0 to |good| {
      var r := Date.ParseUnix(good[i].0);
      expect r.Success?, good[i].0;
      expect Date.FormatUnix(r.value) == good[i].1, Date.FormatUnix(r.value);
    }
    var bad := [
      ("2026-01-31T09:05:00", Date.Malformed), ("2026-01-31", Date.Malformed), ("", Date.Malformed),
      ("2026-01-31T09:05:00.Z", Date.Malformed), ("2026-01-31T09:05:00+0200", Date.Malformed),
      ("2026-1-31T09:05:00Z.", Date.Malformed), ("2025-02-29T00:00:00Z", Date.NoSuchTime),
      ("2026-01-31T24:00:00Z", Date.NoSuchTime), ("2026-13-01T00:00:00Z", Date.NoSuchTime)];
    for i := 0 to |bad| {
      expect Date.ParseUnix(bad[i].0) == Failure(bad[i].1), bad[i].0;
    }
    expect Date.ParseDate("2024-02-29") == Success(Date.Date.Date(2024, 2, 29));
    expect Date.DayOfWeek(Date.Date.Date(2026, 12, 27)) == 6;
  }

  // The first and the last day of every year up to 9999, and those around the end of February.
  method {:test} EveryYear() {
    for year := 1 to 10_000 {
      var days := [Date.Date.Date(year, 1, 1), Date.Date.Date(year, 2, 28), Date.Date.Date(year, 3, 1), Date.Date.Date(year, 12, 31)];
      for i := 0 to |days| {
        var text := Date.FormatDate(days[i]);
        expect Date.ParseDate(text) == Success(days[i]), text;
        expect Date.OfDays(Date.ToDays(days[i])) == days[i], text;
      }
    }
  }

  // FormatUnix has a faster way for the years 0 to 9999: what it writes is what the parts of the date say, and is read back.
  method {:test} TwoWays() {
    var time := -62_167_219_200_000 - 5 * Date.DayMilliseconds;   // before the year 0
    while time < 253_402_300_800_000 + 5 * Date.DayMilliseconds
      decreases 253_402_300_800_000 + 5 * Date.DayMilliseconds - time
    {
      var text := Date.FormatUnix(time);
      expect text == Date.FormatTime(Date.OfUnixMilliseconds(time)), text;
      expect Date.HasUsualYear(time) == (0 <= Date.OfUnixMilliseconds(time).date.year <= 9999), text;
      if Date.HasUsualYear(time) && time >= -62_135_596_800_000 { expect Date.ParseUnix(text) == Success(time), text; }
      time := time + 1_234_567_891;
    }
  }
}
