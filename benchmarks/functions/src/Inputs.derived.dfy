// Written by derive, from the datatypes in Inputs.dfy. Change those, and run it again.
module BenchInputsDerived {
  import opened Std.Wrappers
  import opened BenchInputs
  import opened Std.BoundedInts
  import S = Plus.Schema

  function ItemSchema(): S.Schema<Item> {
    S.Object6(
      "Item",
      S.Required("id", S.Nats(), (x: Item) => x.id),
      S.Required("title", S.StringsBetween(1, 200), (x: Item) => x.title),
      S.Optional("project", S.Strings(), (x: Item) => x.project),
      S.Required("done", S.Bools(), (x: Item) => x.done),
      S.Required("created", S.Times(), (x: Item) => x.created),
      S.Required("size", S.Nats(), (x: Item) => x.size),
      (id, title, project, done, created, size) => Item.Item(id, title, project, done, created, size))
  }

  lemma ItemSchemaIsCorrect()
    ensures S.Correct(ItemSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("id", S.Nats(), Option.None, "");
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "");
    S.OptionOfIsCorrect(S.Strings());
    S.OneIsCorrect("project", S.OptionOf(S.Strings()), Option.Some(Option.None), "");
    S.OneIsCorrect("done", S.Bools(), Option.None, "");
    S.TimesIsCorrect();
    S.OneIsCorrect("created", S.Times(), Option.None, "");
    S.OneIsCorrect("size", S.Nats(), Option.None, "");
    S.Object6IsCorrect(
      "Item",
      S.Required("id", S.Nats(), (x: Item) => x.id),
      S.Required("title", S.StringsBetween(1, 200), (x: Item) => x.title),
      S.Optional("project", S.Strings(), (x: Item) => x.project),
      S.Required("done", S.Bools(), (x: Item) => x.done),
      S.Required("created", S.Times(), (x: Item) => x.created),
      S.Required("size", S.Nats(), (x: Item) => x.size),
      (id, title, project, done, created, size) => Item.Item(id, title, project, done, created, size));
  }
}
