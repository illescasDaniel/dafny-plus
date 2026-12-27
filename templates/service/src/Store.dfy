// The database of the service: its tables and their history. (In a module of its own, because Plus.Tables and Plus.Rest
// both have an `Ints`.)
module NotesStore {
  import opened Std.Wrappers
  import opened Plus.Tables
  import Plus.Db
  import opened NotesModel

  const Id := Col("notes", "id", Ints()).Generated()
  const Text := Col("notes", "text", Texts())
  const Created := Col("notes", "created", Ints())

  function NoteTable(): Table<Note> {
    Table3("notes", Id, Text, Created, (id: int, text: string, created: int) => Note(if id < 0 then 0 else id, text, created),
           (n: Note) => (n.id, n.text, n.created))
  }

  // Only add to this list: a database remembers which of them it has seen.
  function Migrations(): seq<Db.Migration> { [Db.Migration("notes", [CreateStatement(NoteTable())])] }

  // The newest first; with a text, only those that contain it.
  function Newest(search: Option<string>, limit: nat): Query<Note> {
    From(NoteTable()).WhereSome(search, (text: string) => Text.Contains(text)).OrderBy(Id.Descending()).Limit(limit)
  }

  function One(id: int): Query<Note> { From(NoteTable()).Where(Id.Is(id)) }
}
