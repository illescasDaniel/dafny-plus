// Run with `lem test`. WaitUntil and Lock of Plus.Shared, from several threads.
module LockTests {
  import Plus.Clock
  import Plus.Parallel
  import Plus.Shared

  type Counter = c: Shared.Cell<int> | forall n :: c.Holds(n) <==> n >= 0 witness *

  method {:test} WaitingForAValue() decreases * {
    var count: Counter := Shared.Create((n: int) => n >= 0, 3);
    var value, met := count.WaitUntil((n: int) => n == 3, 0);
    assert value >= 0 && (met ==> value == 3);
    expect met && value == 3;
    var before := Clock.MonotonicNanoseconds();
    value, met := count.WaitUntil((n: int) => n > 3, 100);
    var after := Clock.MonotonicNanoseconds();
    assert met ==> value > 3;
    expect !met && value == 3;
    var took: int := after as int - before as int;
    expect took >= 90_000_000, took;
  }

  // Counts up after a while.
  class Later extends Parallel.Task<()> {
    const count: Counter
    constructor (count: Counter) { this.count := count; }
    method Do() returns (r: ()) decreases * {
      Clock.Sleep(20);
      var _ := count.Update((n: int) => if n >= 0 then (n + 1, ()) else (n, ()));
      return ();
    }
  }

  class Waits extends Parallel.Task<bool> {
    const count: Counter
    const until: int
    constructor (count: Counter, until: int) { this.count, this.until := count, until; }
    method Do() returns (r: bool) decreases * {
      var until := until;
      var value, met := count.WaitUntil((n: int) => n >= until, 60_000);
      return met && value >= until;
    }
  }

  method {:test} ManyWaitAndManyChange() decreases * {
    var count: Counter := Shared.Create((n: int) => n >= 0, 0);
    var waiting: seq<Parallel.Running<bool>> := [];
    for i := 0 to 8 {
      var task := new Waits(count, 1 + i % 4);
      var running := Parallel.Start(task);
      waiting := waiting + [running];
    }
    var counting: seq<Parallel.Task<()>> := [];
    for i := 0 to 4 {
      var task := new Later(count);
      counting := counting + [task];
    }
    var started := Clock.MonotonicNanoseconds();
    var _ := Parallel.Run(counting, 4);
    for i := 0 to |waiting| {
      var met := waiting[i].Wait();
      expect met;
    }
    var ended := Clock.MonotonicNanoseconds();
    expect ended as int - started as int < 30_000_000_000;
  }

  // Reads, waits and writes: lost without the lock.
  class Adds extends Parallel.Task<()> {
    const lock_: Shared.Lock
    const total: Shared.Variable<int>
    constructor (lock_: Shared.Lock, total: Shared.Variable<int>) { this.lock_, this.total := lock_, total; }
    method Do() returns (r: ()) decreases * {
      for i := 0 to 20 {
        lock_.Take();
        lock_.Take();   // again, by the same thread
        var n := total.Read();
        Clock.Sleep(1);
        Shared.Write(total, n + 1);
        lock_.GiveBack();
        lock_.GiveBack();
      }
      return ();
    }
  }

  method {:test} OneAtATime() decreases * {
    var lock_ := Shared.NewLock();
    var total := Shared.NewVariable(0);
    lock_.GiveBack();   // nobody has it: nothing happens
    var tasks: seq<Parallel.Task<()>> := [];
    for i := 0 to 4 {
      var task := new Adds(lock_, total);
      tasks := tasks + [task];
    }
    var _ := Parallel.Run(tasks, 4);
    var n := total.Read();
    expect n == 80, n;
  }
}
