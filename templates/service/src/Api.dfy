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
    Get("/notes", OptionalQuery("search", StringsBetween(1, 100)).And(OptionalQuery("after", StringsBetween(1, 4096)))
                    .And(QueryOr("limit", Positives(100), 20)).To(Store.Newest))
      .Returns(Parts("NotePart", NoteSchema())).Summary("The newest notes, and in `next` the `after` for those behind them")
      .Tool("list_notes", "Lists the newest notes, or those that contain a text. For more, ask again with `next` as `after`."),
    Post("/notes", Body(NewNoteSchema()).To(Store.Add))
      .Creates(NoteSchema(), PlaceOf).Summary("Add a note").Tool("add_note"),
    Get("/notes/{id}", Path("id", Ids()).To(Store.Read))
      .Returns(NoteSchema()).AnswersOnly(404).Summary("One note").Tool("read_note"),
    Delete("/notes/{id}", Path("id", Ids()).To(Store.Remove))
      .ReturnsNothing().AnswersOnly(404).Summary("Remove a note")]

  const NotesApp := App("Notes", "1.0", NoteEndpoints, Store.Migrations, instructions := "The notes of the user.")
}
