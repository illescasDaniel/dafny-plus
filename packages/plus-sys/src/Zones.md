# Plus.Zones

Time zones by name, from the files that Linux and macOS have of them. What one can do with a zone is in [Plus.Zone](../../plus-core/src/Zone.md).

```dafny
var madrid :- Zones.Load("Europe/Madrid");          // Failure when there is no such zone, or no such file here
var now := Clock.Now();
print madrid.Format(now.unixMilliseconds);          // 2026-07-01T14:00:00+02:00

var here := Zones.Here();                           // what TZ or /etc/localtime says; UTC when neither does
```

A name can come from a user: it is never a path to another file.

`TZ` can be a name, a rule such as `EST5EDT`, or the whole path of a file.

Windows has no such files, and `Here()` is UTC there; neither have some small container images. In both, bring the folder `zoneinfo` along, and name it in the variable `TZDIR`; in Debian and Alpine the package is `tzdata`.
