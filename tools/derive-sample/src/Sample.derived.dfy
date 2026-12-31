// Written by derive, from the datatypes in Sample.dfy. Change those, and run it again.
module SampleDerived {
  import opened Std.Wrappers
  import opened Sample
  import opened Std.BoundedInts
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
    assert S.CorrectFields(S.One("latitude", S.Decimals(6), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.DecimalsAreCorrect(6);
      S.OneIsCorrect("latitude", S.Decimals(6), Option.None, "");
    }
    assert S.CorrectFields(S.One("longitude", S.Decimals(6), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.DecimalsAreCorrect(6);
      S.OneIsCorrect("longitude", S.Decimals(6), Option.None, "");
    }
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
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("title", S.StringsBetween(1, 200), Option.None, "What to do, or \"-\"")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 200);
      S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "What to do, or \"-\"");
    }
    assert S.CorrectFields(S.One("lvl", LevelSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      LevelSchemaIsCorrect();
      S.OneIsCorrect("lvl", LevelSchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("dueTime", S.OptionOf(S.Times()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OptionOfIsCorrect(S.Times());
      S.OneIsCorrect("dueTime", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("shift", S.IntsBetween(-5, 5), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(-5, 5, 0, 0);
      S.OneIsCorrect("shift", S.IntsBetween(-5, 5), Option.None, "");
    }
    assert S.CorrectFields(S.One("done", S.Bools(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("done", S.Bools(), Option.None, "");
    }
    assert S.CorrectFields(S.One("place", PlaceSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      PlaceSchemaIsCorrect();
      S.OneIsCorrect("place", PlaceSchema(), Option.None, "");
    }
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
    assert S.CorrectFields(S.One("level", LevelSchema(), Option.Some(Normal), "")) by {
      S.SimpleSchemasAreCorrect();
      LevelSchemaIsCorrect();
      S.OneIsCorrect("level", LevelSchema(), Option.Some(Normal), "");
    }
    assert S.CorrectFields(S.One("size", S.NatsBetween(1, 100), Option.Some(20), "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(1, 100);
      S.OneIsCorrect("size", S.NatsBetween(1, 100), Option.Some(20), "");
    }
    assert S.CorrectFields(S.One("words", S.ListOf(S.StringsBetween(1, 20), Option.Some(10)), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 20);
      S.ListOfIsCorrect(S.StringsBetween(1, 20), Option.Some(10));
      S.OneIsCorrect("words", S.ListOf(S.StringsBetween(1, 20), Option.Some(10)), Option.None, "");
    }
    assert S.CorrectFields(S.One("near", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      PlaceSchemaIsCorrect();
      S.OptionOfIsCorrect(PlaceSchema());
      S.OneIsCorrect("near", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("grid", S.ListOf(S.ListOf(S.Nats()), Option.Some(3)), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.ListOfIsCorrect(S.Nats(), Option.None);
      S.ListOfIsCorrect(S.ListOf(S.Nats()), Option.Some(3));
      S.OneIsCorrect("grid", S.ListOf(S.ListOf(S.Nats()), Option.Some(3)), Option.None, "");
    }
    assert S.CorrectFields(S.One("least", Schema.Positives(9), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("least", Schema.Positives(9), Option.None, "");
    }
    assert S.CorrectFields(S.One("most", S.Positives(9), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.PositivesIsCorrect(9);
      S.OneIsCorrect("most", S.Positives(9), Option.None, "");
    }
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

  const EventCases: seq<S.Case<Event>> := [Event_Ready(), Event_Moved(), Event_Resized(), Event_Named()]

  function EventSchema(): S.Schema<Event> { S.Union("Event", "kind", EventCases) }

  function Event__Number(x: Event): (i: nat)
    ensures i < 4
  {
    match x
    case Ready => 0
    case Moved(_, _, _, _) => 1
    case Resized(_, _) => 2
    case Named(_) => 3
  }

  function Event_Ready(): S.Case<Event> {
    S.JustName("ready", Event.Ready, (x: Event) => x.Ready?, "")
  }

  lemma Event_ReadyIsCorrect()
    ensures S.IsCase(Event_Ready(), "kind", "ready", Event__Number, 0)
  {
    S.SimpleSchemasAreCorrect();
    S.JustNameIsCorrect("ready", Event.Ready, (x: Event) => x.Ready?, "");
  }

  function Event_Moved(): S.Case<Event> {
    S.CaseOf("moved", S.Both(S.One("number", S.NatsBetween(1, 9), Option.None, ""), S.Both(S.One("to", S.OptionOf(PlaceSchema()), Option.Some(Option.None), ""), S.Both(S.One("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), ""), S.OneEdit("due", S.Times(), "")))),
      (a: (nat, (Option<Place>, (seq<nat>, S.Edit<int>)))) => Event.Moved(a.0, a.1.0, a.1.1.0, a.1.1.1),
      (x: Event) => if x.Moved? then Option.Some((x.number, (x.to, (x.steps, x.due)))) else Option.None, "")
  }

  lemma Event_MovedIsCorrect()
    ensures S.IsCase(Event_Moved(), "kind", "moved", Event__Number, 1)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("number", S.NatsBetween(1, 9), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(1, 9);
      S.OneIsCorrect("number", S.NatsBetween(1, 9), Option.None, "");
    }
    assert S.CorrectFields(S.One("to", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      PlaceSchemaIsCorrect();
      S.OptionOfIsCorrect(PlaceSchema());
      S.OneIsCorrect("to", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), "")) by {
      S.SimpleSchemasAreCorrect();
      S.ListOfIsCorrect(S.Nats(), Option.Some(3));
      S.OneIsCorrect("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), "");
    }
    assert S.CorrectFields(S.OneEdit("due", S.Times(), "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.EditableIsCorrect("due", S.Times(), "");
    }
    S.BothIsCorrect(S.One("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), ""), S.OneEdit("due", S.Times(), ""));
    S.BothIsCorrect(S.One("to", S.OptionOf(PlaceSchema()), Option.Some(Option.None), ""), S.Both(S.One("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), ""), S.OneEdit("due", S.Times(), "")));
    S.BothIsCorrect(S.One("number", S.NatsBetween(1, 9), Option.None, ""), S.Both(S.One("to", S.OptionOf(PlaceSchema()), Option.Some(Option.None), ""), S.Both(S.One("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), ""), S.OneEdit("due", S.Times(), ""))));
    S.CaseIsCorrect("moved", S.Both(S.One("number", S.NatsBetween(1, 9), Option.None, ""), S.Both(S.One("to", S.OptionOf(PlaceSchema()), Option.Some(Option.None), ""), S.Both(S.One("steps", S.ListOf(S.Nats(), Option.Some(3)), Option.Some([]), ""), S.OneEdit("due", S.Times(), "")))),
      (a: (nat, (Option<Place>, (seq<nat>, S.Edit<int>)))) => Event.Moved(a.0, a.1.0, a.1.1.0, a.1.1.1),
      (x: Event) => if x.Moved? then Option.Some((x.number, (x.to, (x.steps, x.due)))) else Option.None, "");
  }

  function Event_Resized(): S.Case<Event> {
    S.CaseOf("sized", S.Both(S.One("number", S.Nats(), Option.None, ""), S.One("size", S.Positives(S.MostId), Option.None, "")),
      (a: (nat, S.Positive)) => Event.Resized(a.0, a.1),
      (x: Event) => if x.Resized? then Option.Some((x.number, x.size)) else Option.None, "Both sizes")
  }

  lemma Event_ResizedIsCorrect()
    ensures S.IsCase(Event_Resized(), "kind", "sized", Event__Number, 2)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("number", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("number", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("size", S.Positives(S.MostId), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.PositivesIsCorrect(S.MostId);
      S.OneIsCorrect("size", S.Positives(S.MostId), Option.None, "");
    }
    S.BothIsCorrect(S.One("number", S.Nats(), Option.None, ""), S.One("size", S.Positives(S.MostId), Option.None, ""));
    S.CaseIsCorrect("sized", S.Both(S.One("number", S.Nats(), Option.None, ""), S.One("size", S.Positives(S.MostId), Option.None, "")),
      (a: (nat, S.Positive)) => Event.Resized(a.0, a.1),
      (x: Event) => if x.Resized? then Option.Some((x.number, x.size)) else Option.None, "Both sizes");
  }

  function Event_Named(): S.Case<Event> {
    S.CaseOf("named", S.One("name", S.StringsBetween(1, 20), Option.None, ""),
      (a: string) => Event.Named(a),
      (x: Event) => if x.Named? then Option.Some(x.name) else Option.None, "")
  }

  lemma Event_NamedIsCorrect()
    ensures S.IsCase(Event_Named(), "kind", "named", Event__Number, 3)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("name", S.StringsBetween(1, 20), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 20);
      S.OneIsCorrect("name", S.StringsBetween(1, 20), Option.None, "");
    }
    S.CaseIsCorrect("named", S.One("name", S.StringsBetween(1, 20), Option.None, ""),
      (a: string) => Event.Named(a),
      (x: Event) => if x.Named? then Option.Some(x.name) else Option.None, "");
  }

  lemma EventSchemaIsCorrect()
    ensures S.Correct(EventSchema()) && forall x :: !EventSchema().write(x).Null?
  {
    hide *;
    reveal EventCases, EventSchema;
    Event_ReadyIsCorrect();
    Event_MovedIsCorrect();
    Event_ResizedIsCorrect();
    Event_NamedIsCorrect();
    S.MadeOfIsCorrect("Event", "kind", EventCases, ["ready", "moved", "sized", "named"], Event__Number);
  }

  function ChangeSchema(): S.Schema<Change> {
    S.Object3(
      "Change",
      S.Optional("title", S.StringsBetween(1, 200), (x: Change) => x.title),
      S.Editable("due", S.Times(), (x: Change) => x.due, "null removes it"),
      S.Required("level", LevelSchema(), (x: Change) => x.level),
      (title, due, level) => Change.Change(title, due, level))
  }

  lemma ChangeSchemaIsCorrect()
    ensures S.Correct(ChangeSchema())
  {
    assert S.CorrectFields(S.One("title", S.OptionOf(S.StringsBetween(1, 200)), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 200);
      S.OptionOfIsCorrect(S.StringsBetween(1, 200));
      S.OneIsCorrect("title", S.OptionOf(S.StringsBetween(1, 200)), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.OneEdit("due", S.Times(), "null removes it")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.EditableIsCorrect("due", S.Times(), "null removes it");
    }
    assert S.CorrectFields(S.One("level", LevelSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      LevelSchemaIsCorrect();
      S.OneIsCorrect("level", LevelSchema(), Option.None, "");
    }
    S.Object3IsCorrect(
      "Change",
      S.Optional("title", S.StringsBetween(1, 200), (x: Change) => x.title),
      S.Editable("due", S.Times(), (x: Change) => x.due, "null removes it"),
      S.Required("level", LevelSchema(), (x: Change) => x.level),
      (title, due, level) => Change.Change(title, due, level));
  }

  const TicketId := T.Col("tickets", "id", T.Nats()).Generated()
  const TicketDue := T.Col("tickets", "due", T.Nullable(T.Ints()))
  const TicketLevel := T.Col("tickets", "level", T.Nullable(T.Choice(LevelNames)))
  const Tickets: T.Table<TicketRow> := T.Table3(
    "tickets",
    TicketId.From((x: TicketRow) => x.id),
    TicketDue.From((x: TicketRow) => x.due),
    TicketLevel.From((x: TicketRow) => x.level),
    (id, due, level) => TicketRow.TicketRow(id, due, level))

  lemma TicketsIsCorrect()
    ensures T.CorrectFields(Tickets.fields)
  {
    T.SimpleTypesAreCorrect();
    T.NullableIsCorrect(T.Ints());
    T.ChoiceIsCorrect(LevelNames);
    T.NullableIsCorrect(T.Choice(LevelNames));
    T.Table3IsCorrect(
      "tickets",
      TicketId.From((x: TicketRow) => x.id),
      TicketDue.From((x: TicketRow) => x.due),
      TicketLevel.From((x: TicketRow) => x.level),
      (id, due, level) => TicketRow.TicketRow(id, due, level));
  }

  // Not title: other code does that.
  function TicketChanges(x: Change): (all: seq<T.Assignment>)
    ensures (x.due.Clear? ==> TicketDue.To(Option.None) in all) && (x.due.SetTo? ==> TicketDue.To(Option.Some(x.due.value)) in all)
    ensures TicketLevel.To(Option.Some(x.level)) in all
  {
    (if x.due.Clear? then [TicketDue.To(Option.None)] else if x.due.SetTo? then [TicketDue.To(Option.Some(x.due.value))] else [])
    + [TicketLevel.To(Option.Some(x.level))]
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

  function OptionsSchema(): S.Schema<Options> {
    S.Object10(
      "Options",
      S.Default("level", LevelSchema(), Normal, (x: Options) => x.level),
      S.Default("count", S.NatsBetween(1, 9), 5, (x: Options) => x.count),
      S.Default("word", S.Strings(), "a", (x: Options) => x.word),
      S.Default("quiet", S.Bools(), false, (x: Options) => x.quiet),
      S.Default("tags", S.ListOf(S.Strings()), [], (x: Options) => x.tags),
      S.Default("money", S.Decimals(3), -1500, (x: Options) => x.money),
      S.Default("least", S.Ints(), -3, (x: Options) => x.least),
      S.Optional("due", S.Times(), (x: Options) => x.due),
      S.Optional("note", S.Strings(), (x: Options) => x.note, "for people"),
      S.Optional("scores", S.ListOf(S.NatsBetween(0, 100), Option.Some(2)), (x: Options) => x.scores),
      (level, count, word, quiet, tags, money, least, due, note, scores) => Options.Options(level, count, word, quiet, tags, money, least, due, note, scores))
  }

  lemma OptionsSchemaIsCorrect()
    ensures S.Correct(OptionsSchema())
  {
    assert S.CorrectFields(S.One("level", LevelSchema(), Option.Some(Normal), "")) by {
      S.SimpleSchemasAreCorrect();
      LevelSchemaIsCorrect();
      S.OneIsCorrect("level", LevelSchema(), Option.Some(Normal), "");
    }
    assert S.CorrectFields(S.One("count", S.NatsBetween(1, 9), Option.Some(5), "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(1, 9);
      S.OneIsCorrect("count", S.NatsBetween(1, 9), Option.Some(5), "");
    }
    assert S.CorrectFields(S.One("word", S.Strings(), Option.Some("a"), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("word", S.Strings(), Option.Some("a"), "");
    }
    assert S.CorrectFields(S.One("quiet", S.Bools(), Option.Some(false), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("quiet", S.Bools(), Option.Some(false), "");
    }
    assert S.CorrectFields(S.One("tags", S.ListOf(S.Strings()), Option.Some([]), "")) by {
      S.SimpleSchemasAreCorrect();
      S.ListOfIsCorrect(S.Strings(), Option.None);
      S.OneIsCorrect("tags", S.ListOf(S.Strings()), Option.Some([]), "");
    }
    assert S.CorrectFields(S.One("money", S.Decimals(3), Option.Some(-1500), "")) by {
      S.SimpleSchemasAreCorrect();
      S.DecimalsAreCorrect(3);
      S.OneIsCorrect("money", S.Decimals(3), Option.Some(-1500), "");
    }
    assert S.CorrectFields(S.One("least", S.Ints(), Option.Some(-3), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("least", S.Ints(), Option.Some(-3), "");
    }
    assert S.CorrectFields(S.One("due", S.OptionOf(S.Times()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OptionOfIsCorrect(S.Times());
      S.OneIsCorrect("due", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("note", S.OptionOf(S.Strings()), Option.Some(Option.None), "for people")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Strings());
      S.OneIsCorrect("note", S.OptionOf(S.Strings()), Option.Some(Option.None), "for people");
    }
    assert S.CorrectFields(S.One("scores", S.OptionOf(S.ListOf(S.NatsBetween(0, 100), Option.Some(2))), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(0, 100);
      S.ListOfIsCorrect(S.NatsBetween(0, 100), Option.Some(2));
      S.OptionOfIsCorrect(S.ListOf(S.NatsBetween(0, 100), Option.Some(2)));
      S.OneIsCorrect("scores", S.OptionOf(S.ListOf(S.NatsBetween(0, 100), Option.Some(2))), Option.Some(Option.None), "");
    }
    S.Object10IsCorrect(
      "Options",
      S.Default("level", LevelSchema(), Normal, (x: Options) => x.level),
      S.Default("count", S.NatsBetween(1, 9), 5, (x: Options) => x.count),
      S.Default("word", S.Strings(), "a", (x: Options) => x.word),
      S.Default("quiet", S.Bools(), false, (x: Options) => x.quiet),
      S.Default("tags", S.ListOf(S.Strings()), [], (x: Options) => x.tags),
      S.Default("money", S.Decimals(3), -1500, (x: Options) => x.money),
      S.Default("least", S.Ints(), -3, (x: Options) => x.least),
      S.Optional("due", S.Times(), (x: Options) => x.due),
      S.Optional("note", S.Strings(), (x: Options) => x.note, "for people"),
      S.Optional("scores", S.ListOf(S.NatsBetween(0, 100), Option.Some(2)), (x: Options) => x.scores),
      (level, count, word, quiet, tags, money, least, due, note, scores) => Options.Options(level, count, word, quiet, tags, money, least, due, note, scores));
  }

  function MarkSchema(): S.Schema<Mark> {
    S.Object2(
      "Mark",
      S.Required("id", S.Nats(), (x: Mark) => x.id),
      S.Default("Mark", S.Ints(), 0, (x: Mark) => x.Mark),
      (a0, a1) => Mark.Mark(a0, a1))
  }

  lemma MarkSchemaIsCorrect()
    ensures S.Correct(MarkSchema())
  {
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("Mark", S.Ints(), Option.Some(0), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("Mark", S.Ints(), Option.Some(0), "");
    }
    S.Object2IsCorrect(
      "Mark",
      S.Required("id", S.Nats(), (x: Mark) => x.id),
      S.Default("Mark", S.Ints(), 0, (x: Mark) => x.Mark),
      (a0, a1) => Mark.Mark(a0, a1));
  }

  const MarkId := T.Col("marks", "id", T.Nats()).Key()
  const MarkMark := T.Col("marks", "mark", T.Ints())
  const Marks: T.Table<Mark> := T.Table2(
    "marks",
    MarkId.From((x: Mark) => x.id),
    MarkMark.From((x: Mark) => x.Mark),
    (a0, a1) => Mark.Mark(a0, a1))

  lemma MarksIsCorrect()
    ensures T.CorrectFields(Marks.fields)
  {
    T.SimpleTypesAreCorrect();
    T.Table2IsCorrect(
      "marks",
      MarkId.From((x: Mark) => x.id),
      MarkMark.From((x: Mark) => x.Mark),
      (a0, a1) => Mark.Mark(a0, a1));
  }
}

module TripsDerived {
  import opened Std.Wrappers
  import opened Trips
  import opened Sample
  import opened SampleDerived
  import opened Plus.Json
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
    assert S.CorrectFields(S.One("start", PlaceSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("start", PlaceSchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("stop", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(PlaceSchema());
      S.OneIsCorrect("stop", S.OptionOf(PlaceSchema()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("rest", S.OptionOf(RestSchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      RestSchemaIsCorrect();
      S.OptionOfIsCorrect(RestSchema());
      S.OneIsCorrect("rest", S.OptionOf(RestSchema()), Option.Some(Option.None), "");
    }
    S.Object3IsCorrect(
      "Trip",
      S.Required("start", PlaceSchema(), (x: Trip) => x.start),
      S.Optional("stop", PlaceSchema(), (x: Trip) => x.stop),
      S.Optional("rest", RestSchema(), (x: Trip) => x.rest),
      (start, stop, rest) => Trip.Trip(start, stop, rest));
  }

  const EntryCases: seq<S.Case<Entry>> := [Entry_Seen(), Entry_Noted()]

  function EntrySchema(): S.Schema<Entry> { S.Union("Entry", "type", EntryCases) }

  function Entry__Number(x: Entry): (i: nat)
    ensures i < 2
  {
    match x
    case Seen(_, _) => 0
    case Noted(_) => 1
  }

  function Entry_Seen(): S.Case<Entry> {
    S.CaseOf("seen", S.Both(S.One("last", S.OptionOf(EventSchema()), Option.Some(Option.None), ""), S.One("first", EventSchema(), Option.None, "")),
      (a: (Option<Event>, Event)) => Entry.Seen(a.0, a.1),
      (x: Entry) => if x.Seen? then Option.Some((x.last, x.first)) else Option.None, "")
  }

  lemma Entry_SeenIsCorrect()
    requires S.Correct(EventSchema())
    requires forall x :: !EventSchema().write(x).Null?
    ensures S.IsCase(Entry_Seen(), "type", "seen", Entry__Number, 0)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("last", S.OptionOf(EventSchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(EventSchema());
      S.OneIsCorrect("last", S.OptionOf(EventSchema()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("first", EventSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("first", EventSchema(), Option.None, "");
    }
    S.BothIsCorrect(S.One("last", S.OptionOf(EventSchema()), Option.Some(Option.None), ""), S.One("first", EventSchema(), Option.None, ""));
    S.CaseIsCorrect("seen", S.Both(S.One("last", S.OptionOf(EventSchema()), Option.Some(Option.None), ""), S.One("first", EventSchema(), Option.None, "")),
      (a: (Option<Event>, Event)) => Entry.Seen(a.0, a.1),
      (x: Entry) => if x.Seen? then Option.Some((x.last, x.first)) else Option.None, "");
  }

  function Entry_Noted(): S.Case<Entry> {
    S.CaseOf("noted", S.One("data", S.Anything(), Option.None, ""),
      (a: Json) => Entry.Noted(a),
      (x: Entry) => if x.Noted? then Option.Some(x.data) else Option.None, "")
  }

  lemma Entry_NotedIsCorrect()
    requires S.Correct(S.Anything())
    ensures S.IsCase(Entry_Noted(), "type", "noted", Entry__Number, 1)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("data", S.Anything(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("data", S.Anything(), Option.None, "");
    }
    S.CaseIsCorrect("noted", S.One("data", S.Anything(), Option.None, ""),
      (a: Json) => Entry.Noted(a),
      (x: Entry) => if x.Noted? then Option.Some(x.data) else Option.None, "");
  }

  lemma EntrySchemaIsCorrect()
    requires S.Correct(EventSchema())
    requires forall x :: !EventSchema().write(x).Null?
    requires S.Correct(S.Anything())
    ensures S.Correct(EntrySchema()) && forall x :: !EntrySchema().write(x).Null?
  {
    hide *;
    reveal EntryCases, EntrySchema;
    Entry_SeenIsCorrect();
    Entry_NotedIsCorrect();
    S.MadeOfIsCorrect("Entry", "type", EntryCases, ["seen", "noted"], Entry__Number);
  }

  function DiarySchema(): S.Schema<Diary> {
    S.Object1(
      "Diary",
      S.Optional("entry", EntrySchema(), (x: Diary) => x.entry),
      (entry) => Diary.Diary(entry))
  }

  lemma DiarySchemaIsCorrect()
    requires S.Correct(EventSchema())
    requires forall x :: !EventSchema().write(x).Null?
    requires S.Correct(S.Anything())
    ensures S.Correct(DiarySchema())
  {
    assert S.CorrectFields(S.One("entry", S.OptionOf(EntrySchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      EntrySchemaIsCorrect();
      S.OptionOfIsCorrect(EntrySchema());
      S.OneIsCorrect("entry", S.OptionOf(EntrySchema()), Option.Some(Option.None), "");
    }
    S.Object1IsCorrect(
      "Diary",
      S.Optional("entry", EntrySchema(), (x: Diary) => x.entry),
      (entry) => Diary.Diary(entry));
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
    assert S.CorrectFields(S.One("number", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("number", S.Nats(), Option.None, "");
    }
    S.Object1IsCorrect(
      "Ticket",
      S.Required("number", S.Nats(), (x: Ticket) => x.number),
      (number) => Ticket.Ticket(number));
  }
}
