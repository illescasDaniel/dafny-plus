// Written by derive, from the datatypes and functions in Calls.dfy. Change those, and run it again.
module ListCallsDerived {
  import opened Std.Wrappers
  import opened ListCalls
  import opened ListModel
  import opened ListModelDerived
  import S = Plus.Schema
  import D = Plus.Desktop

  function Calls(): seq<D.Function> {
    [D.Call("all", D.Nothing(), S.ListOf(NoteSchema()), (_: ()) => All()),
     D.Call("add", S.Strings(), S.ListOf(NoteSchema()), Add),
     D.Call("toggle", S.Nats(), S.ListOf(NoteSchema()), Toggle),
     D.Call("exportNotes", D.Nothing(), S.OptionOf(S.Strings()), (_: ()) => ExportNotes())]
  }
}
