// What there is to do, and what can happen to it. Nothing here knows of pages.
module TodoModel {
  datatype {:json} Thing = Thing(id: nat, text: string, done: bool)

  // Each can be found by its id.
  predicate HaveOwnIds(things: seq<Thing>) {
    forall i, j :: 0 <= i < j < |things| ==> things[i].id != things[j].id
  }

  function NextId(things: seq<Thing>): (id: nat)
    ensures forall thing <- things :: thing.id < id
  {
    if things == [] then 1
    else
      var rest := NextId(things[1..]);
      assert forall thing <- things :: thing == things[0] || thing in things[1..];
      if things[0].id < rest then rest else things[0].id + 1
  }

  function Added(things: seq<Thing>, text: string): (all: seq<Thing>)
    ensures HaveOwnIds(things) ==> HaveOwnIds(all)
  {
    if text == "" then things else things + [Thing(NextId(things), text, false)]
  }

  // Done, or not done after all. The others stay as they are.
  function Toggled(things: seq<Thing>, id: nat): (all: seq<Thing>)
    ensures |all| == |things|
    ensures forall i :: 0 <= i < |things| ==> all[i] == if things[i].id == id then things[i].(done := !things[i].done) else things[i]
    ensures HaveOwnIds(things) ==> HaveOwnIds(all)
  {
    seq(|things|, i requires 0 <= i < |things| => if things[i].id == id then things[i].(done := !things[i].done) else things[i])
  }

  // Those that are still to do, and no other one is lost when the rest goes.
  function Open(things: seq<Thing>): (open: seq<Thing>)
    ensures |open| <= |things|
    ensures forall thing :: thing in open <==> thing in things && !thing.done
    ensures HaveOwnIds(things) ==> HaveOwnIds(open)
  {
    if things == [] then []
    else
      assert things == [things[0]] + things[1..];
      (if things[0].done then [] else [things[0]]) + Open(things[1..])
  }
}
