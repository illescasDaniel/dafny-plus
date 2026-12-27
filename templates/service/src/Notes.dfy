// The API of the service: what it can be asked, and what it does then.
module Notes {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Rest
  import opened NotesModel
  import S = Plus.Schema
  import Plus.Clock
  import Plus.Console
  import Plus.Db
  import Plus.Format
  import Plus.RestServer
  import Store = NotesStore

  // ---------------------------------------------------------------- the API

  datatype Action =
    | List(search: Option<string>, limit: int)
    | Add(text: string)
    | Read(id: nat)
    | Remove(id: nat)

  function LimitInput(): Input<int> { QueryOr("limit", IntsBetween(1, 100), 20) }
  function MakeList(search: Option<string>, limit: int): Action { List(search, limit) }
  function ListInput(): Input<Action> { Input2(OptionalQuery("search", StringsBetween(1, 100)), LimitInput(), MakeList) }
  function AddInput(): Input<Action> { Input1(Body(NewNote()), (text: string) => Add(text)) }
  function ReadInput(): Input<Action> { Input1(Path("id", Ids()), (id: nat) => Read(id)) }
  function RemoveInput(): Input<Action> { Input1(Path("id", Ids()), (id: nat) => Remove(id)) }

  // A `Tool` is an endpoint that language models can use as well, at /mcp.
  function Endpoints(): seq<Endpoint<Action>> {
    [Get("/notes", ListInput()).Summary("The newest notes").Answers(200, S.ListOf(NoteSchema()))
       .Tool("list_notes", "Lists the newest notes, or those that contain a text."),
     Post("/notes", AddInput()).Summary("Add a note").Answers(201, NoteSchema()).Tool("add_note"),
     Get("/notes/{id}", ReadInput()).Summary("One note").Answers(200, NoteSchema()).AnswersOnly(404).Tool("read_note"),
     Delete("/notes/{id}", RemoveInput()).Summary("Remove a note").AnswersOnly(204).AnswersOnly(404)]
  }

  function NoteApi(): Api<Action> { Api("Notes", "1.0", Endpoints()) }

  // ---------------------------------------------------------------- the service

  class Service extends RestServer.Service<Action> {
    const db: Db.Database
    constructor (db: Db.Database) { this.db := db; }

    // What Handle can take for granted. ServiceFits proves that the inputs check it.
    ghost predicate Accepts(action: Action) { action.List? ==> 1 <= action.limit <= 100 }

    method Handle(action: Action, request: Request) returns (response: Response)
      requires Accepts(action)
      decreases *
    {
      var done := Do(action);
      match done
      case Success(answer) => response := answer;
      case Failure(error) =>
        var _ := Console.WriteErrorLine("database: " + ErrorText(error));
        response := ProblemResponse(503, "Please try again later.");
    }

    method Do(action: Action) returns (r: Result<Response, Db.Error>)
      requires Accepts(action)
      decreases *
    {
      match action
      case List(search, limit) =>
        var notes :- Db.All(db, Store.Newest(search, limit));
        return Success(Reply(200, S.ListOf(NoteSchema()), notes));
      case Add(text) =>
        var now := Clock.Now();
        var note :- Db.Insert(db, Store.NoteTable(), Note(0, text, now.unixMilliseconds));
        return Success(Created("/notes/" + Format.Nat(note.id), NoteSchema(), note));
      case Read(id) =>
        var note :- Db.First(db, Store.One(id));
        return Success(if note.None? then Missing() else Reply(200, NoteSchema(), note.value));
      case Remove(id) =>
        var removed :- Db.Delete(db, Store.NoteTable(), Store.Id.Is(id));
        return Success(if removed == 0 then Missing() else NoContent());
    }
  }

  function Missing(): Response { ProblemResponse(404, "There is no such note.") }

  function ErrorText(error: Db.Error): string {
    match error
    case NoConnection(message) => message
    case WrongStatement(message) => message
    case WrongMigrations(message) => message
    case OutOfRange(message) => message
    case NotAccepted(message) => message
    case Other(message) => message
    case _ => "it did not work"
  }

  // ---------------------------------------------------------------- proofs

  lemma ServiceFits(service: Service)
    ensures RestServer.Fits(NoteApi().endpoints, service)
  {
    forall call: Call | ListInput().read(call).Success? ensures service.Accepts(ListInput().read(call).value) {
      Input2Reads(OptionalQuery("search", StringsBetween(1, 100)), LimitInput(), MakeList, call);
      QueryOrHolds("limit", IntsBetween(1, 100), 20, "", call, (n: int) => 1 <= n <= 100);
    }
    forall call: Call | AddInput().read(call).Success? ensures AddInput().read(call).value.Add? {}
    var endpoints := NoteApi().endpoints;
    assert endpoints[0].input == ListInput() && endpoints[1].input == AddInput()
        && endpoints[2].input == ReadInput() && endpoints[3].input == RemoveInput();
  }

  // The service, ready to serve or to test.
  method NewApp(db: Db.Database) returns (r: Result<RestServer.App<Action, ()>, string>)
    decreases *
  {
    var migrated := Db.Migrate(db, Store.Migrations());
    if migrated.Failure? { return Failure("database: " + ErrorText(migrated.error)); }
    var service := new Service(db);
    ServiceFits(service);
    var app := RestServer.New(NoteApi(), service);
    if app.Failure? { return Failure(if app.error == [] then "wrong API" else DescribeMistake(app.error[0])); }
    return Success(app.value);
  }
}
