// Written by derive, from the datatypes and functions in Whole.dfy. Change those, and run it again.
module WholeDerived {
  import opened Std.Wrappers
  import opened Whole
  import opened Notes
  import opened NotesDerived
  import S = Plus.Schema
  import D = Plus.Desktop

  function KeepInput(): S.Schema<(string, string)> {
    S.Object2(
      "KeepInput",
      S.Required("name", S.Strings(), (x: (string, string)) => x.0),
      S.Required("text", S.Strings(), (x: (string, string)) => x.1),
      (name, text) => (name, text))
  }

  lemma KeepInputIsCorrect()
    ensures S.Correct(KeepInput())
  {
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("text", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("text", S.Strings(), Option.None, "");
    }
    S.Object2IsCorrect(
      "KeepInput",
      S.Required("name", S.Strings(), (x: (string, string)) => x.0),
      S.Required("text", S.Strings(), (x: (string, string)) => x.1),
      (name, text) => (name, text));
  }

  function Calls(): seq<D.Function> {
    [D.Call("greet", S.Strings(), S.Strings(), Greet),
     D.Call("turn", S.ListOf(NoteSchema()), S.ListOf(NoteSchema()), Turn),
     D.Call("count", S.Nats(), S.Nats(), Count),
     D.Call("keep", KeepInput(), S.Strings(), (x: (string, string)) => Keep(x.0, x.1)),
     D.Call("missing", D.Nothing(), S.Strings(), (_: ()) => Missing()),
     D.Call("rename", S.Strings(), D.Nothing(), Rename),
     D.Call("page", D.Nothing(), S.Strings(), (_: ()) => Page()),
     D.Call("graphics", D.Nothing(), S.Bools(), (_: ()) => HasGraphics()),
     D.Call("notify", D.Nothing(), S.Strings(), (_: ()) => Announce()),
     D.Call("site", S.Strings(), S.Strings(), Site),
     D.Call("time", D.Nothing(), S.Bools(), (_: ()) => Time()),
     D.Call("hide", D.Nothing(), D.Nothing(), (_: ()) => HideIt()),
     D.Call("show", D.Nothing(), D.Nothing(), (_: ()) => ShowIt()),
     D.Call("open", D.Nothing(), D.Nothing(), (_: ()) => OpenAnother()),
     D.Call("allow", D.Nothing(), D.Nothing(), (_: ()) => Allow())]
  }
}
