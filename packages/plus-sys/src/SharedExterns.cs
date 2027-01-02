// Externs of Plus.Shared (Shared.dfy).
namespace Plus {
  public static class SharedExterns {
    public static Plus.Shared.Cell<T> Create<T>(T initial) {
      return new Plus.Shared.Cell<T> { value = initial };
    }

    public static Plus.Shared.Lock NewLock() => new Plus.Shared.Lock();
  }
}

// The other half of the class Dafny generates for `Cell`.
namespace Plus.Shared {
  public partial class Cell<T> {
    private readonly object changing = new object();
    internal T value;
    private int waiting;   // threads in WaitUntil, under the lock: nobody else pays for them

    public T Read() {
      lock (changing) { return value; }
    }

    public R Update<R>(System.Func<T, _System._ITuple2<T, R>> step) {
      lock (changing) {
        var result = step(value);
        value = result.dtor__0;
        if (waiting > 0) { System.Threading.Monitor.PulseAll(changing); }
        return result.dtor__1;
      }
    }

    public void WaitUntil(System.Func<T, bool> p, System.Numerics.BigInteger milliseconds, out T found, out bool met) {
      long most = milliseconds > long.MaxValue ? long.MaxValue : (long)milliseconds;
      long start = System.Environment.TickCount64;
      lock (changing) {
        while (true) {
          found = value;
          met = p(found);
          if (met) { return; }
          long left = most - (System.Environment.TickCount64 - start);
          if (left <= 0) { return; }
          waiting++;
          try { System.Threading.Monitor.Wait(changing, (int)System.Math.Min(left, int.MaxValue)); } finally { waiting--; }
        }
      }
    }
  }

  // The lock of .NET that a thread can take again, and that only its holder can give back.
  public partial class Lock {
    private readonly object held = new object();

    public void Take() { System.Threading.Monitor.Enter(held); }

    public void GiveBack() {
      if (System.Threading.Monitor.IsEntered(held)) { System.Threading.Monitor.Exit(held); }
    }
  }
}
