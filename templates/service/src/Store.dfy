// The database: the history of its tables, and what the service does with them. Every function returns a plan, which does
// nothing by itself: the server performs it, in one transaction.
module NotesStore {
  import opened Std.Wrappers
  import opened Plus.Plans
  import opened Plus.Schema
  import opened Plus.Tables
  import Plus.Db
  import opened NotesModel
  import opened NotesModelDerived

  // Only add to this list: a database remembers which of them it has seen.
  const Migrations := [Db.Migration("notes", [CreateStatement(Notes)])]

  function Found(search: Option<string>): Query<Note> {
    Notes.WhereSome(search, NoteText.Contains).OrderBy(NoteId.Descending())
  }

  // The newest first; with a text, only those that contain it. `after` is where the last answer ended.
  function Newest(search: Option<string>, after: Option<string>, limit: Positive): Plan<Part<Note>> {
    Continued(Found(search), after, limit)
  }

  function Read(id: nat): Plan<Note> { Find(Notes.Where(NoteId.Is(id)), "There is no such note.") }

  // The database gives the note its number.
  function Add(note: NewNote): Plan<Note> {
    Now().Then((now: int) => Insert(Notes, Note(0, note.text, now)))
  }

  function Remove(id: nat): Plan<()> { MustChange(DeleteWhere(Notes, NoteId.Is(id)), "There is no such note.") }

  // Plans are values, so there can be proofs about them: whatever is in the database, listing notes changes nothing.
  lemma ListingOnlyReads(search: Option<string>, after: Option<string>, limit: Positive)
    ensures OnlyReads(Newest(search, after, limit))
  {
    ContinuedOnlyReads(Found(search), after, limit);
  }
}
