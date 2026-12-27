# Plus.Clock

Wall-clock time, monotonic time and sleeping. Externs in `ClockExterns.cs`.

```dafny
import Plus.Clock

var now := Clock.Now();                  // Instant(unixMilliseconds: int)
var start := Clock.Monotonic();          // Ticks(nanoseconds: nat)
Clock.Sleep(250);                        // milliseconds
var end := Clock.Monotonic();
var elapsed := Clock.MillisecondsBetween(start, end);   // also NanosecondsBetween
```

- `Now` can jump when the system clock is adjusted; measure durations with `Monotonic`.
- `Ticks` has no defined origin: only differences mean something. That the clock does not go
  backwards is documented but **not** part of the verified contract.
- `Sleep` flushes standard output first, so progress messages appear before the wait.
- Nothing here fails, so there is no error type.

Trusted contract (`{:axiom}` on the extern): `MonotonicNanoseconds` returns a `nat`.

Not here yet: calendar dates and formatting (the bundled `Std.DateTime` is a candidate to build on).

Tested by `tests/SysTests.dfy`.
