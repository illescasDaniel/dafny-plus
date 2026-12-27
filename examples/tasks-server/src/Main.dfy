// A task list as a web service: accounts with tokens, tasks in projects, and OpenAPI documentation at /docs.
//
//   TASKS_DATABASE   a file for SQLite (default: tasks.db), or postgres://user:password@host/database
//   TASKS_PORT       default 8080
module TasksServer {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Rest
  import opened TasksModel
  import Plus.RestServer
  import Plus.Http.Server
  import Plus.Http.Middleware
  import S = Plus.Schema
  import T = Plus.Tables
  import Plus.Db
  import Plus.Sqlite
  import Plus.Postgres
  import Store = TasksStore
  import Plus.Clock
  import Plus.Console
  import Plus.Csv
  import Plus.Date
  import Plus.Env
  import Plus.Format
  import Plus.Hash
  import Plus.Hex
  import Plus.Parse
  import Plus.Random
  import Plus.Utf8

  // ---------------------------------------------------------------- the API

  datatype Action =
    | Health
    | Register(name: string)
    | ListTasks(filter: Store.Filter, page: int, size: int)
    | AddTask(task: NewTask)
    | ReadTask(id: nat)
    | ChangeTask(id: nat, change: TaskChange)
    | RemoveTask(id: nat)
    | ImportTasks(tasks: seq<NewTask>)
    | ExportTasks
    | ListProjects

  function RegisterInput(): Input<Action> { Input1(Body(NewAccounts()), (name: string) => Register(name)) }

  function FilterInput(): Input<Store.Filter> {
    Input5(OptionalQuery("done", Bools()), OptionalQuery("project", Strings()),
           OptionalQuery("search", StringsBetween(1, 100), "Part of the title"), OptionalQuery("dueBefore", Times()),
           QueryOr("sort", Choice([("age", Store.ByAge), ("due", Store.ByDue), ("priority", Store.ByPriority)]), Store.ByAge),
           (done: Option<bool>, project: Option<string>, search: Option<string>, due: Option<int>, sorting: Store.Sorting) =>
             Store.Filter(done, project, search, due, sorting))
  }

  function PageInput(): Input<int> { QueryOr("page", IntsBetween(1, 1_000_000), 1) }
  function SizeInput(): Input<int> { QueryOr("size", IntsBetween(1, 100), 20) }
  function MakeList(filter: Store.Filter, page: int, size: int): Action { ListTasks(filter, page, size) }
  function ListInput(): Input<Action> { Input3(FilterInput(), PageInput(), SizeInput(), MakeList) }

  function AddInput(): Input<Action> { Input1(Body(NewTasks()), (task: NewTask) => AddTask(task)) }
  function ReadInput(): Input<Action> { Input1(Path("id", Nats()), (id: nat) => ReadTask(id)) }
  function ChangeInput(): Input<Action> {
    Input2(Path("id", Nats()), Body(TaskChanges()), (id: nat, change: TaskChange) => ChangeTask(id, change))
  }
  function RemoveInput(): Input<Action> { Input1(Path("id", Nats()), (id: nat) => RemoveTask(id)) }
  function ImportInput(): Input<Action> { Input1(Body(ManyNewTasks()), (tasks: seq<NewTask>) => ImportTasks(tasks)) }

  function TaskEndpoints(): seq<Endpoint<Action>> {
    [Get("/tasks", ListInput()).Summary("Your tasks, page by page").Answers(200, TaskPages()).NeedsToken(),
     Post("/tasks", AddInput()).Summary("Add a task").Answers(201, Tasks()).NeedsToken(),
     Get("/tasks/{id}", ReadInput()).Answers(200, Tasks()).AnswersOnly(404).NeedsToken(),
     Patch("/tasks/{id}", ChangeInput()).Summary("Change some of a task").Answers(200, Tasks()).AnswersOnly(404).NeedsToken(),
     Delete("/tasks/{id}", RemoveInput()).AnswersOnly(204).AnswersOnly(404).NeedsToken(),
     Post("/import", ImportInput()).Summary("Add many tasks, all or none").Answers(201, Counts()).NeedsToken(),
     Get("/export", NoInput(ExportTasks)).Summary("All your tasks, as CSV").AnswersOnly(200).NeedsToken(),
     Get("/projects", NoInput(ListProjects)).Summary("Your projects").Answers(200, Projects()).NeedsToken()]
  }

  function TaskApi(): Api<Action> {
    Api("Tasks", "1.0",
        [Get("/health", NoInput(Health)).Summary("Is the database there?").AnswersOnly(204).AnswersOnly(503),
         Post("/accounts", RegisterInput()).Summary("Make an account, and get its token").Answers(201, Accounts())
           .AnswersOnly(409)]
        + TaskEndpoints())
  }

  // ---------------------------------------------------------------- the service

  function Missing(): Response { ProblemResponse(404, "There is no such task.") }

  // How many pages of `size` there are; an empty list has one.
  function Pages(total: nat, size: int): nat
    requires size > 0
  {
    if total == 0 then 1 else (total + size - 1) / size
  }

  function CsvOf(tasks: seq<Task>): string {
    Csv.Write([["id", "title", "project", "priority", "due", "done"]]
              + seq(|tasks|, i requires 0 <= i < |tasks| => CsvRow(tasks[i])))
  }

  function CsvRow(t: Task): seq<string> {
    [Format.Nat(t.id), t.title, t.project.GetOr(""), S.NameOf(PriorityNames, t.priority),
     if t.due.Some? then Date.FormatUnix(t.due.value) else "", if t.done then "yes" else "no"]
  }

  function HashOf(token: string): seq<uint8> { Hash.Sha256(Utf8.Encode(token)) }

  import opened Std.BoundedInts

  // Actions that anybody can ask for. All others need an account.
  predicate IsPublic(action: Action) { action.Health? || action.Register? }

  // Its users are the ids of accounts.
  class Service extends RestServer.UserService<Action, int> {
    const db: Db.Database
    constructor (db: Db.Database) { this.db := db; }

    ghost predicate Accepts(action: Action, account: Option<int>) {
      && (IsPublic(action) || account.Some?)
      && (action.ListTasks? ==> 1 <= action.page && 1 <= action.size <= 100)
    }

    method Identify(token: string) returns (r: Result<int, Response>)
      decreases *
    {
      var known := Db.First(db, T.From(Store.AccountTable()).Where(Store.TokenHash.Is(HashOf(token))));
      match known
      case Success(Some(account)) => return Success(account.id);
      case Success(None) => return Failure(UnauthorizedResponse("This token is not known."));
      case Failure(error) =>
        var response := Explain(error);
        return Failure(response);
    }

    method Handle(action: Action, account: Option<int>, request: Request) returns (response: Response)
      requires Accepts(action, account)
      decreases *
    {
      var now := Clock.Now();
      var done;
      if IsPublic(action) {
        done := DoPublic(action, now.unixMilliseconds);
      } else {
        done := DoFor(account.value, action, now.unixMilliseconds);
      }
      match done
      case Success(answer) => response := answer;
      case Failure(error) => response := Explain(error);
    }

    // The client gets to know what kind of problem it is, and the log the rest.
    method Explain(error: Db.Error) returns (response: Response) {
      match error
      case Duplicate(_) => return ProblemResponse(409, "This is there already.");
      case OutOfRange(_) => return ProblemResponse(422, "A number is too large.");
      case NotAccepted(_) => return ProblemResponse(422, "The database cannot keep this text.");
      case Conflict(_) | Timeout(_) | NoConnection(_) | Closed =>
        var _ := Console.WriteErrorLine("database: " + ErrorText(error));
        return ProblemResponse(503, "Please try again later.");
      case _ =>
        var _ := Console.WriteErrorLine("database: " + ErrorText(error));
        return ProblemResponse(500, "Something went wrong here.");
    }

    method DoPublic(action: Action, now: int) returns (r: Result<Response, Db.Error>)
      requires IsPublic(action)
      decreases *
    {
      match action
      case Health =>
        var _ :- Db.Exists(db, T.From(Store.AccountTable()));
        return Success(NoContent());
      case Register(name) =>
        var secret := Random.Bytes(32);
        var token := Hex.OfBytes(secret);
        var made := Db.Insert(db, Store.AccountTable(), Store.AccountRow(0, name, HashOf(token), now));
        if made.Failure? && made.error.Duplicate? { return Success(ProblemResponse(409, "The name is taken.")); }
        var _ :- made;
        return Success(Reply(201, Accounts(), Account(name, token)));
    }

    method DoFor(account: int, action: Action, now: int) returns (r: Result<Response, Db.Error>)
      requires Accepts(action, Some(account))
      decreases *
    {
      match action
      case ListTasks(filter, page, size) =>
        var query := Store.TasksOf(account, filter);
        var total :- Db.Count(db, query);
        var tasks :- Db.All(db, query.Limit(size).Offset((page - 1) * size));
        return Success(Reply(200, TaskPages(), TaskPage(tasks, page, Pages(total, size), total)));
      case AddTask(task) =>
        var add := new Store.Add(account, [task], now);
        var id :- Db.Transact(db, add);
        var added :- Find(account, id);
        return Success(if added.None? then Missing()
                       else Created("/tasks/" + Format.Int(id), Tasks(), added.value));
      case ReadTask(id) =>
        var task :- Find(account, id);
        return Success(if task.None? then Missing() else Reply(200, Tasks(), task.value));
      case ChangeTask(id, change) =>
        var _ :- Db.Change(db, Store.TaskTable(), Store.Changes(change), Store.Own(account, id));
        var task :- Find(account, id);
        return Success(if task.None? then Missing() else Reply(200, Tasks(), task.value));
      case RemoveTask(id) =>
        var removed :- Db.Delete(db, Store.TaskTable(), Store.Own(account, id));
        return Success(if removed == 0 then Missing() else NoContent());
      case ImportTasks(tasks) =>
        var add := new Store.Add(account, tasks, now);
        var _ :- Db.Transact(db, add);
        return Success(Reply(201, Counts(), |tasks|));
      case ExportTasks =>
        var tasks :- Db.All(db, Store.TasksOf(account, Store.Everything));
        return Success(BytesResponse(200, "text/csv; charset=utf-8", Utf8.Encode(CsvOf(tasks))));
      case ListProjects =>
        var projects :- Store.ProjectList(db, account);
        return Success(Reply(200, Projects(), projects));
      case _ => return Success(Missing());
    }

    method Find(account: int, id: int) returns (r: Result<Option<Task>, Db.Error>) {
      r := Db.First(db, Store.TasksOf(account, Store.Everything).Where(Store.TaskId.Is(id)));
    }
  }

  function ErrorText(error: Db.Error): string {
    match error
    case Closed => "closed"
    case WrongData(WrongValue(column, _)) => "a value in column " + column + " is not one that is expected"
    case WrongData(WrongLength(_, _)) => "rows of another length than expected"
    case Duplicate(m) => m case BrokenReference(m) => m case NotAccepted(m) => m case WrongStatement(m) => m
    case OutOfRange(m) => m case Conflict(m) => m case Timeout(m) => m case NoConnection(m) => m
    case WrongMigrations(m) => m case Refused(m) => m case Other(m) => m
  }

  // What the service relies on is what the inputs of the API check, and every endpoint that needs an account
  // asks for a token.
  lemma ServiceFits(service: Service)
    ensures RestServer.FitsUsers(TaskApi().endpoints, service)
  {
    var endpoints := TaskApi().endpoints;
    forall i, call: Call, account: Option<int>
      | 0 <= i < |endpoints| && account.Some? == endpoints[i].needsToken && endpoints[i].input.read(call).Success?
      ensures service.Accepts(endpoints[i].input.read(call).value, account)
    {
      if i == 2 {
        assert endpoints[i].input == ListInput();
        ListFits(call);
      } else {
        OtherActions(i, call);
      }
    }
  }

  lemma ListFits(call: Call)
    requires ListInput().read(call).Success?
    ensures var action := ListInput().read(call).value;
            action.ListTasks? && 1 <= action.page && 1 <= action.size <= 100
  {
    Input3Reads(FilterInput(), PageInput(), SizeInput(), MakeList, call);
    QueryOrHolds("page", IntsBetween(1, 1_000_000), 1, "", call, (n: int) => 1 <= n);
    QueryOrHolds("size", IntsBetween(1, 100), 20, "", call, (n: int) => 1 <= n <= 100);
  }

  lemma OtherActions(i: nat, call: Call)
    requires i < |TaskApi().endpoints| && i != 2
    requires TaskApi().endpoints[i].input.read(call).Success?
    ensures var action := TaskApi().endpoints[i].input.read(call).value;
            !action.ListTasks? && (IsPublic(action) || TaskApi().endpoints[i].needsToken)
  {
    var endpoints := TaskApi().endpoints;
    assert endpoints[2..] == TaskEndpoints();
    match i
    case 0 => assert endpoints[0].input == NoInput(Health);
    case 1 =>
      assert endpoints[1].input == RegisterInput();
      assert RegisterInput().read(call).value.Register?;
    case 3 =>
      assert endpoints[3].input == AddInput();
      assert AddInput().read(call).value.AddTask?;
    case 4 => assert endpoints[4].input == ReadInput();
    case 5 =>
      assert endpoints[5].input == ChangeInput();
      assert ChangeInput().read(call).value.ChangeTask?;
    case 6 => assert endpoints[6].input == RemoveInput();
    case 7 =>
      assert endpoints[7].input == ImportInput();
      assert ImportInput().read(call).value.ImportTasks?;
    case 8 => assert endpoints[8].input == NoInput(ExportTasks);
    case 9 => assert endpoints[9].input == NoInput(ListProjects);
  }

  // ---------------------------------------------------------------- start

  method Main()
    decreases *
  {
    var ended := Run();
    if ended.Failure? {
      var _ := Console.WriteErrorLine("tasks-server: " + ended.error);
      Env.Exit(1);
    }
  }

  // Serves until the process is asked to end.
  method Run() returns (ended: Result<(), string>)
    decreases *
  {
    var address := Env.Get("TASKS_DATABASE");
    var portText := Env.Get("TASKS_PORT");
    var port := Parse.Nat(portText.GetOr("8080"));
    if port.Failure? { return Failure("TASKS_PORT is not a number"); }

    var opened_ := Open(address.GetOr("tasks.db"));
    if opened_.Failure? { return Failure("database: " + ErrorText(opened_.error)); }
    var db := opened_.value;
    var migrated := Db.Migrate(db, Store.Migrations());
    if migrated.Failure? { return Failure("database: " + ErrorText(migrated.error)); }
    for i := 0 to |migrated.value| {
      var _ := Console.WriteErrorLine("tasks-server: migration \"" + migrated.value[i] + "\" done");
    }

    var service := new Service(db);
    ServiceFits(service);
    var app := RestServer.NewWithUsers(TaskApi(), service);
    if app.Failure? {
      return Failure(if app.error == [] then "wrong API" else DescribeMistake(app.error[0]));
    }
    var cors := new Middleware.Cors(Middleware.AnyOrigin, app.value);
    var logged := new Middleware.Logged(cors);
    var _ := Console.WriteErrorLine("tasks-server: http://127.0.0.1:" + Format.Nat(port.value) + "/docs");
    var stopped := Server.ServeHandler(Server.Local(port.value), logged);
    db.Close();
    return match stopped
      case Stopped => Success(())
      case AddressInUse => Failure("the port is in use")
      case PermissionDenied => Failure("no permission for this port")
      case InvalidAddress => Failure("not a usable port")
      case Other(message) => Failure(message)
      case _ => Failure("the server stopped");
  }

  method Open(address: string) returns (r: Result<Db.Database, Db.Error>) {
    if "postgres://" <= address || "postgresql://" <= address {
      r := Postgres.Open(address);
    } else {
      r := Sqlite.Open(address);
    }
  }
}
