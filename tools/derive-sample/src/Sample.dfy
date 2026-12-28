// Every note that `derive` knows, once at least. Sample.derived.dfy is what it writes for them.
module Sample {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Schema

  datatype {:json} Level = Low | Normal | {:name "very-high"} VeryHigh

  datatype {:json} Place = Place({:decimals 6} latitude: int, {:decimals 6} longitude: int)

  // Both: as JSON, and as a row. Comments with {:notes} and "quotes are not read, and neither is this ( .
  datatype {:json} {:table "work-items"} Item = Item(
    {:generated} id: nat,
    {:between 1, 200} {:about "What to do, or \"-\""} title: string,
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

  datatype {:json} Change = Change({:between 1, 200} title: Option<string>, {:time} {:about "null removes it"} due: Schema.Edit<int>)

  datatype {:table "parts"} PartRow = PartRow(
    {:key} code: string,
    {:references ItemId, Cascade} item: nat,
    {:references PartCode, SetNull} parent: Option<string>,
    {:unique} tokenHash: seq<uint8>,
    {:initially 1 /* for old rows */} count: int := 1,
    level: Option<Level>,
    userID: int,
    {:initially 1} boxes: Schema.Positive)

  // Without notes: derive does nothing for it.
  datatype Tree<T> = Leaf | Node(left: Tree<T>, value: T, right: Tree<T>)
}

// Types of another module: open it, and what derive wrote for it.
module Trips {
  import opened Std.Wrappers
  import opened Sample
  import opened SampleDerived

  // The name None is not in the way of Option.None.
  datatype {:json} Rest = None | Short

  datatype {:json} Trip = Trip(start: Place, stop: Option<Place>, rest: Option<Rest>)

  datatype {:table "stays"} Stay = Stay({:key} name: string, {:stored T.Choice(LevelNames)} level: Level, {:stored T.JsonOf(PlaceSchema())} place: Place)

  module Inside {
    datatype {:json} Ticket = Ticket(number: nat)
  }
}

// What the lemmas ask for can be proved, also when it comes from another module.
module SampleProofs {
  import S = Plus.Schema
  import T = Plus.Tables
  import opened Sample
  import opened SampleDerived
  import opened TripsDerived
  import opened Trips_InsideDerived

  lemma All()
    requires T.AlwaysFits(PlaceSchema())
    ensures S.Correct(TripSchema()) && S.Correct(TicketSchema())
  {
    PlaceSchemaIsCorrect();
    TripSchemaIsCorrect();
    StaysIsCorrect();
    WorkItemsIsCorrect();
    PartsIsCorrect();
    TicketSchemaIsCorrect();
  }
}
