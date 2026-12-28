// The database: its tables, their history, and what the service does with them. Every function returns a plan, which does
// nothing by itself: the server performs it, in one transaction.
module NotesStore {
  import opened Std.Wrappers
  import opened Plus.Plans
  import opened Plus.Tables
  import Plus.Db
  import opened NotesModel

  const Id := Col("notes", "id", Nats()).Generated()
  const Text := Col("notes", "text", Texts())
  const Created := Col("notes", "created", Ints())
  const Notes: Table<Note> := Table3("notes",
    Id.From((n: Note) => n.id),
    Text.From((n: Note) => n.text),
    Created.From((n: Note) => n.created),
    make := (id, text, created) => Note(id, text, created))

  // Only add to this list: a database remembers which of them it has seen.
  const Migrations := [Db.Migration("notes", [CreateStatement(Notes)])]

  // The newest first; with a text, only those that contain it.
  function Newest(search: Option<string>, limit: nat): Plan<seq<Note>> {
    All(Notes.WhereSome(search, Text.Contains).OrderBy(Id.Descending()).Limit(limit))
  }

  function Read(id: nat): Plan<Note> { Find(Notes.Where(Id.Is(id)), "There is no such note.") }

  // The database gives the note its number.
  function Add(text: string): Plan<Note> {
    Now().Then((now: int) => Insert(Notes, Note(0, text, now)))
  }

  function Remove(id: nat): Plan<()> { MustChange(DeleteWhere(Notes, Id.Is(id)), "There is no such note.") }

  // Plans are values, so there can be proofs about them: whatever is in the database, listing notes changes nothing.
  lemma ListingOnlyReads(search: Option<string>, limit: nat)
    ensures OnlyReads(Newest(search, limit))
  {
    AllOnlyReads(Notes.WhereSome(search, Text.Contains).OrderBy(Id.Descending()).Limit(limit));
  }
}
