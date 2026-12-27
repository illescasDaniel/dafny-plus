// Plus.Shared: state that several threads share, such as the handlers of a server (Plus.Http.Server.Handler).
//
// Code that runs in parallel has no `modifies` clause, so it cannot change any object that existed
// before it started. A Cell is the exception, and a safe one: it holds a value, changes are steps
// that take effect one at a time, and what holds of every value is known to every reader.
module Plus.Shared {

  // Holds one value at a time, of which `Holds` is true. T(!new): a value without references, so
  // nobody can change the inside of what somebody else has read. T(==): and without functions, which could
  // read objects that belong to another thread.
  class {:extern "Cell"} Cell<T(==, !new)> {
    ghost const Holds: T -> bool

    // The current value. It can be out of date as soon as it is returned: to change the value
    // depending on what it is, use Update.
    method {:extern "Read"} {:axiom} Read() returns (value: T)
      ensures Holds(value)

    // Replaces the value `t` with `step(t).0` and returns `step(t).1`. No other change can happen
    // between the two. `step` is evaluated once, while everybody else waits: keep it short.
    method {:extern "Update"} {:axiom} Update<R>(step: T -> (T, R)) returns (result: R)
      requires forall t: T :: Holds(t) ==> Holds(step(t).0)
      ensures exists t: T :: Holds(t) && result == step(t).1
  }

  // A new cell. `holds` is a promise about every value it will ever have: `(n: int) => n >= 0`, or
  // `_ => true`. It exists only in proofs.
  method {:extern "Plus.SharedExterns", "Create"} {:axiom} Create<T(==, !new)>(ghost holds: T -> bool, initial: T)
    returns (cell: Cell<T>)
    requires holds(initial)
    ensures fresh(cell) && cell.Holds == holds

  // Replaces the value, whatever it was.
  method Write<T(==, !new)>(cell: Cell<T>, value: T)
    requires cell.Holds(value)
  {
    var _ := cell.Update(_ => (value, ()));
  }

  // A cell that takes any value: the usual kind. As a subset type it can be the type of a field, and
  // Update and Write then need no proof.
  //
  // The same works for other promises:
  //   type Counter = c: Shared.Cell<int> | forall n :: c.Holds(n) <==> n >= 0 witness *
  type Variable<T(==, !new)> = c: Cell<T> | forall value: T :: c.Holds(value) witness *

  method NewVariable<T(==, !new)>(initial: T) returns (variable: Variable<T>)
    ensures fresh(variable)
  {
    variable := Create(_ => true, initial);
  }
}
