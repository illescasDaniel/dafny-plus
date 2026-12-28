// Every note that `derive` knows, once at least. Sample.derived.dfy is what it writes for them.
module Sample {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Schema
  import Plus.Tables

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
    {:stored Tables.JsonOf(PlaceSchema())} place: Place)

  datatype {:json} Search = Search(
    {:default Normal} level: Level,
    {:between 1, 100} {:default 20} size: nat,
    {:between 1, 20} {:most 10} words: seq<string>,
    near: Option<Place>,
    grid: seq<seq<nat>>,
    {:schema Schema.Positives(9)} least: Schema.Positive)

  datatype {:json} Change = Change({:between 1, 200} title: Option<string>, {:time} {:about "null removes it"} due: Schema.Edit<int>)

  datatype {:table "parts"} PartRow = PartRow(
    {:key} code: string,
    {:references ItemId, Cascade} item: nat,
    {:references PartCode, SetNull} parent: Option<string>,
    {:unique} tokenHash: seq<uint8>,
    {:initially 1} count: int,
    level: Option<Level>)

  // Without notes: derive does nothing for it.
  datatype Tree<T> = Leaf | Node(left: Tree<T>, value: T, right: Tree<T>)
}
