// The task list on the command line. Talks to tasks-server.
module TasksClient {
  import opened Std.Wrappers
  import opened TasksModel
  import opened Plus.Http.Message
  import opened Plus.Http.JsonClient
  import S = Plus.Schema
  import Plus.Console
  import Plus.Csv
  import Plus.Date
  import Plus.Env
  import Plus.Format
  import Plus.Parse
  import Plus.Url
  import Plus.Text

  const Usage := "usage: tasks-client COMMAND\n"
    + "  register NAME                    make an account and print its token\n"
    + "  add TITLE [--project NAME] [--priority low|normal|high] [--due TIME]\n"
    + "  list [--done yes|no] [--project NAME] [--search TEXT] [--sort age|due|priority]\n"
    + "  show ID | done ID | undo ID | remove ID\n"
    + "  projects\n"
    + "  export                           all tasks as CSV, to standard output\n"
    + "  import                           tasks from CSV with a title column, from standard input\n"
    + "TASKS_URL is the address of the server (default: http://127.0.0.1:8080), TASKS_TOKEN your token.\n"

  // ---------------------------------------------------------------- arguments

  datatype Command =
    | Register(name: string)
    | Add(task: NewTask)
    | List(query: seq<(string, string)>)
    | Show(id: nat)
    | SetDone(id: nat, done: bool)
    | Remove(id: nat)
    | ShowProjects
    | Export
    | Import

  // "--name value" pairs, all with one of these names and none twice.
  function Options(arguments: seq<string>, names: seq<string>): Option<seq<(string, string)>> {
    if |arguments| == 0 then Some([])
    else if |arguments| == 1 || !("--" <= arguments[0]) || arguments[0][2..] !in names then None
    else
      var rest :- Options(arguments[2..], names);
      if Url.Parameter(rest, arguments[0][2..]).Some? then None
      else Some([(arguments[0][2..], arguments[1])] + rest)
  }

  function TimeOf(text: Option<string>): Result<Option<int>, string> {
    if text.None? || text.value == "" then Success(None)
    else
      // A date is its first moment, in UTC.
      match Date.ParseUnix(if 'T' in text.value then text.value else text.value + "T00:00:00Z")
      case Success(t) => Success(Some(t))
      case Failure(_) => Failure("not a time: " + text.value)
  }

  function PriorityOf(text: Option<string>): Result<Priority, string> {
    if text.None? || text.value == "" then Success(Normal)
    else
      match S.Named(PriorityNames, text.value)
      case Some(priority) => Success(priority)
      case None => Failure("not a priority: " + text.value)
  }

  function TaskFrom(title: string, options: seq<(string, string)>): Result<NewTask, string> {
    var priority :- PriorityOf(Url.Parameter(options, "priority"));
    var due :- TimeOf(Url.Parameter(options, "due"));
    var project := Url.Parameter(options, "project");
    Success(NewTask(title, if project == Some("") then None else project, priority, due))
  }

  function ReadCommand(arguments: seq<string>): Result<Command, string> {
    if |arguments| == 0 then Failure(Usage)
    else
      var command, rest := arguments[0], arguments[1..];
      if command == "add" && |rest| > 0 then
        match Options(rest[1..], ["project", "priority", "due"])
        case None => Failure(Usage)
        case Some(options) =>
          var task :- TaskFrom(rest[0], options);
          Success(Add(task))
      else if command == "list" then
        match Options(rest, ["done", "project", "search", "sort"])
        case None => Failure(Usage)
        case Some(options) => Success(List(YesNo(options)))
      else if |rest| == 0 && command == "projects" then Success(ShowProjects)
      else if |rest| == 0 && command == "export" then Success(Export)
      else if |rest| == 0 && command == "import" then Success(Import)
      else if |rest| == 1 && command == "register" then Success(Register(rest[0]))
      else if |rest| == 1 && command in ["show", "done", "undo", "remove"] then
        match Parse.Nat(rest[0])
        case Failure(_) => Failure("not the number of a task: " + rest[0])
        case Success(id) =>
          Success(if command == "show" then Show(id) else if command == "remove" then Remove(id)
                  else SetDone(id, command == "done"))
      else Failure(Usage)
  }

  function YesNo(options: seq<(string, string)>): seq<(string, string)> {
    seq(|options|, i requires 0 <= i < |options| =>
      if options[i] == ("done", "yes") then ("done", "true")
      else if options[i] == ("done", "no") then ("done", "false") else options[i])
  }

  // ---------------------------------------------------------------- CSV

  function IndexIn(names: seq<string>, name: string): Option<nat> {
    if |names| == 0 then None
    else if names[0] == name then Some(0)
    else
      var i :- IndexIn(names[1..], name);
      Some(i + 1)
  }

  function Field(header: seq<string>, row: seq<string>, name: string): Option<string> {
    var i :- IndexIn(header, name);
    if i < |row| then Some(row[i]) else None
  }

  function TaskOfRow(header: seq<string>, row: seq<string>): Result<NewTask, string> {
    var title := Field(header, row, "title");
    if title.None? then Failure("there is no title")
    else
      var options := seq(3, i requires 0 <= i < 3 =>
        var name := ["project", "priority", "due"][i]; (name, Field(header, row, name).GetOr("")));
      TaskFrom(title.value, options)
  }

  // The tasks of all rows after the first, which has the names of the columns.
  function {:tailrecursion} TasksFrom(rows: seq<seq<string>>, i: nat, done: seq<NewTask>): Result<seq<NewTask>, string>
    requires 1 <= i <= |rows|
    decreases |rows| - i
  {
    if i == |rows| then Success(done)
    else
      match TaskOfRow(rows[0], rows[i])
      case Failure(reason) => Failure("row " + Format.Nat(i + 1) + ": " + reason)
      case Success(task) => TasksFrom(rows, i + 1, done + [task])
  }

  function ReadCsv(text: string): Result<seq<NewTask>, string> {
    match Csv.Parse(text)
    case Failure(error) => Failure(Csv.Describe(error))
    case Success(rows) => if |rows| == 0 then Failure("there is no first row with names") else TasksFrom(rows, 1, [])
  }

  // ---------------------------------------------------------------- output

  function Line(task: Task): string {
    Text.PadStart(Format.Nat(task.id), 5) + (if task.done then " [x] " else " [ ] ")
    + (match task.priority case High => "! " case Normal => "  " case Low => ". ") + Text.Printable(task.title)
    + (if task.project.Some? then " (" + Text.Printable(task.project.value) + ")" else "")
    + (if task.due.Some? then " due " + Date.FormatDate(Date.OfUnixMilliseconds(task.due.value).date) else "")
  }

  // ---------------------------------------------------------------- main

  // The text to print, or what went wrong.
  method Run(service: Service, command: Command) returns (r: Result<string, string>)
    decreases *
  {
    match command
    case Register(name) =>
      var account := AskWith(service, POST, "/accounts", NewAccounts(), name, Accounts());
      return if account.Success? then Success(account.value.token + "\n") else Failure(Describe(account.error));
    case Add(task) =>
      var added := AskWith(service, POST, "/tasks", NewTasks(), task, Tasks());
      return Shown(added);
    case Show(id) =>
      var task := Ask(service, GET, "/tasks/" + Format.Nat(id), Tasks());
      return Shown(task);
    case SetDone(id, done) =>
      var change := TaskChange(None, None, S.Keep, Some(done));
      var task := AskWith(service, PATCH, "/tasks/" + Format.Nat(id), TaskChanges(), change, Tasks());
      return Shown(task);
    case Remove(id) =>
      var removed := Tell(service, DELETE, "/tasks/" + Format.Nat(id));
      return if removed.Success? then Success("") else Failure(Describe(removed.error));
    case List(query) => r := ListAll(service, query);
    case ShowProjects =>
      var projects := Ask(service, GET, "/projects", Projects());
      if projects.Failure? { return Failure(Describe(projects.error)); }
      var text := "";
      for i := 0 to |projects.value| {
        var p := projects.value[i];
        text := text + Text.Printable(p.name) + ": " + Format.Nat(p.open) + " open, " + Format.Nat(p.done) + " done\n";
      }
      return Success(text);
    case Export =>
      var file := Tell(service, GET, "/export");
      if file.Failure? { return Failure(Describe(file.error)); }
      var text := file.value.BodyText();
      return if text.Success? then Success(text.value) else Failure("the export is not text");
    case Import =>
      var input := Console.ReadAll();
      if input.Failure? { return Failure("cannot read standard input"); }
      var tasks :- ReadCsv(input.value);
      r := ImportAll(service, tasks);
  }

  function Shown(task: Result<Task, Error>): Result<string, string> {
    if task.Success? then Success(Line(task.value) + "\n") else Failure(Describe(task.error))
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
  method ListAll(service: Service, query: seq<(string, string)>) returns (r: Result<string, string>)
    decreases *
  {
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
    match ReadCommand(arguments) {
      case Failure(message) =>
        var _ := Console.WriteError(if message == Usage then Usage else "tasks-client: " + message + "\n");
        Env.Exit(64);
      case Success(command) =>
        var url := Env.Get("TASKS_URL");
        var token := Env.Get("TASKS_TOKEN");
        var result := Run(Service(url.GetOr("http://127.0.0.1:8080"), token), command);
        match result {
          case Success(text) =>
            var _ := Console.Write(text);
            var _ := Console.Flush();
          case Failure(message) =>
            var _ := Console.WriteErrorLine("tasks-client: " + Text.Printable(message));
            Env.Exit(1);
        }
    }
  }
}
