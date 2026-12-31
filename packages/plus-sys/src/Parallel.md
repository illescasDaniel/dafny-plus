# Plus.Parallel

Several things at the same time.

```dafny
var hashes := Parallel.Map(names, HashOf);              // a function: the same result as one after the other, on all cores
var answers := Parallel.Run(calls, threads := 20);      // work with effects, such as requests: twenty at a time
```

- **`Map`** is for work that keeps the processor busy. It is exact by its contract, `ys[i] == f(xs[i])`, so a proof does not notice it. Starting the threads costs about 0.2 ms, so it is worth it from a
  few milliseconds of work in all. On four cores it is about three times as fast.
- **`Run`** is for work that waits: requests, files, databases. Each piece is a class that extends `Task<T>`; the results are in the order of the tasks. It returns when all are done.
- `Do` of a task cannot change an object that others see. What it finds is what it returns, or goes through [Shared](Shared.md).
- When a task halts, such as at an `expect` that is false, the program does.

That `Map` does what its contract says is not proved but [taken on trust](../../../docs/proofs-and-trust.md): it is C#.
