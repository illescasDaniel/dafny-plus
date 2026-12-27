// Externs of Plus.Clock (Clock.dfy). Every method catches all exceptions.
namespace Plus {
  public static class ClockExterns {
    public static System.Numerics.BigInteger UnixMilliseconds() {
      return new System.Numerics.BigInteger(System.DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());
    }

    // Contract: the result is not negative.
    public static System.Numerics.BigInteger MonotonicNanoseconds() {
      var ticks = new System.Numerics.BigInteger(System.Diagnostics.Stopwatch.GetTimestamp());
      var nanoseconds = ticks * 1_000_000_000 / System.Diagnostics.Stopwatch.Frequency;
      return nanoseconds.Sign < 0 ? System.Numerics.BigInteger.Zero : nanoseconds;
    }

    public static void Sleep(System.Numerics.BigInteger milliseconds) {
      try {
        ConsoleExterns.FlushOutput();
        while (milliseconds.Sign > 0) {
          int step = milliseconds > int.MaxValue ? int.MaxValue : (int)milliseconds;
          System.Threading.Thread.Sleep(step);
          milliseconds -= step;
        }
      } catch (System.Exception) { }
    }
  }
}
