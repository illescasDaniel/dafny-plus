# Plus.Date

Calendar dates and times of day in UTC, and their ISO 8601 / RFC 3339 text. Pure and verified.

```dafny
import Plus.Date

Date.FormatUnix(1798363385007)                    // "2026-12-27T09:23:05.007Z"
Date.ParseUnix("2026-12-27T11:23:05+02:00")       // Success(1798363385000)
Date.OfUnixMilliseconds(0)                        // DateTime(Date(1970, 1, 1), 0, 0, 0, 0)
Date.ParseDate("2025-02-29")                      // Failure(NoSuchTime)
Date.DayOfWeek(Date.Date.Date(2026, 12, 27))      // 6, Sunday (0 is Monday)
```

Times are milliseconds since 1970, as in `Plus.Clock`: `Date.FormatUnix(now.unixMilliseconds)`.

| Proved | |
|---|---|
| `OfDays`, `OfDaysToDays` | days since 1970 and valid dates convert back and forth, for every year |
| `OfUnixMilliseconds`, `OfUnixToUnix` | the same for milliseconds and valid date-times |
| `ParseFormatUnix` | `ParseUnix(FormatUnix(t)) == Success(t)` for every `t` in the years 0000 to 9999 |

- `ParseUnix` wants an offset (`Z`, `+02:00`): without one nobody can tell when the time was. Digits beyond the
  millisecond are dropped, and a leap second (`:60`) is `NoSuchTime`, since Unix time has none.
- Local time is in [Zone](Zone.md). Not here: other formats.

Tested by `tests/DateTests.dfy`.
