// What a note is, and what can happen to a list of them. Nothing here knows of windows.
module ListModel {
  datatype {:json} Note = Note(id: nat, text: string, done: bool)

  // Each note can be found by its id.
  predicate HaveOwnIds(notes: seq<Note>) {
    forall i, j :: 0 <= i < j < |notes| ==> notes[i].id != notes[j].id
  }

  function NextId(notes: seq<Note>): (id: nat)
    ensures forall note <- notes :: note.id < id
  {
    if notes == [] then 1
    else
      var rest := NextId(notes[1..]);
      assert forall note <- notes :: note == notes[0] || note in notes[1..];
      if notes[0].id < rest then rest else notes[0].id + 1
  }

  function Added(notes: seq<Note>, text: string): (all: seq<Note>)
    ensures |all| == |notes| + 1
    ensures HaveOwnIds(notes) ==> HaveOwnIds(all)
  {
    notes + [Note(NextId(notes), text, false)]
  }

  // Done, or not done after all. The others stay as they are.
  function Toggled(notes: seq<Note>, id: nat): (all: seq<Note>)
    ensures |all| == |notes|
    ensures forall i :: 0 <= i < |notes| ==> all[i] == if notes[i].id == id then notes[i].(done := !notes[i].done) else notes[i]
    ensures HaveOwnIds(notes) ==> HaveOwnIds(all)
  {
    seq(|notes|, i requires 0 <= i < |notes| => if notes[i].id == id then notes[i].(done := !notes[i].done) else notes[i])
  }

  function AsText(notes: seq<Note>): string {
    if notes == [] then "" else (if notes[0].done then "[x] " else "[ ] ") + notes[0].text + "\n" + AsText(notes[1..])
  }
}
