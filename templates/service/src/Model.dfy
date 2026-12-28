// What the service is about, and how it looks as JSON.
module NotesModel {
  import S = Plus.Schema

  datatype Note = Note(id: nat, text: string, created: int)

  function NoteSchema(): S.Schema<Note> {
    S.Object3("Note",
      S.Required("id", S.Nats(), from := (n: Note) => n.id),
      S.Required("text", S.Strings(), from := (n: Note) => n.text),
      S.Required("created", S.Times(), from := (n: Note) => n.created),
      make := (id, text, created) => Note(id, text, created))
  }

  function NewNote(): S.Schema<string> {
    S.Object1("NewNote", S.Required("text", S.StringsBetween(1, 1000), from := (text: string) => text), make := text => text)
  }
}
