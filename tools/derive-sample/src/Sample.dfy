// Every note that `derive` knows, once at least. Sample.derived.dfy is what it writes for them.
module Sample {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Schema

  datatype {:json} Level = Low | Normal | {:name "very-high"} VeryHigh

  datatype {:json} Place = Place({:decimals 6} latitude: int, {:decimals 6} longitude: int)

  // Both: as JSON, and as a row. Comments with {:notes} and "quotes are not read, and neither is this ( .
  // Notes on lines of their own are the same as notes on one line; both are here.
  datatype
    {:json}
    {:table "work-items"}
  Item = Item(
    {:generated}
    id: nat,

    {:between 1, 200}
    {:about "What to do, or \"-\""}
    title: string,

    {:name "lvl"} {:column "importance"} level: Level,
    {:time} dueTime: Option<int>,
    {:between -5, 5} shift: int,
    done: bool,
    {:stored T.JsonOf(PlaceSchema())} place: Place)

  datatype {:json} Search = Search(
    {:default Normal} level: Level,
    {:between 1, 100} {:default 20} size: nat,
    {:between 1, 20} {:most 10} words: seq<string>,
    near: Option<Place>,
    {:most 3} grid: seq<seq<nat>>,
    {:schema Schema.Positives(9)} least: Schema.Positive,
    {:between 1, 9} most: Schema.Positive)

  // Several constructors, some with fields: {"kind":"moved","to":...}.
  datatype {:json} {:tag "kind"} Event =
    | Ready
    | Moved({:between 1, 9} number: nat, to: Option<Place>, {:default []} {:most 3} steps: seq<nat>, {:time} due: Schema.Edit<int>)
    | {:name "sized"} {:about "Both sizes"} Resized(number: nat, size: Schema.Positive)
    | Named({:between 1, 20} name: string)

  datatype {:json} Change = Change({:between 1, 200} title: Option<string>, {:time} {:about "null removes it"} due: Schema.Edit<int>, level: Level)

  // What Change says, on the row. `title` is no column here.
  datatype {:table "tickets"} {:changes "Change", "title"} TicketRow = TicketRow({:generated} id: nat, due: Option<int>, level: Option<Level>)

  datatype {:table "parts"} PartRow = PartRow(
    {:key} code: string,
    {:references ItemId, Cascade} item: nat,
    {:references PartCode, SetNull} parent: Option<string>,
    {:unique} tokenHash: seq<uint8>,
    {:initially 1 /* for old rows */} count: int := 1,
    level: Option<Level>,
    userID: int,
    {:initially 1} boxes: Schema.Positive)

  // As many fields as there can be, and most of them with a default: the solver has to do them one by one.
  datatype {:json} Options = Options(
    {:default Normal} level: Level,
    {:default 5} {:between 1, 9} count: nat,
    {:default "a"} word: string,
    {:default false} quiet: bool,
    {:default []} tags: seq<string>,
    {:decimals 3} {:default -1500} money: int,
    {:default -3} least: int,
    {:time} due: Option<int>,
    {:about "for people"} note: Option<string>,
    {:between 0, 100} {:most 2} scores: Option<seq<nat>>)

  // A field with the name of its datatype.
  datatype {:json} {:table "marks"} Mark = Mark({:key} id: nat, {:default 0} Mark: int)

  // Without notes: derive does nothing for it.
  datatype Tree<T> = Leaf | Node(left: Tree<T>, value: T, right: Tree<T>)
}

// Types of another module: open it, and what derive wrote for it.
module Trips {
  import opened Std.Wrappers
  import opened Sample
  import opened SampleDerived
  import opened Plus.Json

  // The name None is not in the way of Option.None.
  datatype {:json} Rest = None | Short

  datatype {:json} Trip = Trip(start: Place, stop: Option<Place>, rest: Option<Rest>)

  // Another one with several constructors inside of an Option, and a type of Plus.
  datatype {:json} Entry = Seen(last: Option<Event>, first: Event) | Noted({:schema S.Anything()} data: Json)

  datatype {:json} Diary = Diary(entry: Option<Entry>)

  datatype {:table "stays"} Stay = Stay({:key} name: string, {:stored T.Choice(LevelNames)} level: Level, {:stored T.JsonOf(PlaceSchema())} place: Place)

  module Inside {
    datatype {:json} Ticket = Ticket(number: nat)
  }
}

// What the lemmas ask for can be proved, also when it comes from another module.
module SampleProofs {
  import opened Std.Wrappers
  import S = Plus.Schema
  import T = Plus.Tables
  import opened Sample
  import opened SampleDerived
  import opened TripsDerived
  import opened Trips_InsideDerived

  // A change of one field changes one column.
  lemma OneChange(x: Change)
    requires x.due.Keep?
    ensures TicketChanges(x) == [TicketLevel.To(Option.Some(x.level))]
  {}

  lemma All()
    requires T.AlwaysFits(PlaceSchema())
    ensures S.Correct(TripSchema()) && S.Correct(TicketSchema()) && S.Correct(EventSchema()) && S.Correct(DiarySchema()) && S.Correct(OptionsSchema()) && S.Correct(MarkSchema())
  {
    PlaceSchemaIsCorrect();
    TripSchemaIsCorrect();
    StaysIsCorrect();
    WorkItemsIsCorrect();
    PartsIsCorrect();
    TicketSchemaIsCorrect();
    EventSchemaIsCorrect();
    TicketsIsCorrect();
    EntrySchemaIsCorrect();
    DiarySchemaIsCorrect();
    OptionsSchemaIsCorrect();
    MarkSchemaIsCorrect();
    MarksIsCorrect();
  }
}
