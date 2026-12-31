# Plus.Cron

When something is to be done again and again, as the program `cron` of Unix says it. Pure Dafny. [Jobs](../../plus-db/src/Jobs.md) does things at these times.

```dafny
var weekdays :- Cron.Parse("30 2 * * MON-FRI");           // 2:30 on Monday to Friday
Cron.Next(weekdays, now, madrid)                          // Some(instant): the first one after `now`, by the clocks of Madrid

Cron.Daily(8, 15)   Cron.Hourly()   Cron.Weekly(1, 9)   Cron.Monthly(1, 0)          // without text, and without a failure
```

Five fields: minute, hour, day of the month, month, day of the week. Each is `*`, a number, `9-17`, one of these with a step, `*/15`, or several with commas. `JAN` and `MON` are names, Sunday is 0 and 7.
Or one of `@hourly`, `@daily`, `@weekly`, `@monthly`, `@yearly`. A failure says what is wrong: `hour: 25 is not between 0 and 23`. Days that never come, as `0 0 31 2 *`, are a failure too.

As in `cron`:

- When the day of the month and that of the week are both given, one of them is enough: `0 0 13 * FRI` is each 13th and each Friday.
- When the clocks change: `30 2 * * *` is done once, half an hour after three on the day without 2:30, and only the first time when 2:30 is there twice. With a `*` for the hour, `*/10 * * * *` is every ten minutes, whatever the clocks do.

Zones are those of [Zone](Zone.md); without one it is UTC.

## Proved

| | Statement |
|---|---|
| `Next` | what it gives is a time of the schedule, later than `after`, and there is none in between |
| `Next` is `None` | there is no time for more than eight years |

Tested with 2400 random schedules in zones with summer time, next to a search that looks at each minute.
