// Written by derive, from the datatypes in PageViews.dfy. Change those, and run it again.
module PageViewsDerived {
  import opened Std.Wrappers
  import opened PageViews
  import S = Plus.Schema

  function PersonSchema(): S.Schema<Person> {
    S.Object2(
      "Person",
      S.Required("name", S.Strings(), (x: Person) => x.name),
      S.Required("age", S.Nats(), (x: Person) => x.age),
      (name, age) => Person.Person(name, age))
  }

  lemma PersonSchemaIsCorrect()
    ensures S.Correct(PersonSchema())
  {
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("age", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("age", S.Nats(), Option.None, "");
    }
    S.Object2IsCorrect(
      "Person",
      S.Required("name", S.Strings(), (x: Person) => x.name),
      S.Required("age", S.Nats(), (x: Person) => x.age),
      (name, age) => Person.Person(name, age));
  }
}
