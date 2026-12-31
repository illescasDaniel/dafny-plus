// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module TodoModelDerived {
  import opened Std.Wrappers
  import opened TodoModel
  import S = Plus.Schema

  function ThingSchema(): S.Schema<Thing> {
    S.Object3(
      "Thing",
      S.Required("id", S.Nats(), (x: Thing) => x.id),
      S.Required("text", S.Strings(), (x: Thing) => x.text),
      S.Required("done", S.Bools(), (x: Thing) => x.done),
      (id, text, done) => Thing.Thing(id, text, done))
  }

  lemma ThingSchemaIsCorrect()
    ensures S.Correct(ThingSchema())
  {
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("text", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("text", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("done", S.Bools(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("done", S.Bools(), Option.None, "");
    }
    S.Object3IsCorrect(
      "Thing",
      S.Required("id", S.Nats(), (x: Thing) => x.id),
      S.Required("text", S.Strings(), (x: Thing) => x.text),
      S.Required("done", S.Bools(), (x: Thing) => x.done),
      (id, text, done) => Thing.Thing(id, text, done));
  }
}
