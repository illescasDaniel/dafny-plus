# Plus.Parallel

Several things at the same time.

```dafny
var hashes := Parallel.Map(names, HashOf);              // a function: the same result as one after the other, on all cores
var answers := Parallel.Run(calls, threads := 20);      // work with effects, such as requests: twenty at a time

var report := Parallel.Start(task);                     // goes on beside what comes next ...
var text := report.Wait();                              // ... until here
```

- **`Map`** is for work that keeps the processor busy. It is exact by its contract, `ys[i] == f(xs[i])`, so a proof does not notice it. Starting the threads costs about 0.2 ms, so it is worth it from a
  few milliseconds of work in all. On four cores it is about three times as fast.
- **`Run`** is for work that waits: requests, files, databases. Each piece is a class that extends `Task<T>`; the results are in the order of the tasks. It returns when all are done.
- **`Start`** is for one piece of work beside your own, such as preparing the next part while the last one is on its way. A program that ends does not wait for it. Each has a thread of its own,
  with 64 MB of addresses for its stack; for hundreds at a time use `Run` with `threads`. Without room for one more thread it is done in `Wait`, and then also in `WaitFor`, which takes as long as the work does.
- **`running.WaitFor(50)`** is `None` when the result is not there after 50 milliseconds. So whoever waits can look at something else in between, such as whether anybody still wants it. The work
  goes on, also when nobody asks for it any more: give it a time limit of its own.
- `Do` of a task cannot change an object that others see. What it finds is what it returns, or goes through [Shared](Shared.md).
- When a task halts, such as at an `expect` that is false, the program does: with `Start`, at `Wait`.

That `Map` does what its contract says is not proved but [taken on trust](../../../docs/proofs-and-trust.md): it is C#.
