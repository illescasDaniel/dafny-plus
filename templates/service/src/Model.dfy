// What the service is about, and how it looks as JSON.
module NotesModel {
  import S = Plus.Schema

  datatype Note = Note(id: nat, text: string, created: int)

  function NoteSchema(): S.Schema<Note> {
    S.Object3("Note", S.Required("id", S.Nats()), S.Required("text", S.Strings()), S.Required("created", S.Times()),
              (id: nat, text: string, created: int) => Note(id, text, created), (n: Note) => (n.id, n.text, n.created))
  }

  function NewNote(): S.Schema<string> {
    S.Object1("NewNote", S.Required("text", S.StringsBetween(1, 1000)), (text: string) => text, (text: string) => text)
  }
}
