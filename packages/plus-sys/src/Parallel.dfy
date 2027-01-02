// Plus.Parallel: several things at the same time.
//
//   var hashes := Parallel.Map(files, HashOf);            // a function without effects, on all cores: the same result as one after the other
//   var answers := Parallel.Run(calls, threads := 20);    // work with effects, such as requests: twenty at a time
//   var report := Parallel.Start(task);                   // goes on beside what comes next ...
//   var text := report.Wait();                            // ... until here
module Plus.Parallel {
  import opened Std.Wrappers

  // f(xs[i]) for each i. For work that keeps the processor busy; it is worth it from about a millisecond in all. threads := 0 means as many as there are cores.
  method {:extern "Plus.ParallelExterns", "Map"} {:axiom} Map<T, R>(xs: seq<T>, f: T --> R, threads: nat := 0) returns (ys: seq<R>)
    requires forall x <- xs :: f.requires(x)
    ensures |ys| == |xs|
    ensures forall i | 0 <= i < |xs| :: ys[i] == f(xs[i])

  // One piece of work. As with the handlers of a server, Do has no `modifies`: it cannot change an object that the others see. What it finds is what it returns; for more there is Plus.Shared.
  trait {:termination false} Task<T> extends object {
    method Do() returns (r: T)
      decreases *
  }

  // Does all of them, `threads` at a time (0: as many as there are cores), and waits until the last one is done. Work that waits for others, such as requests, can have many more threads than
  // there are cores. The results are in the order of the tasks.
  method {:extern "Plus.ParallelExterns", "Run"} {:axiom} Run<T>(tasks: seq<Task<T>>, threads: nat := 0) returns (results: seq<T>)
    ensures |results| == |tasks|
    decreases *

  // Begins one of them, and returns at once. A program that ends does not wait for it: that is what Wait is for.
  method {:extern "Plus.ParallelExterns", "Start"} {:axiom} Start<T>(task: Task<T>) returns (running: Running<T>)

  trait {:termination false} Running<T> extends object {
    // Its result, as soon as it is there. It can be asked for again.
    method Wait() returns (r: T)
      decreases *

    // None: it was not there after this time. For who has to look at something else meanwhile, and may go on without it: the work itself does not stop.
    method WaitFor(milliseconds: nat) returns (r: Option<T>)
      decreases *
  }
}
