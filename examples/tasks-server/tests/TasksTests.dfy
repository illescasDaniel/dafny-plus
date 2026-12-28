// The server without a network, on a database in memory: what accounts see of each other, and logins. How long a login
// lasts is a rule of Plus.Http.Sessions, with its own tests.
module TasksTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Plans
  import opened TasksApi
  import Plus.Clock
  import Plus.Format
  import Plus.Http.Forms
  import Plus.Http.Server
  import Plus.Http.WebSocket
  import Rules = Plus.Http.Sessions
  import S = Plus.Schema
  import TasksModel
  import TasksModelDerived
  import TasksSchemas
  import Plus.Db
  import Plus.Logins
  import Plus.Sqlite
  import Plus.Tables
  import Plus.Text
  import Plus.Web

  method Register(site: Web.Site, name: string) returns (token: string)
    decreases *
  {
    var answer := site.Ask(POST, "/accounts", "{\"name\":\"" + name + "\"}");
    expect answer.status == 201, answer.text;
    var account := S.OfText(TasksModelDerived.AccountSchema(), answer.text);
    expect account.Success?, answer.text;
    token := account.value.token;
  }

  method {:test} Accounts()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?;
    var made := Web.NewSite(TaskApp, Some(db.value));
    expect made.Success?, made.error;
    var site := made.value;
    var ana := Register(site, "Ana");
    var ben := Register(site, "Ben");
    var again := site.Ask(POST, "/accounts", "{\"name\":\"Ana\"}");
    expect again.status == 409 && Text.Contains(again.text, "The name is taken."), again.text;

    var added := site.Ask(POST, "/tasks", "{\"title\":\"Milk\",\"project\":\"home\"}", ana);
    expect added.status == 201 && Text.Contains(added.text, "\"id\":1,") && added.Header("Location") == Some("/tasks/1"), added.text;
    // Whatever Ben tries, there is no such task.
    var tries := [(GET, "/tasks/1", ""), (PATCH, "/tasks/1", "{\"done\":true}"), (DELETE, "/tasks/1", ""), (GET, "/tasks/1/files/1", "")];
    for i := 0 to |tries| {
      var (verb, path, body) := tries[i];
      var other := site.Ask(verb, path, body, ben);
      expect other.status == 404, (path, other.text);
      var nobody := site.Ask(verb, path, body);
      expect nobody.status == 401, (path, nobody.text);
    }
    var tasks := site.Ask(GET, "/tasks", token := ben);
    expect tasks.status == 200 && Text.Contains(tasks.text, "\"items\":[]"), tasks.text;
    var task := site.Ask(GET, "/tasks/1", token := ana);
    expect task.status == 200 && Text.Contains(task.text, "\"done\":false"), task.text;
    var file := Forms.Write([Forms.FilePart("file", "a.txt", "text/plain", [65])], "frontier");
    var sent := site.Handle(Request(POST, "/tasks/1/files", "",
      [("Content-Type", Forms.ContentTypeOf("frontier")), ("Authorization", "Bearer " + ana)], file));
    expect sent.status == 201 && sent.Header("Location") == Some("/tasks/1/files/1"), sent;
    var login := site.Ask(POST, "/session", "{\"token\":\"nobody\"}");
    expect login.status == 401 && Text.Contains(login.text, "This token is not known."), login.text;
    db.value.Close();
  }

  // Many projects, in little time and memory.
  method {:test} ManyProjects()
    decreases *
  {
    var memory := Sqlite.OpenMemory();
    expect memory.Success?;
    var made := Web.NewSite(TaskApp, Some(memory.value));
    expect made.Success?, made.error;
    var ana := Register(made.value, "Ana");
    var tasks := seq(5000, (i: nat) => TasksModel.NewTask("t", Some("p" + Format.Nat(i)), TasksModel.Normal, None));
    var added := made.value.Ask(POST, "/import", S.ToText(TasksSchemas.ManyNewTasks(), tasks), ana);
    expect added.status == 201, added.text;
    var before := Clock.Monotonic();
    var projects := made.value.Ask(GET, "/projects", token := ana);
    var after := Clock.Monotonic();
    expect projects.status == 200 && Text.Contains(projects.text, "{\"name\":\"p4999\",\"open\":1,\"done\":0}"), projects.status;
    expect Clock.MillisecondsBetween(before, after) < 5_000;
    memory.value.Close();
  }

  // An address can make so many accounts, however it writes the path.
  method {:test} TooManyAccounts()
    decreases *
  {
    var memory := Sqlite.OpenMemory();
    expect memory.Success?;
    var made := Web.NewSite(TaskApp, Some(memory.value));
    expect made.Success?, made.error;
    var refused := 0;
    for i := 0 to 110 {
      var answer := made.value.Ask(POST, if i % 2 == 0 then "/accounts" else "/%61ccounts/", "{}");
      expect answer.status in [422, 429], answer.text;
      if answer.status == 429 { refused := refused + 1; }
    }
    expect 5 <= refused <= 10, refused;
    memory.value.Close();
  }

  const Policy := Rules.Policy(secure := false)

  method Who(db: Db.Database, token: string, policy: Rules.Policy := Policy) returns (user: Option<string>)
    decreases *
  {
    var found := Look(db, Logins.UserOf(token, policy));
    expect found.Success?, found;
    user := found.value;
  }

  method {:test} LoginsBeginAndEnd()
    decreases *
  {
    var memory := Sqlite.OpenMemory();
    expect memory.Success?;
    var db := memory.value;
    var migrated := Db.Migrate(db, Logins.Migrations);
    expect migrated.Success?, migrated.error;

    var ana := Perform(db, Logins.Begin("ana", Policy));
    var ben := Perform(db, Logins.Begin("ben", Policy));
    expect ana.Success? && ben.Success? && |ana.value| == 64 && ana.value != ben.value;
    var user := Who(db, ana.value);
    expect user == Some("ana"), user;
    user := Who(db, "");
    expect user == None, user;
    // Whoever reads the table cannot be anybody.
    var keys := Look(db, All(Tables.Map(Tables.From(Logins.Logins), (row: Logins.Row) => row.key)));
    expect keys.Success? && |keys.value| == 2 && ana.value !in keys.value;
    user := Who(db, keys.value[0]);
    expect user == None, user;

    // The login before ends with the next one of the same browser, and the other one goes on.
    var again := Perform(db, Logins.Begin("ana", Policy, Some(ana.value)));
    expect again.Success?;
    user := Who(db, ana.value);
    expect user == None, user;
    user := Who(db, again.value);
    expect user == Some("ana"), user;
    var ended := Perform(db, Logins.End(Some(again.value)).And(Logins.End(None)));
    expect ended == Success(()), ended;
    user := Who(db, again.value);
    expect user == None, user;
    user := Who(db, ben.value);
    expect user == Some("ben"), user;

    // Asking whether a login is still good, for an open connection, is not using it. Long after the last use, that would be written down.
    var seen := Perform(db, Change(Logins.Logins, [Logins.Seen.To(1), Logins.Began.To(1)], Logins.User.Is("ben")));
    expect seen == Success(1), seen;
    var long := Policy.(idleSeconds := 10_000_000_000, mostSeconds := 10_000_000_000);
    var looked, _ := PerformWith(Some(db), Logins.UserOf(ben.value, long), true, keeping := false);
    expect looked == Success(Some("ben")), looked;
    var rows := Look(db, All(Tables.From(Logins.Logins)));
    expect rows.Success? && |rows.value| == 1 && rows.value[0].stored.seen == 1, rows;
    user := Who(db, ben.value, long);
    rows := Look(db, All(Tables.From(Logins.Logins)));
    expect rows.Success? && |rows.value| == 1 && rows.value[0].stored.seen > 1, rows;
    var swept := Perform(db, Logins.Sweep(long).Then((none: nat) => Logins.Sweep(Policy.(idleSeconds := 0)).Map((all: nat) => (none, all))));
    expect swept == Success((0, 1)), swept;
    ben := Perform(db, Logins.Begin("ben", Policy));
    expect ben.Success?, ben;

    // One that nobody used for too long, and all of one user.
    user := Who(db, ben.value, Policy.(idleSeconds := 0));
    expect user == None, user;
    user := Who(db, ben.value, Policy.(mostSeconds := 0));
    expect user == None, user;
    var all := Perform(db, Logins.Begin("ben", Policy).And(Logins.EndAll("ben")));
    expect all == Success(()), all;
    user := Who(db, ben.value);
    expect user == None, user;

    var with, without := Logins.WithCookie(Policy)("abc"), Logins.WithoutCookie(Policy)(());
    expect with.status == 204 && Text.Contains(with.Header("Set-Cookie").GetOr(""), Logins.CookieName(Policy) + "=abc"), with;
    expect Text.Contains(with.Header("Set-Cookie").GetOr(""), "HttpOnly"), with;
    expect Text.Contains(without.Header("Set-Cookie").GetOr(""), Logins.CookieName(Policy) + "=;"), without;
    db.Close();
  }

  // Who listens to the feed of a site: a real one, over the network.
  const Port := 18481

  class Listening extends Server.Program<bool> {
    const site: Web.Site
    const db: Db.Database
    const tokens: seq<string>
    constructor (site: Web.Site, db: Db.Database, tokens: seq<string>) { this.site, this.db, this.tokens := site, db, tokens; }

    method Hear(socket: WebSocket.Socket, text: string)
      decreases *
    {
      var heard := socket.Receive(20_000);
      expect heard == Success(WebSocket.Text(text)), (text, heard);
    }

    method Run() returns (result: bool)
      decreases *
    {
      if |tokens| != 2 { return false; }
      var url := "ws://127.0.0.1:" + Format.Nat(Port) + "/live";
      var nobody := WebSocket.Connect(url, [("Authorization", "Bearer x")]);
      expect nobody == Failure(WebSocket.Refused(401)), "nobody";
      var ana := WebSocket.Connect(url, [("Authorization", "Bearer " + tokens[0])]);
      var ben := WebSocket.Connect(url, [("Authorization", "Bearer " + tokens[1])]);
      expect ana.Success? && ben.Success?, (ana, ben);
      Hear(ana.value, "hello");
      Hear(ben.value, "hello");
      // Everybody hears what is for everybody, and only Ben what is for Ben.
      var told := site.service.Do(Tell("ben", "you").And(Tell("", "all")), false, "test");
      expect told == Success(()), told;
      Hear(ana.value, "all");
      Hear(ben.value, "you");
      Hear(ben.value, "all");
      // Who is logged out hears no more.
      var out := Perform(db, Logins.EndAll("ana"));
      expect out == Success(()), out;
      var ended := ana.value.Receive(20_000);
      expect ended == Failure(WebSocket.Closed(3000, "not logged in any more")), ended;
      told := site.service.Do(Tell("", "still here?"), false, "test");
      Hear(ben.value, "still here?");
      ben.value.Close();
      return true;
    }
  }

  function WhoIs(token: string): Plan<Option<string>> { Logins.UserOf(token, Policy) }

  method {:test} Feeds()
    decreases *
  {
    var memory := Sqlite.OpenMemory();
    expect memory.Success?;
    var db := memory.value;
    var feed := Web.Feed("/live", "hello", 1);
    var made := Web.NewSite(Web.App("Feeds", "1.0", [], Logins.Migrations, login := Some(WhoIs), feed := Some(feed)), Some(db));
    expect made.Success?, made.error;
    var tokens := Perform(db, ForEach(["ana", "ben"], (name: string) => Logins.Begin(name, Policy)));
    expect tokens.Success?, tokens;
    var handler := new Web.FeedHandler(made.value, feed);
    var listening := new Listening(made.value, db, tokens.value);
    var done := Server.ServeWhile(Server.Local(Port), made.value, listening, [Server.Sockets("/live", handler)]);
    expect done == Success(true), done;
    db.Close();
  }
}
