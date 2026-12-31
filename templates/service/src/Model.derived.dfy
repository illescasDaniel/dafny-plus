// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module NotesModelDerived {
  import opened Std.Wrappers
  import opened NotesModel
  import S = Plus.Schema
  import T = Plus.Tables

  function NoteSchema(): S.Schema<Note> {
    S.Object3(
      "Note",
      S.Required("id", S.Nats(), (x: Note) => x.id),
      S.Required("text", S.Strings(), (x: Note) => x.text),
      S.Required("created", S.Times(), (x: Note) => x.created),
      (id, text, created) => Note.Note(id, text, created))
  }

  lemma NoteSchemaIsCorrect()
    ensures S.Correct(NoteSchema())
  {
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("text", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("text", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("created", S.Times(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OneIsCorrect("created", S.Times(), Option.None, "");
    }
    S.Object3IsCorrect(
      "Note",
      S.Required("id", S.Nats(), (x: Note) => x.id),
      S.Required("text", S.Strings(), (x: Note) => x.text),
      S.Required("created", S.Times(), (x: Note) => x.created),
      (id, text, created) => Note.Note(id, text, created));
  }

  const NoteId := T.Col("notes", "id", T.Nats()).Generated()
  const NoteText := T.Col("notes", "text", T.Texts())
  const NoteCreated := T.Col("notes", "created", T.Ints())
  const Notes: T.Table<Note> := T.Table3(
    "notes",
    NoteId.From((x: Note) => x.id),
    NoteText.From((x: Note) => x.text),
    NoteCreated.From((x: Note) => x.created),
    (id, text, created) => Note.Note(id, text, created))

  lemma NotesIsCorrect()
    ensures T.CorrectFields(Notes.fields)
  {
    T.SimpleTypesAreCorrect();
    T.Table3IsCorrect(
      "notes",
      NoteId.From((x: Note) => x.id),
      NoteText.From((x: Note) => x.text),
      NoteCreated.From((x: Note) => x.created),
      (id, text, created) => Note.Note(id, text, created));
  }

  function NewNoteSchema(): S.Schema<NewNote> {
    S.Object1(
      "NewNote",
      S.Required("text", S.StringsBetween(1, 1000), (x: NewNote) => x.text),
      (text) => NewNote.NewNote(text))
  }

  lemma NewNoteSchemaIsCorrect()
    ensures S.Correct(NewNoteSchema())
  {
    assert S.CorrectFields(S.One("text", S.StringsBetween(1, 1000), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 1000);
      S.OneIsCorrect("text", S.StringsBetween(1, 1000), Option.None, "");
    }
    S.Object1IsCorrect(
      "NewNote",
      S.Required("text", S.StringsBetween(1, 1000), (x: NewNote) => x.text),
      (text) => NewNote.NewNote(text));
  }
}
