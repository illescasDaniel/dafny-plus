module RedisTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Clock = Plus.Clock
  import Env = Plus.Env
  import Parallel = Plus.Parallel
  import Random = Plus.Random
  import Redis = Plus.Redis
  import S = Plus.Schema
  import Text = Plus.Text

  // PLUS_TEST_REDIS says where a server is: "redis://127.0.0.1:6379". What the tests put there has names that begin with "suite:", and goes away.
  method {:test} WithAServer()
    decreases *
  {
    var address := Env.Get("PLUS_TEST_REDIS");
    if address.None? { print "SKIPPED: PLUS_TEST_REDIS is not set\n"; return; }
    var db :- expect Redis.Open(address.value);
    var other :- expect Redis.Open(address.value);
    var at := Random.Uuid();
    at := "suite:" + at + ":";
    Values(db, at);
    Commands(db, at);
    Typed(db, at);
    Locks(db, other, at);
    Threads(db, at);
    Messages(db, other, at);
    db.Close();
    var closed := db.Get("a");
    expect closed == Failure(Redis.Closed), closed;
    other.Close();
    var addresses := ["", "redis://", "http://127.0.0.1", "redis://me:secret@127.0.0.1:x", "redis://127.0.0.1:1", "redis://127.0.0.1/x"];
    for i := 0 to |addresses| {
      var nobody := Redis.Open(addresses[i]);
      expect nobody.Failure? && nobody.error.NoConnection? && !Text.Contains(nobody.error.message, "secret"), nobody;
    }
  }

  method Values(db: Redis.Database, at: string) {
    var a, b := at + "a", at + "b \0\U{1F600}\r\n";
    var got := db.Get(a);
    expect got == Success(None), got;
    var set_ := db.Set(a, "1\r\n\0\U{E9}");
    expect set_.Success?, set_;
    got := db.Get(a);
    expect got == Success(Some("1\r\n\0\U{E9}")), got;
    set_ := db.SetBytes(b, [0, 255, 10]);
    var bytes := db.GetBytes(b);
    expect bytes == Success(Some([0, 255, 10])), bytes;
    got := db.Get(b);
    expect got == Success(Some("\0\U{FFFD}\n")), got;
    set_ := db.Set(b, "");
    var all := db.GetAll([b, at + "nothing", a]);
    expect all == Success([Some(""), None, Some("1\r\n\0\U{E9}")]), all;
    all := db.GetAll([]);
    expect all == Success([]), all;
    var isNew := db.SetNew(a, "2");
    expect isNew == Success(false), isNew;
    var n := db.Delete([a, b, at + "nothing"]);
    expect n == Success(2), n;
    n := db.Delete([]);
    expect n == Success(0), n;
    isNew := db.SetNew(a, "2", Some(1));
    expect isNew == Success(true), isNew;
    var there := db.Exists(a);
    expect there == Success(true), there;
    Clock.Sleep(1100);
    there := db.Exists(a);
    expect there == Success(false), there;
    there := db.Expire(a, 5);
    expect there == Success(false), there;
    var count := db.Increase(a, -3);
    expect count == Success(-3), count;
    there := db.Expire(a, 0);
    expect there == Success(true), there;
    count := db.Increase(a, 5, Some(1));
    expect count == Success(5), count;
    Clock.Sleep(600);
    count := db.Increase(a, 5, Some(1));
    expect count == Success(10), count;
    Clock.Sleep(600);
    count := db.Increase(a, 1, Some(100_000_000_000));
    expect count == Success(1), count;
    count := db.Increase(a, 0x7fff_ffff_ffff_ffff);
    expect count.Failure? && count.error.WrongCommand?, count;
    var allowed := [true, true, false];
    for i := 0 to 3 {
      var ok := Redis.Allow(db, at + "limit", 2, 5);
      expect ok == Success(allowed[i]), ok;
    }
    var _ := db.Delete([a, at + "limit"]);
  }

  method Commands(db: Redis.Database, at: string) {
    var list := at + "list";
    var reply := db.Do(["RPUSH", list, "a b", "\"c'\r\n", ""]);
    expect reply == Success(Redis.Number(3)), reply;
    reply := db.Do(["LRANGE", list, "0", "-1"]);
    expect reply == Success(Redis.List([Redis.Text("a b"), Redis.Text("\"c'\r\n"), Redis.Text("")])), reply;
    reply := db.Do(["LPOP", at + "nothing"]);
    expect reply == Success(Redis.Nothing), reply;
    reply := db.Do(["EVAL", "return {1, {'x'}, false}", "1", list]);
    expect reply == Success(Redis.List([Redis.Number(1), Redis.List([Redis.Text("x")]), Redis.Nothing])), reply;
    reply := db.Do(["GET", list]);
    expect reply.Failure? && reply.error.WrongCommand?, reply;
    reply := db.Do(["NOTHING"]);
    expect reply.Failure? && reply.error.WrongCommand?, reply;
    var shared := [["subscribe", "x"], ["SELECT", "1"], ["Multi"], ["CLIENT", "reply", "OFF"], ["client", "No-Evict", "on"], ["script", "debug", "yes"]];
    for i := 0 to |shared| {
      reply := db.Do(shared[i]);
      expect reply.Failure? && reply.error.WrongCommand?, reply;
    }
    // Waiting for a queue, and not for ever.
    reply := db.Do(["BLPOP", at + "empty", "0.1"], 2000);
    expect reply == Success(Redis.Nothing), reply;
    reply := db.Do(["BLPOP", at + "empty", "0"], 100);
    expect reply.Failure? && reply.error.Timeout?, reply;
    // Large ones, and many.
    var large := seq(3_000_000, i => if i % 7 == 0 then '\n' else 'x');
    var put := db.Set(list, large);
    expect put.Success?, put;
    var got := db.Get(list);
    expect got == Success(Some(large));
    var many := db.DoAll(seq(20_000, i => ["GETRANGE", list, "0", "99"]));
    expect many == Success(seq(20_000, i => Redis.Text(large[..100])));
    var _ := db.Delete([list]);
    for i := 0 to 2 {
      var all := db.DoAll([["DEL", list], ["RPUSH", list, "x"], ["LLEN", list], ["DEL", list]], together := i == 1);
      expect all == Success([Redis.Number(0), Redis.Number(1), Redis.Number(1), Redis.Number(1)]), all;
      all := db.DoAll([["SET", list, "x"], ["LLEN", list], ["DEL", list]], together := i == 1);
      expect all.Failure? && all.error.WrongCommand?, all;
      reply := db.Do(["GET", list]);
      expect reply == Success(Redis.Nothing), reply;
      // One that the server does not take at all, and many answers after it: none of them is for the next who asks.
      all := db.DoAll([["NOTHING"]] + seq(20_000, _ => ["SET", list, "x"]), together := i == 1);
      expect all.Failure? && all.error.WrongCommand?, all;
      var next := db.Get(list);
      expect next == Success(if i == 1 then None else Some("x")), next;
      var _ := db.Delete([list]);
      all := db.DoAll([], together := i == 1);
      expect all == Success([]), all;
    }
  }

  class Made extends Redis.Source<seq<int>, string> {
    const fails: bool
    constructor (fails: bool) { this.fails := fails; }
    method Make() returns (r: Result<seq<int>, string>)
      decreases *
    { return if fails then Failure("no") else Success([3]); }
  }

  method Typed(db: Redis.Database, at: string)
    decreases *
  {
    var schema := S.ListOf(S.Ints());
    var key := at + "typed";
    var none := Redis.Load(db, key, schema);
    expect none == Success(None), none;
    var bad := new Made(true);
    var good := new Made(false);
    var r := Redis.Cached(db, key, schema, 5, bad);
    expect r == Failure("no"), r;
    r := Redis.Cached(db, key, schema, 5, good);
    expect r == Success([3]), r;
    r := Redis.Cached(db, key, schema, 5, bad);
    expect r == Success([3]), r;
    var _ := db.Set(key, "x");
    none := Redis.Load(db, key, schema);
    expect none.Failure? && none.error.WrongData?, none;
    r := Redis.Cached(db, key, schema, 5, good);
    expect r == Success([3]), r;
    var stored := Redis.Store(db, key, schema, [1, 2]);
    expect stored.Success?, stored;
    none := Redis.Load(db, key, schema);
    expect none == Success(Some([1, 2])), none;
    var _ := db.Delete([key]);
  }

  method Locks(db: Redis.Database, other: Redis.Database, at: string)
    decreases *
  {
    var name := at + "lock";
    var mine :- expect Redis.TryLock(db, name, 10);
    expect mine.Some?;
    var theirs := Redis.TryLock(other, name, 10, 120);
    expect theirs == Success(None), theirs;
    var no := Redis.Unlock(other, Redis.Lock(name, "somebody"));
    expect no == Success(false), no;
    no := Redis.Extend(db, mine.value, 1);
    expect no == Success(true), no;
    theirs := Redis.TryLock(other, name, 10, 2000);
    expect theirs.Success? && theirs.value.Some?, theirs;
    no := Redis.Unlock(db, mine.value);
    expect no == Success(false), no;
    no := Redis.Unlock(other, theirs.value.value);
    expect no == Success(true), no;
  }

  class Counting extends Parallel.Task<bool> {
    const db: Redis.Database
    const key: string
    constructor (db: Redis.Database, key: string) { this.db, this.key := db, key; }
    method Do() returns (r: bool)
      decreases *
    {
      for i := 0 to 500 {
        var n := db.Increase(key);
        if n.Failure? { return false; }
      }
      return true;
    }
  }

  method Threads(db: Redis.Database, at: string)
    decreases *
  {
    var tasks: seq<Parallel.Task<bool>> := [];
    for i := 0 to 8 { var task := new Counting(db, at + "count"); tasks := tasks + [task]; }
    var done := Parallel.Run(tasks, 8);
    expect false !in done;
    var n := db.Get(at + "count");
    expect n == Success(Some("4000")), n;
    var _ := db.Delete([at + "count"]);
  }

  method Messages(db: Redis.Database, other: Redis.Database, at: string) {
    var news :- expect other.Subscribe(at + "news");
    var all :- expect other.Subscribe(at + "*", isPattern := true);
    var none := news.Next(50);
    expect none == Success(None), none;
    for i := 0 to 3 {
      var n := db.Publish(at + "news", ["a", "\U{E9}", ""][i]);
      expect n == Success(2), n;
    }
    // Several at once are there one after the other, however they came.
    var at_once := db.DoAll(seq(100, _ => ["PUBLISH", at + "news", "x"]));
    expect at_once.Success?;
    for i := 0 to 3 {
      var next := news.Next(2000);
      expect next == Success(Some(Redis.Message(at + "news", ["a", "\U{E9}", ""][i]))), next;
      next := all.Next(2000);
      expect next == Success(Some(Redis.Message(at + "news", ["a", "\U{E9}", ""][i]))), next;
    }
    for i := 0 to 100 {
      var next := news.Next(1000);
      expect next == Success(Some(Redis.Message(at + "news", "x"))), (i, next);
    }
    none := news.Next(0);
    expect none == Success(None), none;
    news.Close();
    none := news.Next(0);
    expect none == Failure(Redis.Closed), none;
    all.Close();
  }
}
