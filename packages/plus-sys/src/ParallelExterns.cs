// Externs of Plus.Parallel (Parallel.dfy).
namespace Plus {
  public static class ParallelExterns {
    private const int StackBytes = 64 * 1024 * 1024;   // for functions that call themselves deeply; only what is used takes memory

    public static Dafny.ISequence<R> Map<T, R>(Dafny.ISequence<T> xs, System.Func<T, R> f, System.Numerics.BigInteger threads) {
      return Each(Interop.Read(xs), f, threads);
    }

    public static Dafny.ISequence<R> Run<R>(Dafny.ISequence<Plus.Parallel.Task<R>> tasks, System.Numerics.BigInteger threads) {
      return Each(Interop.Read(tasks), static task => task.Do(), threads, 1);
    }

    public static Plus.Parallel.Running<R> Start<R>(Plus.Parallel.Task<R> task) { return new Begun<R>(task); }

    private sealed class Begun<R> : Plus.Parallel.Running<R> {
      private readonly System.Threading.Thread thread;
      private Plus.Parallel.Task<R> task;                // null when it is done
      private R result;
      private System.Exception problem;

      internal Begun(Plus.Parallel.Task<R> task) {
        this.task = task;
        thread = new System.Threading.Thread(Work, StackBytes) { IsBackground = true };
        try { thread.Start(); } catch (System.OutOfMemoryException) { thread = null; }   // there was no room for one more
      }

      private void Work() {
        lock (this) {
          if (task == null) { return; }
          try { result = task.Do(); } catch (System.Exception e) { problem = e; }
          task = null;
        }
      }

      public Std.Wrappers._IOption<R> WaitFor(System.Numerics.BigInteger milliseconds) {
        // Longer than an int of milliseconds is 24 days.
        bool isThere = thread == null || thread.Join((int)System.Numerics.BigInteger.Min(milliseconds, int.MaxValue));
        return isThere ? Std.Wrappers.Option<R>.create_Some(Wait()) : Std.Wrappers.Option<R>.create_None();
      }

      public R Wait() {
        thread?.Join();
        Work();   // it is done here when it had no thread
        if (problem != null) { System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(problem).Throw(); }
        return result;
      }
    }

    // The thread that asks works as well. Each takes `piece` of them at a time.
    private static Dafny.ISequence<R> Each<T, R>(T[] xs, System.Func<T, R> f, System.Numerics.BigInteger threads, int piece = 0) {
      var ys = new R[xs.Length];
      int count = (int)System.Numerics.BigInteger.Min(xs.Length, threads.IsZero ? System.Environment.ProcessorCount : threads);
      if (piece == 0) { piece = System.Math.Max(1, xs.Length / (System.Math.Max(count, 1) * 16)); }
      long next = 0;
      System.Exception problem = null;
      void Work() {
        try {
          while (System.Threading.Volatile.Read(ref problem) == null) {
            long from = System.Threading.Interlocked.Add(ref next, piece) - piece;
            if (from >= xs.Length) { return; }
            long to = System.Math.Min(xs.Length, from + piece);
            for (long i = from; i < to; i++) { ys[i] = f(xs[i]); }
          }
        } catch (System.Exception e) { System.Threading.Interlocked.CompareExchange(ref problem, e, null); }
      }
      var others = new System.Collections.Generic.List<System.Threading.Thread>();
      for (int i = 1; i < count; i++) {
        var thread = new System.Threading.Thread(Work, StackBytes) { IsBackground = true };
        // Without room for one more thread, those that are there do it.
        try { thread.Start(); } catch (System.OutOfMemoryException) { break; }
        others.Add(thread);
      }
      Work();
      foreach (var thread in others) { thread.Join(); }
      // Such as `expect` in one of them: the program ends as it would without threads.
      if (problem != null) { System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(problem).Throw(); }
      return Interop.Own(ys);
    }
  }
}
