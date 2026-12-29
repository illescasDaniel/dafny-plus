// The task list on the command line. Talks to tasks-server.
module TasksClient {
  import opened Std.Wrappers
  import opened TasksModel
  import opened TasksModelDerived
  import opened TasksSchemas
  import TasksCommands
  import opened TasksCommandsDerived
  import opened Plus.Http.Message
  import opened Plus.Http.JsonClient
  import Plus.Http.Client
  import Plus.Http.Forms
  import Plus.Http.WebSocket
  import S = Plus.Schema
  import Plus.Commands
  import Plus.Console
  import Plus.Date
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Plain
  import Plus.Random
  import Plus.Rows
  import Plus.Url
  import Plus.Text

  const Program := "tasks-client"
  const Variables := "TASKS_URL is the address of the server (default: http://127.0.0.1:8080), TASKS_TOKEN your token.\n"

  // ---------------------------------------------------------------- output

  function Line(task: Task): string {
    Text.PadStart(Format.Nat(task.id), 5) + (if task.done then " [x] " else " [ ] ")
    + (match task.priority case High => "! " case Normal => "  " case Low => ". ") + Text.Printable(task.title)
    + (if task.project.Some? then " (" + Text.Printable(task.project.value) + ")" else "")
    + (if task.due.Some? then " due " + Date.FormatDate(Date.OfUnixMilliseconds(task.due.value).date) else "")
  }

  // ---------------------------------------------------------------- main

  // The text to print, or what went wrong.
  method Run(service: Service, command: TasksCommands.Command) returns (r: Result<string, string>)
    decreases *
  {
    match command
    case Register(name) =>
      var account := AskWith(service, POST, "/accounts", NewAccounts(), name, AccountSchema());
      return if account.Success? then Success(account.value.token + "\n") else Failure(Describe(account.error));
    case Add(task) =>
      var added := AskWith(service, POST, "/tasks", NewTaskSchema(), task, TaskSchema());
      return Shown(added);
    case Show(id) =>
      var task := Ask(service, GET, "/tasks/" + Format.Nat(id), TaskSchema());
      return Shown(task);
    case Done(id) => r := SetDone(service, id, true);
    case Undo(id) => r := SetDone(service, id, false);
    case Remove(id) =>
      var removed := Tell(service, DELETE, "/tasks/" + Format.Nat(id));
      return if removed.Success? then Success("") else Failure(Describe(removed.error));
    case List(filter) => r := ListAll(service, filter);
    case Projects =>
      var projects := Ask(service, GET, "/projects", S.ListOf(ProjectSchema()));
      if projects.Failure? { return Failure(Describe(projects.error)); }
      var text := "";
      for i := 0 to |projects.value| {
        var p := projects.value[i];
        text := text + Text.Printable(p.name) + ": " + Format.Nat(p.open) + " open, " + Format.Nat(p.done) + " done\n";
      }
      return Success(text);
    case Statistics =>
      var s := Ask(service, GET, "/statistics", StatisticsSchema());
      return if s.Success? then Success(StatisticsText(s.value)) else Failure(Describe(s.error));
    case Attach(id, path) =>
      var content := Files.ReadBytes(path);
      if content.Failure? { return Failure("cannot read " + path); }
      var boundary := Random.Uuid();
      var part := Forms.FilePart("file", Path.FileName(path), "application/octet-stream", content.value);
      var file := AskWithForm(service, POST, "/tasks/" + Format.Nat(id) + "/files", [part], boundary, AttachmentSchema());
      return if file.Success? then Success(FileLine(file.value) + "\n") else Failure(Describe(file.error));
    case Files(id) =>
      var files := Ask(service, GET, "/tasks/" + Format.Nat(id) + "/files", S.ListOf(AttachmentSchema()));
      if files.Failure? { return Failure(Describe(files.error)); }
      var text := "";
      for i := 0 to |files.value| { text := text + FileLine(files.value[i]) + "\n"; }
      return Success(text);
    case Fetch(id, number) =>
      r := Download(service, "/tasks/" + Format.Nat(id) + "/files/" + Format.Nat(number));
    case Export => r := Download(service, "/export");
    case Watch(count) => r := WatchAll(service, count);
    case Import =>
      var input := Console.ReadAll();
      if input.Failure? { return Failure("cannot read standard input"); }
      match Rows.Read(NewTaskSchema(), input.value)
      case Success(tasks) => r := ImportAll(service, tasks);
      case Failure(error) => return Failure(Rows.Describe(error));
  }

  method SetDone(service: Service, id: nat, done: bool) returns (r: Result<string, string>) {
    var change := TaskChange(None, None, S.Keep, Some(done));
    var task := AskWith(service, PATCH, "/tasks/" + Format.Nat(id), TaskChangeSchema(), change, TaskSchema());
    return Shown(task);
  }

  function Shown(task: Result<Task, Error>): Result<string, string> {
    if task.Success? then Success(Line(task.value) + "\n") else Failure(Describe(task.error))
  }

  function FileLine(file: Attachment): string {
    Text.PadStart(Format.Nat(file.id), 5) + " " + Text.Printable(file.name) + ", " + Format.Nat(file.size) + " bytes"
  }

  function StatisticsText(s: Statistics): string {
    Format.Nat(s.open) + " open, " + Format.Nat(s.done) + " done\n"
    + (if s.nextDue.Some? then "next: " + Date.FormatDate(Date.OfUnixMilliseconds(s.nextDue.value).date) + "\n" else "")
    + Format.Nat(s.files) + " files, " + Format.Nat(s.size) + " bytes"
    + (if s.meanSize.Some? then ", " + Format.Nat(s.meanSize.value) + " on average" else "") + "\n"
  }

  // Writes the answer to standard output as it comes, whatever its size.
  method Download(service: Service, path: string) returns (r: Result<string, string>)
    decreases *
  {
    var opened_ := Client.Open(GET, service.Url(path), service.Headers(), []);
    if opened_.Failure? { return Failure(Describe(NoAnswer(opened_.error))); }
    var incoming := opened_.value;
    var head := incoming.Head();
    if head.status != 200 {
      var body := incoming.ReadAll(100_000);
      return Failure(Describe(RefusalOf(head.(body := if body.Success? then body.value else []))));
    }
    while true
      decreases *
    {
      var piece := incoming.Read();
      if piece.Failure? { return Failure("only a part came: " + Describe(NoAnswer(piece.error))); }
      if piece.value == [] { return Success(""); }
      var written := Console.WriteBytes(piece.value);
      if written.Failure? {
        incoming.Close();
        return Failure("cannot write to standard output");
      }
    }
  }

  // Says what happens to the tasks while it happens.
  method WatchAll(service: Service, count: Option<nat>) returns (r: Result<string, string>)
    decreases *
  {
    var connected := WebSocket.Connect(service.Url("/live"), service.Headers());
    if connected.Failure? {
      return Failure(match connected.error case Refused(status) => "the server refused: status " + Format.Nat(status)
                                           case ConnectionFailed(message) => "no connection: " + message
                                           case _ => "no connection");
    }
    var socket := connected.value;
    var seen := 0;
    while count.None? || seen < count.value
      decreases *
    {
      var frame := socket.Receive();
      match frame
      case Success(Text(text)) =>
        var happening := S.OfText(HappeningSchema(), text);
        if happening == Success(Ready) {
          var _ := Console.WriteErrorLine("watching");
        } else {
          if happening.Success? {
            var _ := Console.WriteLine(HappeningText(happening.value));
            var _ := Console.Flush();
          }
          seen := seen + 1;
        }
      case Success(Binary(_)) =>
      case Failure(_) => return Failure("the connection ended");
    }
    socket.Close();
    return Success("");
  }

  function HappeningText(happening: Happening): string {
    match happening
    case Ready => "ready"
    case Added(id) => "added " + Format.Nat(id)
    case Changed(id) => "changed " + Format.Nat(id)
    case Removed(id) => "removed " + Format.Nat(id)
    case Many(count) => Format.Nat(count) + " added"
  }

  // As many at a time as the server takes. When one part fails, the parts before it have been added.
  method ImportAll(service: Service, tasks: seq<NewTask>) returns (r: Result<string, string>) {
    var added := 0;
    while added < |tasks|
      invariant added <= |tasks|
    {
      var end := if |tasks| - added <= MaxImport then |tasks| else added + MaxImport;
      var count := AskWith(service, POST, "/import", ManyNewTasks(), tasks[added..end], Counts());
      if count.Failure? {
        return Failure(Describe(count.error) + (if added == 0 then "" else " (the first " + Format.Nat(added) + " tasks were added)"));
      }
      added := end;
    }
    return Success(Format.Nat(added) + " tasks added\n");
  }

  // Asks for one page after the other.
  method ListAll(service: Service, filter: Filter) returns (r: Result<string, string>)
    decreases *
  {
    var query := Plain.Pairs(FilterSchema(), filter);
    var text, page, pages := "", 1, 1;
    while page <= pages
      decreases *
    {
      var answer := Ask(service, GET, "/tasks?" + Url.FormatQuery(query + [("page", Format.Nat(page)), ("size", "100")]), TaskPages());
      if answer.Failure? { return Failure(Describe(answer.error)); }
      for i := 0 to |answer.value.items| {
        text := text + Line(answer.value.items[i]) + "\n";
      }
      page, pages := page + 1, answer.value.pages;
    }
    return Success(text);
  }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    match Commands.Read(CommandSchema(), arguments) {
      case Failure(Help(command)) =>
        var _ := Console.Write(Commands.Usage(Program, CommandSchema(), command) + Variables);
      case Failure(error) =>
        var _ := Console.WriteError(if error.NoCommand? then Commands.Usage(Program, CommandSchema()) + Variables
                                    else Program + ": " + Text.Printable(Commands.Describe(error)) + "\n");
        Env.Exit(64);
      case Success(command) =>
        var url := Env.Get("TASKS_URL");
        var token := Env.Get("TASKS_TOKEN");
        var address := url.GetOr("http://127.0.0.1:8080");
        if !("http://" <= address || "https://" <= address) {
          var _ := Console.WriteErrorLine("tasks-client: TASKS_URL must start with http:// or https://: " + Text.Printable(address));
          Env.Exit(1);
        }
        if token.None? && !command.Register? {
          var _ := Console.WriteErrorLine("tasks-client: TASKS_TOKEN is not set. `tasks-client register NAME` prints a token.");
          Env.Exit(1);
        }
        var result := Run(Service(address, token), command);
        match result {
          case Success(text) =>
            var _ := Console.Write(text);
          case Failure(message) =>
            var _ := Console.WriteErrorLine("tasks-client: " + Text.Printable(message));
            Env.Exit(1);
        }
    }
  }
}
