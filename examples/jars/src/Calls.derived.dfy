// Written by derive, from the datatypes and functions in Calls.dfy. Change those, and run it again.
module JarsCallsDerived {
  import opened Std.Wrappers
  import opened JarsCalls
  import opened JarsModel
  import opened JarsModelDerived
  import S = Plus.Schema
  import D = Plus.Desktop

  function RefillInput(): S.Schema<(Jar, nat)> {
    S.Object2(
      "RefillInput",
      S.Required("jar", JarSchema(), (x: (Jar, nat)) => x.0),
      S.Required("cents", S.Nats(), (x: (Jar, nat)) => x.1),
      (jar, cents) => (jar, cents))
  }

  lemma RefillInputIsCorrect()
    requires S.Correct(JarSchema())
    requires forall x :: !JarSchema().write(x).Null?
    ensures S.Correct(RefillInput())
  {
    assert S.CorrectFields(S.One("jar", JarSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("jar", JarSchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("cents", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("cents", S.Nats(), Option.None, "");
    }
    S.Object2IsCorrect(
      "RefillInput",
      S.Required("jar", JarSchema(), (x: (Jar, nat)) => x.0),
      S.Required("cents", S.Nats(), (x: (Jar, nat)) => x.1),
      (jar, cents) => (jar, cents));
  }

  function Calls(): seq<D.Function> {
    [D.Call("open", D.Nothing(), BookSchema(), (_: ()) => Open()),
     D.Call("add", NewEntrySchema(), BookSchema(), Add),
     D.Call("remove", S.Nats(), BookSchema(), Remove),
     D.Call("refill", RefillInput(), BookSchema(), (x: (Jar, nat)) => Refill(x.0, x.1))]
  }
}
