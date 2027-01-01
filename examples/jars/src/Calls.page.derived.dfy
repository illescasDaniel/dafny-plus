// Written by derive, from the functions in Calls.dfy, for the page. Change those, and run it again.
module JarsCallsPage {
  import opened Std.Wrappers
  import opened JarsModel
  import opened JarsModelDerived
  import S = Plus.Schema
  import U = Plus.Ui

  function Open(): U.Task<Book> {
    U.Call("open", U.NoValue(), (), BookSchema())
  }

  function Add(entry: NewEntry): U.Task<Book> {
    U.Call("add", NewEntrySchema(), entry, BookSchema())
  }

  function Remove(id: nat): U.Task<Book> {
    U.Call("remove", S.Nats(), id, BookSchema())
  }

  function Refill(jar: Jar, cents: nat): U.Task<Book> {
    U.Call("refill", RefillInput(), (jar, cents), BookSchema())
  }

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
}
