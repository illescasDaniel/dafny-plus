# Plus.Shared

State that several threads share, and a lock. The handlers of a server run in parallel, and Dafny does not let them change
any object that existed before they started; a `Cell` is how they keep a counter, a cache or a rate limit.
Externs in `SharedExterns.cs`.

```dafny
import Plus.Shared

var visits := Shared.NewVariable(0);                  // Shared.Variable<int>
var n := visits.Read();
var number := visits.Update((n: int) => (n + 1, n));  // changes the value, returns the old one
Shared.Write(visits, 0);
```

A cell can also promise something about its values, which every reader then knows. The type carries the promise
to the fields of a handler:

```dafny
type Counter = c: Shared.Cell<int> | forall n :: c.Holds(n) <==> n >= 0 witness *

var visits: Counter := Shared.Create((n: int) => n >= 0, 0);   // the promise is ghost
var n := visits.Read();                                        // n >= 0 is known here
```

## Waiting for a value

```dafny
var jobs, isDone := state.WaitUntil((s: State) => s.left == 0, 30_000);   // at most 30 s
```

`WaitUntil(p, milliseconds)` returns as soon as `p` is true of the value, at once when it is so already, or when the time is over. `met` says which: it is `p(value)`, and `value` keeps the
promise of the cell. No thread asks again and again: each change wakes those who wait, and they try `p` on the new value. So a value that is gone again before a waiter has looked can be
missed: wait for what stays, such as a number that only grows. `Update` costs the same as before when nobody waits.

## One at a time

A step of `Update` is pure. For effects that only one thread may do at a time there is a `Lock`:

```dafny
var writing := Shared.NewLock();      // one for all who write, made before the threads
writing.Take();
var written := Files.Replace(path, bytes);
if written.Success? { Shared.Write(saved, bytes); }
writing.GiveBack();
```

`Take` waits until no other thread has it. Who has it can take it again, and has to give it back as often. `GiveBack` of a thread that does not have it does nothing.

**A lock proves nothing.** The verifier does not check that it is given back (a `return` or `:-` in between leaves it taken for ever, also when the thread ends), that all who write the
file take it, or that two locks are taken in the same order by all, without which two threads can wait for each other. It learns nothing about a cell while you hold it: another thread
that does not ask for the lock can change it. Dafny has no form that gives back by itself: what runs under a lock would have to be a class of its own, as for `Parallel.Task`.

## Steps

- `Update` takes a pure step from the old value to the new value and a result. Steps happen one at a time, and
  each must keep the promise: the verifier checks it at the call.
- `Read` followed by `Write` can lose somebody else's change; `Update` cannot.
- The value cannot contain references (`T(!new)`), so nobody can change it from outside, nor functions (`T(==)`), which
  could read something that changes.

Trusted contracts (`{:axiom}` on the externs): `Create`, `Cell.Read`, `Cell.Update`, `Cell.WaitUntil` and `NewLock`. They hold because the value
is only touched under a lock and only replaced by what `step` returns; `WaitUntil` returns the value with what `p` said of it. `NewLock` makes a new object each time.

Tested by `tests/SysTests.dfy`, `tests/SharedTests.dfy`, `tests/LockTests.dfy` and, from several threads, by the tests of `plus-http-server`.
