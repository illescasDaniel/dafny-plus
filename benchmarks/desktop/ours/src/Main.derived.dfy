// Written by derive, from the datatypes and functions in Main.dfy. Change those, and run it again.
module BenchDerived {
  import opened Std.Wrappers
  import opened Bench
  import opened OrderModel
  import opened OrderModelDerived
  import S = Plus.Schema
  import D = Plus.Desktop

  function Calls(): seq<D.Function> {
    [D.Call("now", S.Nats(), S.Strings(), Now),
     D.Call("totalOf", OrderSchema(), TotalSchema(), TotalOf)]
  }
}
