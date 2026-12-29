// Many who write to one SQLite file at the same time: those that have to wait share a transaction (see Db.Database.Perform), and none of
// them may notice. Here because it needs a server and a client, which plus-sqlite does not have.
module WritersTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Plans
  import opened Plus.Tables
  import Plus.Clock
  import Plus.Db
  import Plus.Files
  import Plus.Format
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Http.WebSocket
  import Plus.Sql
  import Plus.Sqlite
  import Plus.Text

  const Port := 18477
  const Base := "http://127.0.0.1:18477"
  const Word := Col("words", "word", Texts()).Key()
  const Words: Table<string> := Table1("words", Word.From((w: string) => w), make := w => w)

  // What a client asks for: "add milk".
  function PlanOf(line: string): Plan<string> {
    var parts := Text.Split(line, ' ');
    if |parts| != 2 then Stop(Missing(line))
    else
      var word := parts[1];
      match parts[0]
      case "add" => Insert(Words, word).IfTaken("taken")
      // How many there are, this one included: it has to see what those before it added, and nothing of what was undone.
      case "count" => Insert(Words, word).And(Count(From(Words))).Map((n: nat) => Format.Nat(n))
      case "undo" => Insert(Words, word).And(Stop(NotValid("undone")))
      case "wrong" => Insert(Words, word).And(Run([Sql.Code("nonsense")])).As(word)
      // Something that only the COMMIT finds out.
      case "late" => Insert(Words, word).And(Run([Sql.Code("INSERT INTO late VALUES (1, 2)")])).As(word)
      case _ => Stop(Missing(line))
  }

  // Each socket has a thread of its own, so all of them can wait for the database at once.
  class Writer extends Server.SocketHandler {
    const db: Db.Database
    constructor (db: Db.Database) { this.db := db; }

    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      return None;
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      while true
        decreases *
      {
        var line := socket.Receive();
        if !(line.Success? && line.value.Text?) { return; }
        if line.value.text == "nested" {
          var outer := new Nested(db, 1);
          var r := db.Perform(outer);
          expect r == Success(()), r;
          expect outer.answer.Some? && outer.answer.value.Failure? && outer.answer.value.error.Timeout?, outer.answer;
          var _ := socket.Send(WebSocket.Text("nested"));
          continue;
        }
        var done := Perform(db, PlanOf(line.value.text));
        var _ := socket.Send(WebSocket.Text(match done
          case Success(text) => text
          case Failure(Broken(error)) => if error.BrokenReference? then "broken reference" else if error.WrongStatement? then "wrong" else "?"
          case Failure(reason) => if reason.Refused? then "?" else reason.message));
      }
    }
  }

  // Jobs that no plan can be: one asks for another one while it is at it, which nobody can do before it ends.
  class Nested extends Db.Job {
    const db: Db.Database
    const depth: nat
    var answer: Option<Result<(), Db.Error>>
    constructor (db: Db.Database, depth: nat) { this.db := db; this.depth := depth; }

    method Do(transaction: Db.Transaction) returns (keep: bool)
      modifies this
      decreases *
    {
      if depth > 0 {
        var inner := new Nested(db, depth - 1);
        var r := db.Perform(inner);
        answer := Some(r);
      }
      return true;
    }
  }

  class Nothing extends Server.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      return EmptyResponse(404);
    }
  }

  class Asks extends Server.Program<bool> {
    const db: Db.Database
    constructor (db: Db.Database) { this.db := db; }

    // Sends all lines while somebody else is writing, each on a connection of its own.
    method Together(lines: seq<string>) returns (answers: seq<string>)
      ensures |answers| == |lines|
      decreases *
    {
      var first := db.Begin();
      expect first.Success?, first.error;
      var sockets: seq<WebSocket.Socket> := [];
      for i := 0 to |lines|
        invariant |sockets| == i
      {
        var socket := WebSocket.Connect(Base);
        expect socket.Success?, socket;
        var sent := socket.value.Send(WebSocket.Text(lines[i]));
        expect sent.Success?, sent;
        sockets := sockets + [socket.value];
      }
      Clock.Sleep(200);   // until they wait for the database
      var finished := first.value.Finish(true);
      expect finished.Success?, finished;
      answers := [];
      for i := 0 to |lines|
        invariant |answers| == i
      {
        var answer := sockets[i].Receive(20_000);
        expect answer.Success? && answer.value.Text?, (lines[i], answer);
        answers := answers + [answer.value.text];
        sockets[i].Close();
      }
    }

    method Words_() returns (words: seq<string>)
      decreases *
    {
      var all := Look(db, All(Words.OrderBy(Word.Ascending())));
      expect all.Success?, all;
      return all.value;
    }

    method Run() returns (result: bool)
      decreases *
    {
      // Some fail, and the others do not notice.
      var answers := Together(["add a", "undo x", "wrong y", "add b", "nothing", "add c"]);
      expect answers == ["a", "undone", "wrong", "b", "nothing", "c"], answers;
      var words := Words_();
      expect words == ["a", "b", "c"], words;
      // Who wants the same gets it once.
      answers := Together(["add d", "add d", "add d"]);
      expect multiset(answers) == multiset{"d", "taken", "taken"}, answers;
      // Each sees the ones before it.
      answers := Together(["count e", "undo x", "count f", "count g"]);
      expect multiset(answers) == multiset{"5", "undone", "6", "7"}, answers;
      // One that breaks the COMMIT for all: they start again, each on its own.
      answers := Together(["add h", "late x", "add i", "count j"]);
      expect answers[..3] == ["h", "broken reference", "i"] && answers[3] in ["8", "9", "10"], answers;
      words := Words_();
      expect words == ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"], words;

      // Nobody waits for ever: what was not done in time is not done later either.
      var first := db.Begin();
      expect first.Success?, first.error;
      var socket := WebSocket.Connect(Base);
      expect socket.Success?, socket;
      var sent := socket.value.Send(WebSocket.Text("add late"));
      var late := socket.value.Receive(20_000);
      expect late == Success(WebSocket.Text("?")), late;
      var finished := first.value.Finish(true);
      expect finished.Success?, finished;
      sent := socket.value.Send(WebSocket.Text("count k"));
      late := socket.value.Receive(20_000);
      expect late == Success(WebSocket.Text("11")), late;
      // Neither does one that waits for itself. Who is behind it gives up in time as well, and then its word is not there.
      answers := Together(["nested", "add z"]);
      expect answers[0] == "nested" && answers[1] in ["z", "?"], answers;
      words := Words_();
      expect ("z" in words) == (answers[1] == "z"), (answers, words);
      return true;
    }
  }

  method {:test} Writers()
    decreases *
  {
    var folder := "/tmp/plus-sqlite-tests";
    var _ := Files.CreateDirectory(folder);
    var path := folder + "/writers.db";
    var there := Sqlite.Open(path);
    expect there.Success?, there.error;
    var db := there.value;
    var made := db.Run(CreateStatement(Words));
    expect made.Success?, made;
    made := db.Run([Sql.Code("CREATE TABLE late (id INTEGER PRIMARY KEY, other INTEGER REFERENCES late (id) DEFERRABLE INITIALLY DEFERRED)")]);
    expect made.Success?, made;
    var nothing := new Nothing();
    var writer := new Writer(db);
    var asks := new Asks(db);
    var r := Server.ServeWhile(Server.Local(Port), nothing, asks, [Server.Sockets("/", writer)]);
    expect r == Success(true), r;
    db.Close();
    var _ := Files.Delete(path);
  }
}
