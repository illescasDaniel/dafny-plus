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

    public static Std.Wrappers._IResult<Plus.Jobs.Workers, Dafny.ISequence<Dafny.Rune>> Begin(Plus.Jobs.Side side, BigInteger count, BigInteger poll) {
      var workers = new Plus.Jobs.Workers();
      try {
        workers.Begin(side, (int)BigInteger.Min(count, 1000), (int)BigInteger.Min(BigInteger.Max(poll, 1), int.MaxValue));
        return Std.Wrappers.Result<Plus.Jobs.Workers, Dafny.ISequence<Dafny.Rune>>.create_Success(workers);
      } catch (System.Exception e) {   // no more threads
        workers.Stop(0);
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
    private int idle, busy;
    private bool isStopping, isOver;
    private Side side;

    internal void Begin(Side side, int count, int poll) {
      this.side = side;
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
          while (ready.Count == 0 && !isOver) { Monitor.Wait(gate); }
          idle--;
          if (ready.Count == 0) { return; }
          row = ready.Dequeue();
          busy++;
        }
        _IOutcome outcome;
        // Do says itself what is wrong with a job; this is for what it cannot say.
        try { outcome = side.Do(row); } catch (System.Exception e) { outcome = Outcome.create_Went(Interop.ToDafny(e.Message)); }
        lock (gate) {
          busy--;
          done.Add(_System.Tuple2<_IRow, _IOutcome>.create(row, outcome));
          Monitor.PulseAll(gate);
        }
      }
    }

    private void Exchange(int poll) {
      var written = new List<Pair>();     // still to be written down, after a failure
      long before = System.Diagnostics.Stopwatch.GetTimestamp();
      int trouble = 0;
      bool isEmpty = false;               // the last time there were fewer jobs than wanted
      while (true) {
        int most;
        lock (gate) {
          // Something to write down, or somebody who has nothing to do; when the database had nothing more, not before some time.
          if (isEmpty || trouble > 0) {
            long until = System.Environment.TickCount64 + (trouble == 0 ? poll : System.Math.Min(100L << System.Math.Min(trouble, 7), 10_000));
            while (!isStopping && (done.Count == 0 || trouble > 0)) {
              long left = until - System.Environment.TickCount64;
              if (left <= 0 || !Monitor.Wait(gate, (int)System.Math.Min(left, int.MaxValue))) { break; }
            }
          } else {
            while (!isStopping && done.Count == 0 && (idle == 0 || ready.Count >= idle)) { Monitor.Wait(gate); }
          }
          if (isStopping) {
            // What was taken and not begun is for others.
            while (ready.Count > 0) { done.Add(_System.Tuple2<_IRow, _IOutcome>.create(ready.Dequeue(), Outcome.create_NotBegun())); }
            while (busy > 0 && done.Count == 0) { Monitor.Wait(gate); }
            if (busy == 0 && done.Count == 0 && (written.Count == 0 || trouble > 3)) {
              isOver = true;
              Monitor.PulseAll(gate);
              return;
            }
          }
          // When jobs are quick, some more than there are threads for: as many as were done in 20 ms.
          double ms = System.Diagnostics.Stopwatch.GetElapsedTime(before).TotalMilliseconds;
          before = System.Diagnostics.Stopwatch.GetTimestamp();
          int more = (int)System.Math.Min(done.Count * 20 / System.Math.Max(ms, 0.1), MostAtOnce);
          most = isStopping ? 0 : System.Math.Min(System.Math.Max(0, idle + more - ready.Count), MostAtOnce);
          written.AddRange(done);
          done.Clear();
        }
        Dafny.ISequence<_IRow> rows = null;
        try {
          var r = side.Exchange(Dafny.Sequence<Pair>.FromArray(written.ToArray()), most);
          if (r.is_Success) { rows = r.dtor_value; }
        } catch (System.Exception e) { System.Console.Error.WriteLine("Plus.Jobs: " + e.Message); }
        if (rows == null) { trouble++; continue; }
        trouble = 0;
        written.Clear();
        isEmpty = rows.Count < most;
        if (rows.Count > 0) {
          lock (gate) {
            foreach (var row in rows.CloneAsArray()) { ready.Enqueue(row); }
            Monitor.PulseAll(gate);
          }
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
      return all;
    }
  }
}
