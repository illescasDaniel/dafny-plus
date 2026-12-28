// A task list as a web service: accounts with tokens, tasks in projects, files, a page for browsers at / and OpenAPI
// documentation at /docs. /export is a stream and /live a WebSocket; they are not in that documentation. Language models
// can use the endpoints with a `Tool` at /mcp, with the token of an account.
//
//   DATABASE   a file for SQLite (default: tasks.db), postgres://user:password@host/database or mysql://...
//   PORT       default 8080
module TasksServer {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened TasksModel
  import TasksModelDerived
  import opened TasksApi
  import Plus.Http.Middleware
    import Plus.Http.Router
  import Plus.Http.Server
  import Store = TasksStore
  import S = Plus.Schema
  import Plus.Csv
  import Plus.Date
  import Plus.Db
  import Plus.Env
  import Plus.Format
  import Plus.Mysql
  import Plus.Parse
  import Plus.Plans
  import Plus.Postgres
  import Plus.Sqlite
  import Plus.Utf8
  import Plus.Web

  // ---------------------------------------------------------------- a stream

  const CsvHeader := Csv.Write([["id", "title", "project", "priority", "due", "done"]])

  function CsvOf(tasks: seq<Task>): string {
    Csv.Write(seq(|tasks|, i requires 0 <= i < |tasks| => CsvRow(tasks[i])))
  }

  function CsvRow(t: Task): seq<string> {
    [Format.Nat(t.id), t.title, t.project.GetOr(""), S.NameOf(TasksModelDerived.PriorityNames, t.priority),
     if t.due.Some? then Date.FormatUnix(t.due.value) else "", if t.done then "yes" else "no"]
  }

  // GET /export: all tasks as CSV, however many there are, without having them in memory. A plan ends in one value, so what
  // comes piece by piece is a handler of its own.
  class Export extends Server.StreamHandler {
    const site: Web.Site
    const db: Db.Database
    constructor (site: Web.Site, db: Db.Database) { this.site, this.db := site, db; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var user := site.Who(request);
      if user.Failure? { return Some(user.error); }
      var account := Parse.Nat(user.value);
      if account.Failure? { return Some(EmptyResponse(401)); }
      var tasks := Db.Read(db, Store.TasksOf(account.value, Store.Everything));
      if tasks.Failure? {
        var answer := site.service.Explain(Plans.Broken(tasks.error), "export");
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
          var answer := site.service.Explain(Plans.Broken(some.error), "export");
          return Some(answer);
        }
        if some.value == [] { return None; }
        sent := stream.Write(Utf8.Encode(CsvOf(some.value)));
      }
      tasks.value.Close();   // the client left
      return None;
    }
  }

  // ---------------------------------------------------------------- start

  method Main()
    decreases *
  {
    var address := Env.Get("DATABASE");
    var db := Open(address.GetOr("tasks.db"));
    if db.Failure? {
      Web.EndWith(TaskApp, Failure("database: " + Db.Describe(db.error)));
      return;
    }
    var ended := Run(db.value);
    db.value.Close();
    Web.EndWith(TaskApp, ended);
  }

  // Serves until the process is asked to end.
  method Run(db: Db.Database) returns (ended: Result<(), string>)
    decreases *
  {
    var site :- Web.NewSite(TaskApp, Some(db));
    var exporter := new Export(site, db);
    var logged := new Middleware.LoggedStream(exporter);
    ended := Web.Serve(site, site, Web.Options(
      config := Server.Local(8080).(maxBodyBytes := 10 * 1024 * 1024),   // for files
      cors := Some(Middleware.AnyOrigin), compressed := true,
      live := [Server.Streaming(GET, "/export", logged)]));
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
