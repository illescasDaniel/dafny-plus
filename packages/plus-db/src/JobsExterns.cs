// Externs of Plus.Jobs (Jobs.dfy).
namespace Plus {
  using Done = Std.Wrappers._IResult<_System._ITuple0, Dafny.ISequence<Dafny.Rune>>;
  using System.Numerics;
  using System.Threading;

  public static class JobsExterns {
    public static Done Try<T>(Plus.Jobs.Doer<T> doer, T job) {
      try {
        return doer.Do(job);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Dafny.ISequence<Dafny.Rune>>.create_Failure(Interop.ToDafny(e.Message));
      }
    }

    public static Std.Wrappers._IResult<Plus.Jobs.Workers, Dafny.ISequence<Dafny.Rune>> Begin(Plus.Jobs.Side side, BigInteger count, BigInteger poll, BigInteger renew) {
      var workers = new Plus.Jobs.Workers();
      try {
        workers.Begin(side, (int)BigInteger.Min(count, 1000), (int)BigInteger.Min(BigInteger.Max(poll, 1), int.MaxValue), (int)BigInteger.Min(renew, int.MaxValue));
        return Std.Wrappers.Result<Plus.Jobs.Workers, Dafny.ISequence<Dafny.Rune>>.create_Success(workers);
      } catch (System.Exception e) {   // no more threads
        workers.GiveUp();
        return Std.Wrappers.Result<Plus.Jobs.Workers, Dafny.ISequence<Dafny.Rune>>.create_Failure(Interop.ToDafny(e.Message));
      }
    }
  }
}

namespace Plus.Jobs {
  using Pair = _System._ITuple2<_IRow, _IOutcome>;
  using System.Collections.Generic;
  using System.Numerics;
  using System.Threading;

  // The other half of the class that Dafny makes of `Workers`: some threads that do jobs, and one that takes them from the database and writes down what became of them. So the
  // statements of one program never wait for each other, and one statement is for many jobs when they are quick.
  public partial class Workers {
    // As in Plus.Http.Server: Dafny functions recurse where C# would loop. The memory is only used when the stack grows.
    private const int StackBytes = 64 * 1024 * 1024;
    private const int MostAtOnce = 500;

    private readonly object gate = new object();
    private readonly System.Collections.Generic.Queue<_IRow> ready = new System.Collections.Generic.Queue<_IRow>();
    private readonly List<Thread> threads = new List<Thread>();
    private List<Pair> done = new List<Pair>();
    private readonly HashSet<_IRow> busy = new HashSet<_IRow>(ReferenceEqualityComparer.Instance);     // what is being done
    private int idle, renew;
    private long renewAt;                // when what is being done has to be renewed
    private bool isStopping, isOver, isLost;
    private Side side;

    internal void Begin(Side side, int count, int poll, int renew) {
      this.side = side;
      this.renew = renew;
      for (int i = 0; i < count; i++) { Run(Work); }
      Run(() => Exchange(poll));
    }

    private void Run(ThreadStart loop) {
      var thread = new Thread(loop, StackBytes) { IsBackground = true, Name = "Plus.Jobs" };
      thread.Start();
      threads.Add(thread);
    }

    private void Work() {
      while (true) {
        _IRow row;
        lock (gate) {
          idle++;
          Monitor.PulseAll(gate);
          // After a time without the database others may have the jobs that wait here.
          while (!isOver && (isStopping || ready.Count == 0 || System.Environment.TickCount64 >= renewAt + 2 * renew)) { Monitor.Wait(gate); }
          idle--;
          if (isOver) { return; }
          row = ready.Dequeue();
          busy.Add(row);
        }
        _IOutcome outcome;
        // Do says itself what is wrong with a job; this is for what it cannot say.
        try { outcome = side.Do(row); } catch (System.Exception e) { outcome = Outcome.create_Went(Interop.ToDafny(e.Message)); }
        lock (gate) {
          busy.Remove(row);
          done.Add(_System.Tuple2<_IRow, _IOutcome>.create(row, outcome));
          Monitor.PulseAll(gate);
        }
      }
    }

    // There were not enough threads for all of it.
    internal void GiveUp() {
      lock (gate) {
        isStopping = isOver = true;
        Monitor.PulseAll(gate);
      }
    }

    private void Exchange(int poll) {
      var written = new List<Pair>();     // still to be written down, after a failure
      long before = System.Diagnostics.Stopwatch.GetTimestamp(), pollAt = 0, retryAt = 0;
      int trouble = 0;
      bool isEmpty = false;               // the last time there were fewer jobs than wanted
      while (true) {
        int most;
        bool isRenewal;
        _IRow[] held = System.Array.Empty<_IRow>();
        lock (gate) {
          while (true) {
            long now = System.Environment.TickCount64, until;
            // What was taken and not begun is for others: at the end, and when the jobs before it take so long that it still waits now.
            if (isStopping || now >= renewAt) {
              while (ready.Count > 0) { done.Add(_System.Tuple2<_IRow, _IOutcome>.create(ready.Dequeue(), Outcome.create_NotBegun())); }
            }
            if (isStopping) {
              if (busy.Count == 0 && done.Count == 0 && (written.Count == 0 || trouble > 3)) {
                isOver = true;
                isLost = written.Count > 0;   // the database could not be told
                Monitor.PulseAll(gate);
                return;
              }
            }
            if (trouble > 0) {
              if (now >= retryAt) { break; }
              until = retryAt;
            } else {
              if (done.Count > 0 || (!isStopping && ready.Count < idle && (!isEmpty || now >= pollAt))) { break; }
              until = isEmpty && !isStopping && ready.Count < idle ? pollAt : long.MaxValue;
              if (busy.Count + ready.Count > 0) {
                if (now >= renewAt) { break; }
                until = System.Math.Min(until, renewAt);
              }
            }
            if (until == long.MaxValue) { Monitor.Wait(gate); } else { Monitor.Wait(gate, (int)System.Math.Min(until - now, int.MaxValue)); }
          }
          // When jobs are quick, some more than there are threads for: as many as were done in 20 ms.
          double ms = System.Diagnostics.Stopwatch.GetElapsedTime(before).TotalMilliseconds;
          before = System.Diagnostics.Stopwatch.GetTimestamp();
          int more = (int)System.Math.Min(done.Count * 20 / System.Math.Max(ms, 0.1), MostAtOnce);
          most = isStopping ? 0 : System.Math.Min(System.Math.Max(0, idle + more - ready.Count), MostAtOnce);
          written.AddRange(done);
          done.Clear();
          isRenewal = System.Environment.TickCount64 >= renewAt;
          if (isRenewal) {
            held = new _IRow[busy.Count];
            busy.CopyTo(held);
          }
        }
        long begun = System.Environment.TickCount64;
        Dafny.ISequence<_IRow> rows = null;
        try {
          var r = side.Exchange(Dafny.Sequence<Pair>.FromArray(written.ToArray()), Dafny.Sequence<_IRow>.FromArray(held), most);
          if (r.is_Success) { rows = r.dtor_value; }
        } catch (System.Exception e) { System.Console.Error.WriteLine("Plus.Jobs: " + e.Message); }
        if (rows == null) {
          trouble++;
          retryAt = System.Environment.TickCount64 + System.Math.Min(100L << System.Math.Min(trouble, 7), 10_000);
          continue;
        }
        trouble = 0;
        written.Clear();
        isEmpty = rows.Count < most;
        pollAt = System.Environment.TickCount64 + poll;
        lock (gate) {
          if (isRenewal) { renewAt = begun + renew; }
          foreach (var row in rows.CloneAsArray()) { ready.Enqueue(row); }
          if (rows.Count > 0) { Monitor.PulseAll(gate); }
        }
      }
    }

    public bool Stop(BigInteger milliseconds) {
      var until = System.Environment.TickCount64 + (long)BigInteger.Min(milliseconds, int.MaxValue);
      lock (gate) {
        isStopping = true;
        Monitor.PulseAll(gate);
      }
      bool all = true;
      foreach (var thread in threads) { all &= thread.Join((int)System.Math.Max(0, until - System.Environment.TickCount64)); }
      lock (gate) { return all && !isLost; }
    }
  }
}
