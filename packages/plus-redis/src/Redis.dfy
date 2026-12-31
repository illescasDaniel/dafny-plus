// Plus.Redis: Redis, Valkey and all that speak like them: a cache, counters, locks, queues, and messages between programs.
//
//   var cache :- Redis.Open("redis://localhost:6379");
//   var _ :- cache.Set("greeting", "hello", seconds := Some(60));
//   var text :- cache.Get("greeting");                                    // None when it is not there, or not any more
//   var visits :- cache.Increase("visits");
//   var _ :- Redis.Store(cache, "note:7", NoteSchema(), note);            // any type with a schema, as JSON
//   var reply :- cache.Do(["ZADD", "scores", "5", "Ana"]);                // every other command
//
// Every method can be called from several threads.
module Plus.Redis {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Clock
  import Format
  import Json
  import Random
  import Schema
  import Text
  import Utf8

  datatype Error =
    // The server cannot be reached, or went away. Whether something was done is not known.
    | NoConnection(message: string)
    | Timeout(message: string)
    // The server does not understand it, or there is something of another kind under this key.
    | WrongCommand(message: string)
    // The password is wrong, or this user may not do it.
    | NotAllowed(message: string)
    // The memory that the server may use is full.
    | Full(message: string)
    // What is under the key is not what the program expects.
    | WrongData(message: string)
    | Closed
    | Other(message: string)

  // In words, for a log.
  function Describe(error: Error): string {
    match error
    case Closed => "it is closed already"
    case WrongData(m) => "not what was expected: " + Text.Printable(m)
    case NoConnection(m) => Text.Printable(m) case Timeout(m) => Text.Printable(m) case WrongCommand(m) => Text.Printable(m) case NotAllowed(m) => Text.Printable(m)
    case Full(m) => Text.Printable(m) case Other(m) => Text.Printable(m)
  }

  // What a command answers. Bytes that are no text in UTF-8 become U+FFFD here; GetBytes gives them as they are.
  datatype Reply = Nothing | Number(n: int) | Text(text: string) | List(items: seq<Reply>)

  // Connects to a server:
  //   redis://user:password@host:6379/0      rediss://... with TLS, whose certificate is checked; ?sslrootcert=/a/file.pem says by whom, when the system does not know them
  // When the server goes away calls fail, and work again once it is back. Not for a cluster of servers that divide the keys between them.
  method {:extern "Plus.RedisExterns", "Open"} Open(address: string) returns (r: Result<Database, Error>)

  // How long something is kept: seconds := Some(60). None: until it is deleted.
  class {:extern} Database {
    method {:extern} Get(key: string) returns (r: Result<Option<string>, Error>)
    method {:extern} GetBytes(key: string) returns (r: Result<Option<seq<uint8>>, Error>)
    // Many at once, in the order of the keys.
    method {:extern} GetAll(keys: seq<string>) returns (r: Result<seq<Option<string>>, Error>)

    method {:extern} Set(key: string, value: string, seconds: Option<nat> := None) returns (r: Result<(), Error>)
      requires seconds != Some(0)
    method {:extern} SetBytes(key: string, value: seq<uint8>, seconds: Option<nat> := None) returns (r: Result<(), Error>)
      requires seconds != Some(0)
    // Only if there is nothing under this key. False if there is: of several that try at once, one gets true.
    method {:extern} SetNew(key: string, value: string, seconds: Option<nat> := None) returns (r: Result<bool, Error>)
      requires seconds != Some(0)

    // How many of them were there.
    method {:extern} Delete(keys: seq<string>) returns (r: Result<nat, Error>)
    method {:extern} Exists(key: string) returns (r: Result<bool, Error>)
    // From now on. False when there is nothing under this key.
    method {:extern} Expire(key: string, seconds: nat) returns (r: Result<bool, Error>)

    // The number after it. One that is not there counts as 0, and ends `seconds` after it was made: later calls do not make it last longer.
    method {:extern} Increase(key: string, n: int := 1, seconds: Option<nat> := None) returns (r: Result<int, Error>)
      requires seconds != Some(0)

    // Any command: the name and its arguments. Each part is one argument, whatever is in it. Those that change the connection (SELECT, SUBSCRIBE, MULTI) are a WrongCommand.
    // For one that waits (BLPOP) give it longer than that; 0 is without end.
    method {:extern} Do(command: seq<string>, timeoutMilliseconds: nat := 5000) returns (r: Result<Reply, Error>)
      requires command != []
    // Many in one journey. together: nobody else's commands come in between (MULTI and EXEC). When one fails the others are done all the same, and the result is its error.
    method {:extern} DoAll(commands: seq<seq<string>>, together: bool := false, timeoutMilliseconds: nat := 5000) returns (r: Result<seq<Reply>, Error>)
      requires forall command <- commands :: command != []

    // To all who listen now. How many of them there are, on this server.
    method {:extern} Publish(channel: string, text: string) returns (r: Result<nat, Error>)
    // Listens to a channel, or with isPattern := true to all like "news.*". It has a connection of its own, where messages wait until Next takes them.
    method {:extern} Subscribe(channel: string, isPattern: bool := false) returns (r: Result<Subscription, Error>)

    method {:extern} Close()
  }

  datatype Message = Message(channel: string, text: string)

  class {:extern} Subscription {
    // The next one, if there is one before so many milliseconds have gone by. NoConnection: messages may be lost; the call after it listens anew.
    method {:extern} Next(milliseconds: nat) returns (r: Result<Option<Message>, Error>)
    method {:extern} Close()
  }

  // ---------------------------------------------------------------- values with types

  method Store<T>(db: Database, key: string, schema: Schema.Schema<T>, value: T, seconds: Option<nat> := None) returns (r: Result<(), Error>)
    requires seconds != Some(0)
  { r := db.Set(key, Schema.ToText(schema, value), seconds); }

  method Load<T>(db: Database, key: string, schema: Schema.Schema<T>) returns (r: Result<Option<T>, Error>) {
    var bytes :- db.GetBytes(key);
    if bytes.None? { return Success(None); }
    match Schema.OfBytes(schema, bytes.value)
    case Success(value) => return Success(Some(value));
    case Failure(error) => return Failure(WrongData(Schema.DescribeBytesError(error)));
  }

  // Where a value comes from when it is not in the cache.
  trait {:termination false} Source<T, E> extends object {
    method Make() returns (r: Result<T, E>)
      decreases *
  }

  // The value from the cache, or a new one that is then kept for so long. The cache only makes this faster: when it does not work, or has something else, the value is made.
  method Cached<T, E>(db: Database, key: string, schema: Schema.Schema<T>, seconds: nat, source: Source<T, E>) returns (r: Result<T, E>)
    requires seconds > 0
    decreases *
  {
    var there := Load(db, key, schema);
    if there.Success? && there.value.Some? { return Success(there.value.value); }
    r := source.Make();
    if r.Success? { var _ := Store(db, key, schema, r.value, Some(seconds)); }
  }

  // ---------------------------------------------------------------- limits

  // Whether this may be done once more: `most` times in `seconds`, for all programs together. Allow(cache, "login:" + address, 10, 60)
  method Allow(db: Database, name: string, most: nat, seconds: nat) returns (r: Result<bool, Error>)
    requires seconds > 0
  {
    var count :- db.Increase(name, 1, Some(seconds));
    return Success(count <= most);
  }

  // ---------------------------------------------------------------- locks

  datatype Lock = Lock(name: string, owner: string)

  // So that only one of several programs does something. It ends after `seconds` by itself, in case this program stops: whoever needs longer calls Extend. None when somebody else still
  // has it after `waitMilliseconds`. Redis can forget a lock when its server fails, so this is to save work, not for money: that belongs in a transaction of a database.
  method TryLock(db: Database, name: string, seconds: nat, waitMilliseconds: nat := 0) returns (r: Result<Option<Lock>, Error>)
    requires seconds > 0
    decreases *
  {
    var owner := Random.Uuid();
    var started := Clock.MonotonicNanoseconds();
    while true
      decreases *
    {
      var isMine :- db.SetNew(name, owner, Some(seconds));
      if isMine { return Success(Some(Lock(name, owner))); }
      var now := Clock.MonotonicNanoseconds();
      var gone := if now > started then (now - started) / 1_000_000 else 0;
      if gone >= waitMilliseconds { return Success(None); }
      var left := waitMilliseconds - gone;
      Clock.Sleep(if left < 50 then left else 50);
    }
  }

  // False when it was not ours any more: then somebody else may have been at work already.
  method Unlock(db: Database, lock: Lock) returns (r: Result<bool, Error>) {
    r := IfMine(db, lock, "return redis.call('DEL', KEYS[1])", "0");
  }

  // So many seconds from now.
  method Extend(db: Database, lock: Lock, seconds: nat) returns (r: Result<bool, Error>)
    requires seconds > 0
  { r := IfMine(db, lock, "return redis.call('EXPIRE', KEYS[1], ARGV[2])", Format.Nat(seconds)); }

  method IfMine(db: Database, lock: Lock, what: string, argument: string) returns (r: Result<bool, Error>) {
    var reply :- db.Do(["EVAL", "if redis.call('GET', KEYS[1]) == ARGV[1] then " + what + " else return 0 end", "1", lock.name, lock.owner, argument]);
    return Success(reply == Number(1));
  }
}
