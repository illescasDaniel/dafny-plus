// The API: for every endpoint, what it reads from the request, and the function of the Store that gets it.
module NotesApi {
  import opened Plus.Rest
  import opened Plus.Schema
  import opened Plus.Web
  import opened NotesModel
  import opened NotesModelDerived
  import Plus.Format
  import Store = NotesStore

  function PlaceOf(note: Note): string { "/notes/" + Format.Nat(note.id) }

  // A `Tool` is an endpoint that language models can use as well, at /mcp.
  const NoteEndpoints: Endpoints := [
    Get("/notes", Input2(OptionalQuery("search", StringsBetween(1, 100)), QueryOr("limit", NatsBetween(1, 100), 20), Store.Newest))
      .Returns(ListOf(NoteSchema())).Summary("The newest notes")
      .Tool("list_notes", "Lists the newest notes, or those that contain a text."),
    Post("/notes", Input1(Body(NewNoteSchema()), Store.Add))
      .Creates(NoteSchema(), PlaceOf).Summary("Add a note").Tool("add_note"),
    Get("/notes/{id}", Input1(Path("id", Ids()), Store.Read))
      .Returns(NoteSchema()).AnswersOnly(404).Summary("One note").Tool("read_note"),
    Delete("/notes/{id}", Input1(Path("id", Ids()), Store.Remove))
      .ReturnsNothing().AnswersOnly(404).Summary("Remove a note")]

  const NotesApp := App("Notes", "1.0", NoteEndpoints, Store.Migrations, instructions := "The notes of the user.")
}
