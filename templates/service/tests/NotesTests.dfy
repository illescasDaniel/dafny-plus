// The service without a network, on a database in memory: a new one for every scenario, and for every case of one.
module NotesTests {
  import opened Std.Wrappers
  import opened Plus.Like
  import opened Plus.Test
  import opened NotesApi
  import opened NotesModel
  import opened NotesModelDerived
  import opened Plus.Schema
  import Plus.Sqlite

  // For one that runs somewhere there is Remote("http://localhost:8080"). Not with these: they add and delete notes, so nobody should need those there.
  method {:site} Open() returns (site: Site)
    decreases *
  {
    var db := Sqlite.OpenMemory();
    site := InProcess(NotesApp, db);
  }

  function AddNote(text: string): Step { Post("/notes", NewNoteSchema(), NewNote(text)) }

  function PartSchema(): Schema<Part<Note>> { Parts("NotePart", NoteSchema()) }

  function {:scenario} AddsANote(): Scenario {
    Scenario("a note is added, and can be read where the answer says")
      .When(AddNote("Buy milk"))
      .Then(Status(201))
      .Then(HasHeader("Location", "/notes/1"))
      .When(AtLocation(Get))
      .Then(Status(200))
      .Then(Has([("id", AnyNumber), ("text", Is("Buy milk"))]))
  }

  function {:scenario} FindsNothing(): Scenario {
    Scenario("a search that finds nothing")
      .Given(AddNote("Buy milk"))
      .When(Get("/notes?search=tea"))
      .Then(Status(200))
      .Then(BodyIs(PartSchema(), Part([], None)))
  }

  function {:scenario} GoesOnWithTheNextPage(): Scenario {
    Scenario("each page says where the next one begins")
      .Given(AddNote("Buy milk"))
      .Given(AddNote("Drink milk"))
      .When(Get("/notes?limit=1"))
      .Then(Has([("items[0].text", Is("Drink milk"))]))
      .When(Answered(PartSchema(), (part: Part<Note>) => Get("/notes?limit=1").With("after", part.next.GetOr(""))))
      .Then(Has([("items[0].text", Is("Buy milk")), ("next", Null)]))
  }

  function {:scenario} {:cases ["/notes?limit=1000", "/notes?after=x", "/notes/99999999999999999999"]} RefusesToRead(path: string): Scenario {
    Scenario("values that cannot be").When(Get(path)).Then(Status(422))
  }

  function {:scenario} {:cases [("", 422), ("milk", 201)]} ChecksTheText(text: string, status: nat): Scenario {
    Scenario("the text of a note").When(AddNote(text)).Then(Status(status))
  }

  function {:scenario} RemovesANote(): Scenario {
    Scenario("a note that is removed is gone")
      .Given(AddNote("Buy milk"))
      .When(AtLocation(Delete))
      .Then(Status(204))
      .When(Get("/notes/1"))
      .Then(Status(404))
  }

  // Hundreds of requests, made from what the endpoints say about themselves.
  function {:scenario} NothingBreaks(): Scenario {
    Scenario("whatever is asked, the answer is one that the API describes").When(Explore(NotesApp))
  }

  // A tool, called as language models do.
  function CallTool(name: string, arguments: string): Step {
    PostText("/mcp", "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"" + name + "\",\"arguments\":" + arguments + "}}")
      .WithHeader("Accept", "application/json, text/event-stream")
  }

  function {:scenario} {:cases [("add_note", @"{""text"":""Buy milk""}", "Buy milk"), ("list_notes", @"{""limit"":0}", @"""isError"":true")]}
    AnswersModels(tool: string, arguments: string, part: string): Scenario
  {
    Scenario("tools for models").When(CallTool(tool, arguments)).Then(Status(200)).Then(BodyContains(part))
  }
}
