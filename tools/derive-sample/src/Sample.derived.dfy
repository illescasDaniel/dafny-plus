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
    S.OneIsCorrect("latitude", S.Decimals(6), Option.None, "");
    S.OneIsCorrect("longitude", S.Decimals(6), Option.None, "");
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
    S.OneIsCorrect("id", S.Nats(), Option.None, "");
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "What to do, or \"-\"");
    LevelSchemaIsCorrect();
    S.OneIsCorrect("lvl", LevelSchema(), Option.None, "");
    S.TimesIsCorrect();
    S.OptionOfIsCorrect(S.Times());
    S.OneIsCorrect("dueTime", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    S.BetweenIsCorrect(-5, 5, 0, 0);
    S.OneIsCorrect("shift", S.IntsBetween(-5, 5), Option.None, "");
    S.OneIsCorrect("done", S.Bools(), Option.None, "");
    PlaceSchemaIsCorrect();
    S.OneIsCorrect("place", PlaceSchema(), Option.None, "");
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
  const ItemPlace := T.Col("work-items", "place", T.JsonOf(PlaceSchema()))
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
    requires T.AlwaysFits(PlaceSchema())
    ensures T.CorrectFields(WorkItems.fields)
  {
    T.SimpleTypesAreCorrect();
    T.ChoiceIsCorrect(LevelNames);
    T.NullableIsCorrect(T.Ints());
    PlaceSchemaIsCorrect();
    T.JsonOfIsCorrect(PlaceSchema());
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
    S.Object7(
      "Search",
      S.Default("level", LevelSchema(), Normal, (x: Search) => x.level),
      S.Default("size", S.NatsBetween(1, 100), 20, (x: Search) => x.size),
      S.Required("words", S.ListOf(S.StringsBetween(1, 20), Option.Some(10)), (x: Search) => x.words),
      S.Optional("near", PlaceSchema(), (x: Search) => x.near),
      S.Required("grid", S.ListOf(S.ListOf(S.Nats()), Option.Some(3)), (x: Search) => x.grid),
      S.Required("least", Schema.Positives(9), (x: Search) => x.least),
      S.Required("most", S.Positives(9), (x: Search) => x.most),
      (level, size, words, near, grid, least, most) => Search.Search(level, size, words, near, grid, least, most))
  }

  lemma SearchSchemaIsCorrect()
    requires S.Correct(Schema.Positives(9))
    ensures S.Correct(SearchSchema())
  {
    S.SimpleSchemasAreCorrect();
    LevelSchemaIsCorrect();
    S.OneIsCorrect("level", LevelSchema(), Option.Some(Normal), "");
    S.NatsBetweenIsCorrect(1, 100);
    S.OneIsCorrect("size", S.NatsBetween(1, 100), Option.Some(20), "");
    S.BetweenIsCorrect(0, 0, 1, 20);
    S.ListOfIsCorrect(S.StringsBetween(1, 20), Option.Some(10));
    S.OneIsCorrect("words", S.ListOf(S.StringsBetween(1, 20), Option.Some(10)), Option.None, "");
    PlaceSchemaIsCorrect();
    S.OptionOfIsCorrect(PlaceSchema());
    S.OneIsCorrect("near", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "");
    S.ListOfIsCorrect(S.Nats(), Option.None);
    S.ListOfIsCorrect(S.ListOf(S.Nats()), Option.Some(3));
    S.OneIsCorrect("grid", S.ListOf(S.ListOf(S.Nats()), Option.Some(3)), Option.None, "");
    S.OneIsCorrect("least", Schema.Positives(9), Option.None, "");
    S.PositivesIsCorrect(9);
    S.OneIsCorrect("most", S.Positives(9), Option.None, "");
    S.Object7IsCorrect(
      "Search",
      S.Default("level", LevelSchema(), Normal, (x: Search) => x.level),
      S.Default("size", S.NatsBetween(1, 100), 20, (x: Search) => x.size),
      S.Required("words", S.ListOf(S.StringsBetween(1, 20), Option.Some(10)), (x: Search) => x.words),
      S.Optional("near", PlaceSchema(), (x: Search) => x.near),
      S.Required("grid", S.ListOf(S.ListOf(S.Nats()), Option.Some(3)), (x: Search) => x.grid),
      S.Required("least", Schema.Positives(9), (x: Search) => x.least),
      S.Required("most", S.Positives(9), (x: Search) => x.most),
      (level, size, words, near, grid, least, most) => Search.Search(level, size, words, near, grid, least, most));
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
    S.OneIsCorrect("title", S.OptionOf(S.StringsBetween(1, 200)), Option.Some(Option.None), "");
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
  const PartUserID := T.Col("parts", "user_id", T.Ints())
  const PartBoxes := T.Col("parts", "boxes", T.Positives()).Initially(1)
  const Parts: T.Table<PartRow> := T.Table8(
    "parts",
    PartCode.From((x: PartRow) => x.code),
    PartItem.From((x: PartRow) => x.item),
    PartParent.From((x: PartRow) => x.parent),
    PartTokenHash.From((x: PartRow) => x.tokenHash),
    PartCount.From((x: PartRow) => x.count),
    PartLevel.From((x: PartRow) => x.level),
    PartUserID.From((x: PartRow) => x.userID),
    PartBoxes.From((x: PartRow) => x.boxes),
    (code, item, parent, tokenHash, count, level, userID, boxes) => PartRow.PartRow(code, item, parent, tokenHash, count, level, userID, boxes))

  lemma PartsIsCorrect()
    ensures T.CorrectFields(Parts.fields)
  {
    T.SimpleTypesAreCorrect();
    T.NullableIsCorrect(T.Texts());
    T.ChoiceIsCorrect(LevelNames);
    T.NullableIsCorrect(T.Choice(LevelNames));
    T.Table8IsCorrect(
      "parts",
      PartCode.From((x: PartRow) => x.code),
      PartItem.From((x: PartRow) => x.item),
      PartParent.From((x: PartRow) => x.parent),
      PartTokenHash.From((x: PartRow) => x.tokenHash),
      PartCount.From((x: PartRow) => x.count),
      PartLevel.From((x: PartRow) => x.level),
      PartUserID.From((x: PartRow) => x.userID),
      PartBoxes.From((x: PartRow) => x.boxes),
      (code, item, parent, tokenHash, count, level, userID, boxes) => PartRow.PartRow(code, item, parent, tokenHash, count, level, userID, boxes));
  }
}

module TripsDerived {
  import opened Std.Wrappers
  import opened Trips
  import opened Sample
  import opened SampleDerived
  import S = Plus.Schema
  import T = Plus.Tables

  const RestNames := [("none", Rest.None), ("short", Rest.Short)]

  function RestSchema(): S.Schema<Rest> { S.Choice(RestNames) }

  lemma RestSchemaIsCorrect()
    ensures S.Correct(RestSchema())
  {
    S.ChoiceIsCorrect(RestNames);
  }

  function TripSchema(): S.Schema<Trip> {
    S.Object3(
      "Trip",
      S.Required("start", PlaceSchema(), (x: Trip) => x.start),
      S.Optional("stop", PlaceSchema(), (x: Trip) => x.stop),
      S.Optional("rest", RestSchema(), (x: Trip) => x.rest),
      (start, stop, rest) => Trip.Trip(start, stop, rest))
  }

  lemma TripSchemaIsCorrect()
    requires S.Correct(PlaceSchema())
    requires forall x :: !PlaceSchema().write(x).Null?
    ensures S.Correct(TripSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("start", PlaceSchema(), Option.None, "");
    S.OptionOfIsCorrect(PlaceSchema());
    S.OneIsCorrect("stop", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "");
    RestSchemaIsCorrect();
    S.OptionOfIsCorrect(RestSchema());
    S.OneIsCorrect("rest", S.OptionOf(RestSchema()), Option.Some(Option.None), "");
    S.Object3IsCorrect(
      "Trip",
      S.Required("start", PlaceSchema(), (x: Trip) => x.start),
      S.Optional("stop", PlaceSchema(), (x: Trip) => x.stop),
      S.Optional("rest", RestSchema(), (x: Trip) => x.rest),
      (start, stop, rest) => Trip.Trip(start, stop, rest));
  }

  const StayName := T.Col("stays", "name", T.Texts()).Key()
  const StayLevel := T.Col("stays", "level", T.Choice(LevelNames))
  const StayPlace := T.Col("stays", "place", T.JsonOf(PlaceSchema()))
  const Stays: T.Table<Stay> := T.Table3(
    "stays",
    StayName.From((x: Stay) => x.name),
    StayLevel.From((x: Stay) => x.level),
    StayPlace.From((x: Stay) => x.place),
    (name, level, place) => Stay.Stay(name, level, place))

  lemma StaysIsCorrect()
    requires S.Correct(PlaceSchema())
    requires T.AlwaysFits(PlaceSchema())
    ensures T.CorrectFields(Stays.fields)
  {
    T.SimpleTypesAreCorrect();
    T.ChoiceIsCorrect(LevelNames);
    T.JsonOfIsCorrect(PlaceSchema());
    T.Table3IsCorrect(
      "stays",
      StayName.From((x: Stay) => x.name),
      StayLevel.From((x: Stay) => x.level),
      StayPlace.From((x: Stay) => x.place),
      (name, level, place) => Stay.Stay(name, level, place));
  }
}

module Trips_InsideDerived {
  import opened Std.Wrappers
  import opened Trips.Inside
  import S = Plus.Schema

  function TicketSchema(): S.Schema<Ticket> {
    S.Object1(
      "Ticket",
      S.Required("number", S.Nats(), (x: Ticket) => x.number),
      (number) => Ticket.Ticket(number))
  }

  lemma TicketSchemaIsCorrect()
    ensures S.Correct(TicketSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("number", S.Nats(), Option.None, "");
    S.Object1IsCorrect(
      "Ticket",
      S.Required("number", S.Nats(), (x: Ticket) => x.number),
      (number) => Ticket.Ticket(number));
  }
}
