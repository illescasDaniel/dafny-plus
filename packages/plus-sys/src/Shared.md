# Plus.Shared

State that several threads share. The handlers of a server run in parallel, and Dafny does not let them change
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

- `Update` takes a pure step from the old value to the new value and a result. Steps happen one at a time, and
  each must keep the promise: the verifier checks it at the call.
- `Read` followed by `Write` can lose somebody else's change; `Update` cannot.
- The value cannot contain references (`T(!new)`), so nobody can change it from outside, nor functions (`T(==)`), which
  could read something that changes.

Trusted contracts (`{:axiom}` on the externs): `Create`, `Cell.Read` and `Cell.Update`. They hold because the value
is only touched under a lock and only replaced by what `step` returns.

Tested by `tests/SysTests.dfy` and, from several threads, by the tests of `plus-http-server`.
