// What the service is about, how it looks as JSON, and how it is kept. The notes in {: } are for `derive`, which writes
// Model.derived.dfy from them: NoteSchema() and NewNoteSchema(), the table Notes with its columns NoteId, NoteText and
// NoteCreated, and proofs that what is written is read back.
module NotesModel {
  datatype
    {:json}
    {:table "notes"}
  Note = Note(
    {:generated}
    id: nat,

    text: string,

    {:time}
    created: int)

  datatype {:json} NewNote = NewNote(
    {:between 1, 1000}
    text: string)
}
