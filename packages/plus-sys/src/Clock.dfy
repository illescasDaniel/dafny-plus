// Plus.Clock: wall-clock time, monotonic time and sleeping.
// Thin externs (ClockExterns.cs). Nothing here can fail, so there is no error type.
module Plus.Clock {

  // A point in time: milliseconds since 1970-01-01T00:00:00Z, leap seconds not counted.
  datatype Instant = Instant(unixMilliseconds: int)
  {
    function UnixSeconds(): int { unixMilliseconds / 1000 }
  }

  // A reading of the monotonic clock. Only the difference between two readings means something.
  datatype Ticks = Ticks(nanoseconds: nat)

  function NanosecondsBetween(start: Ticks, end: Ticks): int {
    end.nanoseconds - start.nanoseconds
  }

  function MillisecondsBetween(start: Ticks, end: Ticks): int {
    NanosecondsBetween(start, end) / 1_000_000
  }

  // The current wall-clock time. It can jump when the system clock is adjusted: use Monotonic to
  // measure durations.
  method Now() returns (now: Instant) {
    var milliseconds := UnixMilliseconds();
    return Instant(milliseconds);
  }

  // A clock that never goes backwards and is not affected by system clock changes.
  method Monotonic() returns (ticks: Ticks) {
    var nanoseconds := MonotonicNanoseconds();
    return Ticks(nanoseconds);
  }

  // Suspends the program for at least this long.
  method {:extern "Plus.ClockExterns", "Sleep"} Sleep(milliseconds: nat)

  method {:extern "Plus.ClockExterns", "UnixMilliseconds"} UnixMilliseconds() returns (milliseconds: int)

  method {:extern "Plus.ClockExterns", "MonotonicNanoseconds"} {:axiom} MonotonicNanoseconds() returns (nanoseconds: nat)
}
