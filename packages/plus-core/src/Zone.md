# Plus.Zone

What the clocks show in Madrid when it is noon in Tokyo. Pure Dafny. [Zones](../../plus-sys/src/Zones.md) finds the zones of the system by name.

```dafny
var madrid :- Zone.OfRule("CET-1CEST,M3.5.0,M10.5.0/3");     // the rule as in the variable TZ; or Zones.Load("Europe/Madrid")

madrid.Local(instant)              // the date and the time of day there, a Date.DateTime
madrid.Format(instant)             // "2026-07-01T14:00:00+02:00", which Date.ParseUnix reads
madrid.Offset(instant)             // 7200: seconds that the clocks are ahead of UTC
madrid.Period(instant)             // Period(7200, "CEST", isSummer := true)

madrid.At(local)                   // the instant at which the clocks show this
madrid.PlusDays(instant, 1)        // the same time of day tomorrow, which can be in 23 or 25 hours
```

Instants are milliseconds since 1970, as in [Date](Date.md) and `Plus.Clock`. `Zone.Utc` and `Zone.Fixed(5 * 3600 + 1800)` never change.

Twice a year a time of day is special, and `Instants(local)` says so: it has no instant when the clocks jumped over it, and two when they were set back. `At` takes the first of two, and of none the one as much later as the clocks jumped: 2:30 becomes 3:30.

Keep instants, or times with their offset, and not local times: only those are the same everywhere. For something in the future, as a meeting, keep the local time and the name of the zone, since a government can change the rule.

## Proved

| | Statement |
|---|---|
| `InstantsAreAll` | `Instants(local)` has exactly the instants at which the clocks show `local`, each once |
| `AtShows` | `At(local)` is one of them whenever there is one |

Tested next to `zoneinfo` of Python, with the files of the system.
