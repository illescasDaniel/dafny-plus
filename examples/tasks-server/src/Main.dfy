// A task list as a web service: accounts with tokens, tasks in projects, files, a page for browsers at / and OpenAPI
// documentation at /docs. /export is a stream and /live a WebSocket; they are not in that documentation. Language models
// can use the endpoints with a `Tool` at /mcp, with the token of an account.
//
//   TASKS_DATABASE   a file for SQLite (default: tasks.db), postgres://user:password@host/database or mysql://...
//   TASKS_PORT       default 8080
module TasksServer {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Rest
  import opened TasksModel
  import Plus.Mcp
  import Plus.RestServer
  import Plus.Http.Server
  import Plus.Http.Middleware
  import Plus.Http.Compression
  import Plus.Http.Forms
  import Plus.Http.RateLimit
  import Plus.Http.Router
  import Plus.Http.Sessions
  import Plus.Http.Transfer
  import Plus.Http.WebSocket
  import S = Plus.Schema
  import T = Plus.Tables
  import Plus.Db
  import Plus.Sqlite
  import Plus.Postgres
  import Plus.Mysql
  import Store = TasksStore
  import Page = TasksPage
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
    | ListProjects
    | ReadStatistics
    | AttachFile(id: nat, file: Forms.Part)
    | ListFiles(id: nat)
    | ReadFile(id: nat, number: nat)
    // For browsers
    | ShowPage
    | LogIn(token: string)
    | LogOut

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

  function AttachInput(): Input<Action> {
    Input2(Path("id", Nats()), FormFile("file"), (id: nat, file: Forms.Part) => AttachFile(id, file))
  }
  function FilesInput(): Input<Action> { Input1(Path("id", Nats()), (id: nat) => ListFiles(id)) }
  function ReadFileInput(): Input<Action> {
    Input2(Path("id", Nats()), Path("file", Nats()), (id: nat, number: nat) => ReadFile(id, number))
  }
  function LogInInput(): Input<Action> { Input1(Body(Tokens()), (token: string) => LogIn(token)) }

  function PublicEndpoints(): seq<Endpoint<Action>> {
    [Get("/health", NoInput(Health)).Summary("Is the database there?").AnswersOnly(204).AnswersOnly(503),
     Post("/accounts", RegisterInput()).Summary("Make an account, and get its token").Answers(201, Accounts())
       .AnswersOnly(409).AnswersOnly(429),
     Get("/", NoInput(ShowPage)).Summary("The page for browsers").AnswersWith(200, "text/html"),
     Post("/session", LogInInput()).Summary("Log a browser in: gives it a cookie").AnswersOnly(204).AnswersOnly(401)]
  }

  function TaskEndpoints(): seq<Endpoint<Action>> {
    [Get("/tasks", ListInput()).Summary("Your tasks, page by page").Answers(200, TaskPages()).NeedsToken()
       .Tool("list_tasks", "Lists or searches the tasks of the user. Without arguments: the oldest 20, done or not."),
     Post("/tasks", AddInput()).Summary("Add a task").Answers(201, Tasks()).NeedsToken().Tool("add_task"),
     Get("/tasks/{id}", ReadInput()).Summary("One task").Answers(200, Tasks()).AnswersOnly(404).NeedsToken().Tool("read_task"),
     Patch("/tasks/{id}", ChangeInput()).Summary("Change some of a task").Answers(200, Tasks()).AnswersOnly(404).NeedsToken()
       .Tool("change_task", "Changes a task, for example whether it is done. What is left out stays as it is."),
     Delete("/tasks/{id}", RemoveInput()).Summary("Remove a task").AnswersOnly(204).AnswersOnly(404).NeedsToken()
       .Tool("remove_task", "Removes a task for good. To say that it is done, use change_task."),
     Post("/import", ImportInput()).Summary("Add many tasks, all or none").Answers(201, Counts()).NeedsToken(),
     Get("/projects", NoInput(ListProjects)).Summary("Your projects").Answers(200, Projects()).NeedsToken().Tool("list_projects")]
  }

  function MoreEndpoints(): seq<Endpoint<Action>> {
    [Get("/statistics", NoInput(ReadStatistics)).Summary("Your tasks and files in numbers").Answers(200, StatisticsSchema()).NeedsToken()
       .Tool("read_statistics"),
     Post("/tasks/{id}/files", AttachInput()).Summary("Add a file to a task").Answers(201, Attachments()).AnswersOnly(404).NeedsToken(),
     Get("/tasks/{id}/files", FilesInput()).Summary("The files of a task").Answers(200, S.ListOf(Attachments())).NeedsToken()
       .Tool("list_files"),
     Get("/tasks/{id}/files/{file}", ReadFileInput()).Summary("What is in a file")
       .AnswersWith(200, "application/octet-stream").AnswersOnly(404).NeedsToken(),
     Delete("/session", NoInput(LogOut)).Summary("Log a browser out").AnswersOnly(204).NeedsToken()]
  }

  function TaskApi(): Api<Action> {
    Api("Tasks", "1.0", PublicEndpoints() + TaskEndpoints() + MoreEndpoints(), Some(Sessions.CookieName(SessionPolicy)))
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
    Csv.Write(seq(|tasks|, i requires 0 <= i < |tasks| => CsvRow(tasks[i])))
  }

  const CsvHeader := Csv.Write([["id", "title", "project", "priority", "due", "done"]])

  function CsvRow(t: Task): seq<string> {
    [Format.Nat(t.id), t.title, t.project.GetOr(""), S.NameOf(PriorityNames, t.priority),
     if t.due.Some? then Date.FormatUnix(t.due.value) else "", if t.done then "yes" else "no"]
  }

  function HashOf(token: string): seq<uint8> { Hash.Sha256(Utf8.Encode(token)) }

  import opened Std.BoundedInts

  // Actions that anybody can ask for. All others need an account.
  predicate IsPublic(action: Action) { action.Health? || action.Register? || action.ShowPage? || action.LogIn? }

  // This server speaks plain HTTP on this machine. With HTTPS, leave out `secure := false`.
  const SessionPolicy := Sessions.Policy(secure := false)

  // Accounts that one address can make: a hundred at once, and then one more every six seconds.
  const NewAccountLimit := RateLimit.Limit(100, 600_000)

  // Its users are the ids of accounts.
  class Service extends RestServer.UserService<Action, int> {
    const db: Db.Database
    const sessions: Sessions.Sessions
    const live: WebSocket.Rooms   // a room for each account, with its number as the name
    const newAccounts: RateLimit.Limiter

    constructor (db: Db.Database) {
      var store := new Sessions.Memory();
      var sessions := new Sessions.Sessions(store, SessionPolicy);
      var live := WebSocket.NewRooms();
      var newAccounts := new RateLimit.Limiter(NewAccountLimit);
      this.db, this.sessions, this.live, this.newAccounts := db, sessions, live, newAccounts;
    }

    ghost predicate Accepts(action: Action, account: Option<int>) {
      && (IsPublic(action) || account.Some?)
      && (action.ListTasks? ==> 1 <= action.page && 1 <= action.size <= 100)
    }

    // The token of a session from a cookie, or that of an account.
    method Identify(token: string) returns (r: Result<int, Response>)
      decreases *
    {
      var session := sessions.Of(token);
      if session.Success? && session.value.Some? {
        var account := Parse.Int(session.value.value);
        if account.Success? { return Success(account.value); }
      }
      r := AccountOf(token);
    }

    method AccountOf(token: string) returns (r: Result<int, Response>)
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
        done := DoPublic(action, request, now.unixMilliseconds);
      } else {
        done := DoFor(account.value, action, request, now.unixMilliseconds);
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

    method DoPublic(action: Action, request: Request, now: int) returns (r: Result<Response, Db.Error>)
      requires IsPublic(action)
      decreases *
    {
      match action
      case Health =>
        var _ :- Db.Exists(db, T.From(Store.AccountTable()));
        return Success(NoContent());
      case Register(name) =>
        var allowed := newAccounts.Ask(RateLimit.ClientOf(request));
        if allowed.Refused? { return Success(RateLimit.TooMany(allowed.nanoseconds)); }
        var secret := Random.Bytes(32);
        var token := Hex.OfBytes(secret);
        var made := Db.Insert(db, Store.AccountTable(), Store.AccountRow(0, name, HashOf(token), now));
        if made.Failure? && made.error.Duplicate? { return Success(ProblemResponse(409, "The name is taken.")); }
        var _ :- made;
        return Success(Reply(201, Accounts(), Account(name, token)));
      case ShowPage => return Success(BytesResponse(200, "text/html; charset=utf-8", Utf8.Encode(Page.Html)));
      case LogIn(token) =>
        var account := AccountOf(token);
        if account.Failure? { return Success(account.error); }
        var begun := sessions.Begin(request, NoContent(), Format.Int(account.value));
        return Success(if begun.Success? then begun.value else ProblemResponse(500, "Something went wrong here."));
    }

    method Tell(account: int, happening: Happening) {
      live.Send(WebSocket.Text(S.ToText(Happenings(), happening)), Format.Int(account));
    }

    method DoFor(account: int, action: Action, request: Request, now: int) returns (r: Result<Response, Db.Error>)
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
        if added.Some? { Tell(account, Added(added.value.id)); }
        return Success(if added.None? then Missing()
                       else Created("/tasks/" + Format.Int(id), Tasks(), added.value));
      case ReadTask(id) =>
        var task :- Find(account, id);
        return Success(if task.None? then Missing() else Reply(200, Tasks(), task.value));
      case ChangeTask(id, change) =>
        var changed :- Db.Change(db, Store.TaskTable(), Store.Changes(change), Store.Own(account, id));
        if changed > 0 { Tell(account, Changed(id)); }
        var task :- Find(account, id);
        return Success(if task.None? then Missing() else Reply(200, Tasks(), task.value));
      case RemoveTask(id) =>
        var removed :- Db.Delete(db, Store.TaskTable(), Store.Own(account, id));
        if removed > 0 { Tell(account, Removed(id)); }
        return Success(if removed == 0 then Missing() else NoContent());
      case ImportTasks(tasks) =>
        var add := new Store.Add(account, tasks, now);
        var _ :- Db.Transact(db, add);
        Tell(account, Many(|tasks|));
        return Success(Reply(201, Counts(), |tasks|));
      case ListProjects =>
        var projects :- Store.ProjectList(db, account);
        return Success(Reply(200, Projects(), projects));
      case ReadStatistics =>
        var statistics :- Store.StatisticsOf(db, account);
        return Success(Reply(200, StatisticsSchema(), statistics));
      case AttachFile(id, file) =>
        var attach := new Store.Attach(account, id, file.fileName.GetOr("file"), file.body);
        var added: Option<Attachment> :- Db.Transact(db, attach);
        if added.None? { return Success(Missing()); }
        Tell(account, Changed(id));
        return Success(Created("/tasks/" + Format.Nat(id) + "/files/" + Format.Nat(added.value.id), Attachments(), added.value));
      case ListFiles(id) =>
        var files :- Db.All(db, Store.FilesOf(account, Store.FileInfoTable()).Where(Store.FileTask.Is(id)));
        return Success(Reply(200, S.ListOf(Attachments()), files));
      case ReadFile(id, number) =>
        var found :- Db.First(db, Store.FilesOf(account, Store.FileTable()).Where(Store.FileTask.Is(id)).Where(Store.FileId.Is(number)));
        if found.None? { return Success(Missing()); }
        // Somebody sent this file. A browser saves it, and does not take it for a page of this server.
        return Success(BytesResponse(200, "application/octet-stream", found.value.content)
                         .AddHeader("Content-Disposition", Transfer.Attachment(found.value.about.name).1)
                         .WithHeader("X-Content-Type-Options", "nosniff"));
      case LogOut =>
        var ended := sessions.End(request, NoContent());
        return Success(if ended.Success? then ended.value else ProblemResponse(500, "Something went wrong here."));
      case _ => return Success(Missing());
    }

    method Find(account: int, id: int) returns (r: Result<Option<Task>, Db.Error>) {
      r := Db.First(db, Store.TasksOf(account, Store.Everything).Where(Store.TaskId.Is(id)));
    }
  }

  // ---------------------------------------------------------------- the live part

  // Who asks, for handlers that are not endpoints: by the same rules.
  method Who(service: Service, request: Request) returns (r: Result<int, Response>)
    decreases *
  {
    var token :- TokenOf(request, TaskApi().tokenCookie, []);
    r := service.Identify(token);
  }

  // GET /export: all tasks as CSV, however many there are, without having them in memory.
  class Export extends Server.StreamHandler {
    const service: Service
    constructor (service: Service) { this.service := service; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var account := Who(service, request);
      if account.Failure? { return Some(account.error); }
      var tasks := Db.Read(service.db, Store.TasksOf(account.value, Store.Everything));
      if tasks.Failure? {
        var answer := service.Explain(tasks.error);
        return Some(answer);
      }
      var started := stream.Start(Response(200, [("Content-Type", "text/csv; charset=utf-8")], []));
      var sent := stream.Write(Utf8.Encode(CsvHeader));
      while started.Success? && sent.Success?
        decreases *
      {
        var some := tasks.value.Next();
        if some.Failure? {
          // Too late for another status: this breaks the connection, so nobody takes a part for the whole.
          var answer := service.Explain(some.error);
          return Some(answer);
        }
        if some.value == [] { return None; }
        sent := stream.Write(Utf8.Encode(CsvOf(some.value)));
      }
      tasks.value.Close();   // the client left
      return None;
    }
  }

  // /live: a WebSocket that tells what happens to the tasks of an account.
  class Watch extends Server.SocketHandler {
    const service: Service
    constructor (service: Service) { this.service := service; }

    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      var account := Who(service, request);
      return if account.Failure? then Some(account.error) else None;
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      var account := Who(service, request);
      if account.Failure? { return; }
      service.live.Join(socket, Format.Int(account.value));
      var _ := socket.Send(WebSocket.Text(S.ToText(Happenings(), Ready)));
      var received: Result<WebSocket.Frame, WebSocket.Error> := Success(WebSocket.Text(""));
      while received.Success?   // what the other side says does not matter, only that it is there
        decreases *
      {
        received := socket.Receive();
      }
      service.live.Leave(socket, Format.Int(account.value));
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
    hide PublicEndpoints, TaskEndpoints, MoreEndpoints;
    var a, b, c := PublicEndpoints(), TaskEndpoints(), MoreEndpoints();
    assert TaskApi().endpoints == a + b + c;
    PublicFit();
    TasksFit();
    MoreFit();
    forall i, call: Call, account: Option<int>
      | 0 <= i < |a + b + c| && account.Some? == (a + b + c)[i].needsToken && (a + b + c)[i].input.read(call).Success?
      ensures service.Accepts((a + b + c)[i].input.read(call).value, account)
    {
      var endpoint := (a + b + c)[i];
      assert endpoint in a || endpoint in b || endpoint in c;
      assert Fits(endpoint);
    }
  }

  // Every action that can come from the endpoint is one that the service accepts.
  ghost predicate Fits(endpoint: Endpoint<Action>) { InputFits(endpoint.input, endpoint.needsToken) }

  ghost predicate InputFits(input: Input<Action>, needsToken: bool) {
    forall call: Call | input.read(call).Success? ::
      var action := input.read(call).value;
      && (IsPublic(action) || needsToken)
      && (action.ListTasks? ==> 1 <= action.page && 1 <= action.size <= 100)
  }

  lemma PublicFit()
    ensures forall endpoint <- PublicEndpoints() :: Fits(endpoint)
  {
    forall call: Call | RegisterInput().read(call).Success? ensures RegisterInput().read(call).value.Register? {}
    forall call: Call | LogInInput().read(call).Success? ensures LogInInput().read(call).value.LogIn? {}
  }

  lemma TasksFit()
    ensures forall endpoint <- TaskEndpoints() :: Fits(endpoint)
  {
    hide ListInput;
    ListInputFits();
    forall call: Call | AddInput().read(call).Success? ensures AddInput().read(call).value.AddTask? {}
    forall call: Call | ReadInput().read(call).Success? ensures ReadInput().read(call).value.ReadTask? {}
    forall call: Call | ChangeInput().read(call).Success? ensures ChangeInput().read(call).value.ChangeTask? {}
    forall call: Call | RemoveInput().read(call).Success? ensures RemoveInput().read(call).value.RemoveTask? {}
    forall call: Call | ImportInput().read(call).Success? ensures ImportInput().read(call).value.ImportTasks? {}
  }

  lemma MoreFit()
    ensures forall endpoint <- MoreEndpoints() :: Fits(endpoint)
  {
    forall call: Call | AttachInput().read(call).Success? ensures AttachInput().read(call).value.AttachFile? {}
    forall call: Call | FilesInput().read(call).Success? ensures FilesInput().read(call).value.ListFiles? {}
    forall call: Call | ReadFileInput().read(call).Success? ensures ReadFileInput().read(call).value.ReadFile? {}
  }

  lemma ListInputFits()
    ensures InputFits(ListInput(), true)
  {
    forall call: Call | ListInput().read(call).Success?
      ensures var action := ListInput().read(call).value; action.ListTasks? && 1 <= action.page && 1 <= action.size <= 100
    {
      ListFits(call);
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
    var mcp := Mcp.New(app.value, "The to-do list of the user. Times are in ISO 8601, in UTC.");
    if mcp.Failure? {
      return Failure(if mcp.error == [] then "wrong tools" else Mcp.DescribeMistake(mcp.error[0]));
    }
    var cors := new Middleware.Cors(Middleware.AnyOrigin, mcp.value);
    var compressed := new Compression.Compressed(cors);
    var logged := new Middleware.Logged(compressed);
    var exporter := new Export(service);
    var loggedExport := new Middleware.LoggedStream(exporter);
    var watch := new Watch(service);
    var loggedWatch := new Middleware.LoggedSocket(watch);
    var live := [Server.Streaming(GET, "/export", loggedExport), Server.Sockets("/live", loggedWatch)];
    // Bodies up to 10 MiB, for files.
    var config := Server.Local(port.value).(maxBodyBytes := 10 * 1024 * 1024);
    var _ := Console.WriteErrorLine("tasks-server: http://127.0.0.1:" + Format.Nat(port.value) + "/");
    var stopped := Server.ServeHandler(config, logged, live);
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
    } else if "mysql://" <= address {
      r := Mysql.Open(address);
    } else {
      r := Sqlite.Open(address);
    }
  }
}
