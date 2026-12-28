// Written by derive, from the datatypes in Sample.dfy. Change those, and run it again.
module SampleDerived {
  import opened Std.Wrappers
  import opened Sample
  import S = Plus.Schema
  import T = Plus.Tables

  const LevelNames := [("low", Level.Low), ("normal", Level.Normal), ("very-high", Level.VeryHigh)]

  function LevelSchema(): S.Schema<Level> { S.Choice(LevelNames) }

  lemma LevelSchemaIsCorrect()
    ensures S.Correct(LevelSchema())
  {
    S.ChoiceIsCorrect(LevelNames);
  }

  function PlaceSchema(): S.Schema<Place> {
    S.Object2(
      "Place",
      S.Required("latitude", S.Decimals(6), (x: Place) => x.latitude),
      S.Required("longitude", S.Decimals(6), (x: Place) => x.longitude),
      (latitude, longitude) => Place.Place(latitude, longitude))
  }

  lemma PlaceSchemaIsCorrect()
    ensures S.Correct(PlaceSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.DecimalsAreCorrect(6);
    S.OneIsCorrect("latitude", S.Decimals(6), None, "");
    S.OneIsCorrect("longitude", S.Decimals(6), None, "");
    S.Object2IsCorrect(
      "Place",
      S.Required("latitude", S.Decimals(6), (x: Place) => x.latitude),
      S.Required("longitude", S.Decimals(6), (x: Place) => x.longitude),
      (latitude, longitude) => Place.Place(latitude, longitude));
  }

  function ItemSchema(): S.Schema<Item> {
    S.Object7(
      "Item",
      S.Required("id", S.Nats(), (x: Item) => x.id),
      S.Required("title", S.StringsBetween(1, 200), (x: Item) => x.title, "What to do, or \"-\""),
      S.Required("lvl", LevelSchema(), (x: Item) => x.level),
      S.Optional("dueTime", S.Times(), (x: Item) => x.dueTime),
      S.Required("shift", S.IntsBetween(-5, 5), (x: Item) => x.shift),
      S.Required("done", S.Bools(), (x: Item) => x.done),
      S.Required("place", PlaceSchema(), (x: Item) => x.place),
      (id, title, level, dueTime, shift, done, place) => Item.Item(id, title, level, dueTime, shift, done, place))
  }

  lemma ItemSchemaIsCorrect()
    ensures S.Correct(ItemSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("id", S.Nats(), None, "");
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OneIsCorrect("title", S.StringsBetween(1, 200), None, "What to do, or \"-\"");
    LevelSchemaIsCorrect();
    S.OneIsCorrect("lvl", LevelSchema(), None, "");
    S.TimesIsCorrect();
    S.OptionOfIsCorrect(S.Times());
    S.OneIsCorrect("dueTime", S.OptionOf(S.Times()), Some(None), "");
    S.BetweenIsCorrect(-5, 5, 0, 0);
    S.OneIsCorrect("shift", S.IntsBetween(-5, 5), None, "");
    S.OneIsCorrect("done", S.Bools(), None, "");
    PlaceSchemaIsCorrect();
    S.OneIsCorrect("place", PlaceSchema(), None, "");
    S.Object7IsCorrect(
      "Item",
      S.Required("id", S.Nats(), (x: Item) => x.id),
      S.Required("title", S.StringsBetween(1, 200), (x: Item) => x.title, "What to do, or \"-\""),
      S.Required("lvl", LevelSchema(), (x: Item) => x.level),
      S.Optional("dueTime", S.Times(), (x: Item) => x.dueTime),
      S.Required("shift", S.IntsBetween(-5, 5), (x: Item) => x.shift),
      S.Required("done", S.Bools(), (x: Item) => x.done),
      S.Required("place", PlaceSchema(), (x: Item) => x.place),
      (id, title, level, dueTime, shift, done, place) => Item.Item(id, title, level, dueTime, shift, done, place));
  }

  const ItemId := T.Col("work-items", "id", T.Nats()).Generated()
  const ItemTitle := T.Col("work-items", "title", T.Texts())
  const ItemLevel := T.Col("work-items", "importance", T.Choice(LevelNames))
  const ItemDueTime := T.Col("work-items", "due_time", T.Nullable(T.Ints()))
  const ItemShift := T.Col("work-items", "shift", T.Ints())
  const ItemDone := T.Col("work-items", "done", T.Bools())
  const ItemPlace := T.Col("work-items", "place", Tables.JsonOf(PlaceSchema()))
  const WorkItems: T.Table<Item> := T.Table7(
    "work-items",
    ItemId.From((x: Item) => x.id),
    ItemTitle.From((x: Item) => x.title),
    ItemLevel.From((x: Item) => x.level),
    ItemDueTime.From((x: Item) => x.dueTime),
    ItemShift.From((x: Item) => x.shift),
    ItemDone.From((x: Item) => x.done),
    ItemPlace.From((x: Item) => x.place),
    (id, title, level, dueTime, shift, done, place) => Item.Item(id, title, level, dueTime, shift, done, place))

  lemma WorkItemsIsCorrect()
    requires T.CorrectType(Tables.JsonOf(PlaceSchema()))
    ensures T.CorrectFields(WorkItems.fields)
  {
    T.SimpleTypesAreCorrect();
    T.ChoiceIsCorrect(LevelNames);
    T.NullableIsCorrect(T.Ints());
    T.Table7IsCorrect(
    "work-items",
    ItemId.From((x: Item) => x.id),
    ItemTitle.From((x: Item) => x.title),
    ItemLevel.From((x: Item) => x.level),
    ItemDueTime.From((x: Item) => x.dueTime),
    ItemShift.From((x: Item) => x.shift),
    ItemDone.From((x: Item) => x.done),
    ItemPlace.From((x: Item) => x.place),
    (id, title, level, dueTime, shift, done, place) => Item.Item(id, title, level, dueTime, shift, done, place));
  }

  function SearchSchema(): S.Schema<Search> {
    S.Object6(
      "Search",
      S.Default("level", LevelSchema(), Normal, (x: Search) => x.level),
      S.Default("size", S.NatsBetween(1, 100), 20, (x: Search) => x.size),
      S.Required("words", S.ListOf(S.StringsBetween(1, 20), Some(10)), (x: Search) => x.words),
      S.Optional("near", PlaceSchema(), (x: Search) => x.near),
      S.Required("grid", S.ListOf(S.ListOf(S.Nats())), (x: Search) => x.grid),
      S.Required("least", Schema.Positives(9), (x: Search) => x.least),
      (level, size, words, near, grid, least) => Search.Search(level, size, words, near, grid, least))
  }

  lemma SearchSchemaIsCorrect()
    requires S.Correct(Schema.Positives(9))
    ensures S.Correct(SearchSchema())
  {
    S.SimpleSchemasAreCorrect();
    LevelSchemaIsCorrect();
    S.OneIsCorrect("level", LevelSchema(), Some(Normal), "");
    S.NatsBetweenIsCorrect(1, 100);
    S.OneIsCorrect("size", S.NatsBetween(1, 100), Some(20), "");
    S.BetweenIsCorrect(0, 0, 1, 20);
    S.ListOfIsCorrect(S.StringsBetween(1, 20), Some(10));
    S.OneIsCorrect("words", S.ListOf(S.StringsBetween(1, 20), Some(10)), None, "");
    PlaceSchemaIsCorrect();
    S.OptionOfIsCorrect(PlaceSchema());
    S.OneIsCorrect("near", S.OptionOf(PlaceSchema()), Some(None), "");
    S.ListOfIsCorrect(S.Nats(), None);
    S.ListOfIsCorrect(S.ListOf(S.Nats()), None);
    S.OneIsCorrect("grid", S.ListOf(S.ListOf(S.Nats())), None, "");
    S.OneIsCorrect("least", Schema.Positives(9), None, "");
    S.Object6IsCorrect(
      "Search",
      S.Default("level", LevelSchema(), Normal, (x: Search) => x.level),
      S.Default("size", S.NatsBetween(1, 100), 20, (x: Search) => x.size),
      S.Required("words", S.ListOf(S.StringsBetween(1, 20), Some(10)), (x: Search) => x.words),
      S.Optional("near", PlaceSchema(), (x: Search) => x.near),
      S.Required("grid", S.ListOf(S.ListOf(S.Nats())), (x: Search) => x.grid),
      S.Required("least", Schema.Positives(9), (x: Search) => x.least),
      (level, size, words, near, grid, least) => Search.Search(level, size, words, near, grid, least));
  }

  function ChangeSchema(): S.Schema<Change> {
    S.Object2(
      "Change",
      S.Optional("title", S.StringsBetween(1, 200), (x: Change) => x.title),
      S.Editable("due", S.Times(), (x: Change) => x.due, "null removes it"),
      (title, due) => Change.Change(title, due))
  }

  lemma ChangeSchemaIsCorrect()
    ensures S.Correct(ChangeSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OptionOfIsCorrect(S.StringsBetween(1, 200));
    S.OneIsCorrect("title", S.OptionOf(S.StringsBetween(1, 200)), Some(None), "");
    S.TimesIsCorrect();
    S.EditableIsCorrect("due", S.Times(), "null removes it");
    S.Object2IsCorrect(
      "Change",
      S.Optional("title", S.StringsBetween(1, 200), (x: Change) => x.title),
      S.Editable("due", S.Times(), (x: Change) => x.due, "null removes it"),
      (title, due) => Change.Change(title, due));
  }

  const PartCode := T.Col("parts", "code", T.Texts()).Key()
  const PartItem := T.Col("parts", "item", T.Nats()).References(ItemId, T.Cascade)
  const PartParent := T.Col("parts", "parent", T.Nullable(T.Texts())).References(PartCode, T.SetNull)
  const PartTokenHash := T.Col("parts", "token_hash", T.Blobs()).Unique()
  const PartCount := T.Col("parts", "count", T.Ints()).Initially(1)
  const PartLevel := T.Col("parts", "level", T.Nullable(T.Choice(LevelNames)))
  const Parts: T.Table<PartRow> := T.Table6(
    "parts",
    PartCode.From((x: PartRow) => x.code),
    PartItem.From((x: PartRow) => x.item),
    PartParent.From((x: PartRow) => x.parent),
    PartTokenHash.From((x: PartRow) => x.tokenHash),
    PartCount.From((x: PartRow) => x.count),
    PartLevel.From((x: PartRow) => x.level),
    (code, item, parent, tokenHash, count, level) => PartRow.PartRow(code, item, parent, tokenHash, count, level))

  lemma PartsIsCorrect()
    ensures T.CorrectFields(Parts.fields)
  {
    T.SimpleTypesAreCorrect();
    T.NullableIsCorrect(T.Texts());
    T.ChoiceIsCorrect(LevelNames);
    T.NullableIsCorrect(T.Choice(LevelNames));
    T.Table6IsCorrect(
    "parts",
    PartCode.From((x: PartRow) => x.code),
    PartItem.From((x: PartRow) => x.item),
    PartParent.From((x: PartRow) => x.parent),
    PartTokenHash.From((x: PartRow) => x.tokenHash),
    PartCount.From((x: PartRow) => x.count),
    PartLevel.From((x: PartRow) => x.level),
    (code, item, parent, tokenHash, count, level) => PartRow.PartRow(code, item, parent, tokenHash, count, level));
  }
}
