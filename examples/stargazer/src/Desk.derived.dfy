// Written by derive, from the datatypes and functions in Desk.dfy. Change those, and run it again.
module DeskDerived {
  import opened Std.Wrappers
  import opened Desk
  import opened LogModel
  import opened LogModelDerived
  import opened Std.BoundedInts
  import S = Plus.Schema
  import D = Plus.Desktop

  function Calls(): seq<D.Function> {
    [D.Call("add", NewObservationSchema(), D.Nothing(), Add),
     D.Call("remove", S.Nats(), D.Nothing(), Remove),
     D.Call("importFiles", D.Nothing(), S.Nats(), (_: ()) => ImportFiles()),
     D.Call("open", S.Nats(), D.Nothing(), Open),
     D.Call("fill", S.Bools(), D.Nothing(), Fill),
     D.Call("count", S.Nats(), D.Nothing(), Count),
     D.Call("whoDraws", D.Nothing(), DrawingSchema(), (_: ()) => WhoDraws())]
  }
}
