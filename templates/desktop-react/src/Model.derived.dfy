// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module ListModelDerived {
  import opened Std.Wrappers
  import opened ListModel
  import S = Plus.Schema

  function NoteSchema(): S.Schema<Note> {
    S.Object3(
      "Note",
      S.Required("id", S.Nats(), (x: Note) => x.id),
      S.Required("text", S.Strings(), (x: Note) => x.text),
      S.Required("done", S.Bools(), (x: Note) => x.done),
      (id, text, done) => Note.Note(id, text, done))
  }

  lemma NoteSchemaIsCorrect()
    ensures S.Correct(NoteSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("id", S.Nats(), Option.None, "");
    S.OneIsCorrect("text", S.Strings(), Option.None, "");
    S.OneIsCorrect("done", S.Bools(), Option.None, "");
    S.Object3IsCorrect(
      "Note",
      S.Required("id", S.Nats(), (x: Note) => x.id),
      S.Required("text", S.Strings(), (x: Note) => x.text),
      S.Required("done", S.Bools(), (x: Note) => x.done),
      (id, text, done) => Note.Note(id, text, done));
  }
}
