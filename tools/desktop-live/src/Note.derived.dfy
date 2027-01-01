// Written by derive, from the datatypes in Note.dfy. Change those, and run it again.
module NotesDerived {
  import opened Std.Wrappers
  import opened Notes
  import S = Plus.Schema

  function NoteSchema(): S.Schema<Note> {
    S.Object3(
      "Note",
      S.Required("title", S.Strings(), (x: Note) => x.title),
      S.Required("done", S.Bools(), (x: Note) => x.done),
      S.Optional("stars", S.Ints(), (x: Note) => x.stars),
      (title, done, stars) => Note.Note(title, done, stars))
  }

  lemma NoteSchemaIsCorrect()
    ensures S.Correct(NoteSchema())
  {
    assert S.CorrectFields(S.One("title", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("title", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("done", S.Bools(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("done", S.Bools(), Option.None, "");
    }
    assert S.CorrectFields(S.One("stars", S.OptionOf(S.Ints()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Ints());
      S.OneIsCorrect("stars", S.OptionOf(S.Ints()), Option.Some(Option.None), "");
    }
    S.Object3IsCorrect(
      "Note",
      S.Required("title", S.Strings(), (x: Note) => x.title),
      S.Required("done", S.Bools(), (x: Note) => x.done),
      S.Optional("stars", S.Ints(), (x: Note) => x.stars),
      (title, done, stars) => Note.Note(title, done, stars));
  }
}
