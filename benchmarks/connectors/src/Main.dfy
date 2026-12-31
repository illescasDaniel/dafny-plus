// Redis, MongoDB and S3, timed. compare.py runs the same work with the libraries of Node and Python. Prints numbers only: see there.
module ConnectorsBench {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Aws = Plus.Aws
  import Clock = Plus.Clock
  import D = Plus.Documents
  import Files = Plus.Files
  import Mongo = Plus.Mongo
  import Parallel = Plus.Parallel
  import Redis = Plus.Redis
  import S = Plus.Schema
  import S3 = Plus.S3
  import Strings = Std.Strings

  datatype Row = Row(id: int, name: string, year: int, tags: seq<string>)

  function RowSchema(): S.Schema<Row> {
    S.Object4("Row", S.Required("_id", S.Ints(), from := (r: Row) => r.id), S.Required("name", S.Strings(), from := (r: Row) => r.name), S.Required("year", S.Ints(), from := (r: Row) => r.year),
      S.Required("tags", S.ListOf(S.Strings()), from := (r: Row) => r.tags), make := (id, name, year, tags) => Row(id, name, year, tags))
  }

  const Rows := D.Collection("bench", RowSchema())
  const Id := D.At("_id", S.Ints())

  method Since(start: nat) returns (now: nat) {
    now := Clock.MonotonicNanoseconds();
    if now > start { print (now - start) / 1_000_000, "\n"; }
    now := Clock.MonotonicNanoseconds();
  }

  function Key(i: nat): string { "bench:" + Strings.OfInt(i) }

  class Asking extends Parallel.Task<bool> {
    const db: Redis.Database
    const from: nat
    constructor (db: Redis.Database, from: nat) { this.db, this.from := db, from; }
    method Do() returns (ok: bool)
      decreases *
    {
      for i := 0 to 2_500 {
        var key := Key((from + i) % 1000);
        var put := db.Set(key, "a value of some thirty characters");
        var got := db.Get(key);
        if put.Failure? || got.Failure? { return false; }
      }
      return true;
    }
  }

  method OnRedis(address: string)
    decreases *
  {
    var db :- expect Redis.Open(address);
    var t := Clock.MonotonicNanoseconds();
    for i := 0 to 5_000 {
      var put := db.Set(Key(i % 1000), "a value of some thirty characters");
      var got := db.Get(Key(i % 1000));
      expect put.Success? && got == Success(Some("a value of some thirty characters"));
    }
    t := Since(t);
    var tasks: seq<Parallel.Task<bool>> := [];
    for i := 0 to 16 { var task := new Asking(db, i * 60); tasks := tasks + [task]; }
    t := Clock.MonotonicNanoseconds();
    var done := Parallel.Run(tasks, 16);
    t := Since(t);
    expect false !in done;
    var commands := seq(100_000, i requires 0 <= i => ["SET", Key(i % 1000), "a value of some thirty characters"]);
    t := Clock.MonotonicNanoseconds();
    var all := db.DoAll(commands);
    t := Since(t);
    expect all.Success?;
    var _ := db.Delete(seq(1000, i requires 0 <= i => Key(i)));
  }

  method OnMongo(address: string)
    decreases *
  {
    var db :- expect Mongo.Open(address);
    var _ := Mongo.Delete(db, Rows, D.Always);
    var rows := seq(100_000, i requires 0 <= i => Row(i, "number " + Strings.OfInt(i), 1900 + i % 100, ["a", "some tag"]));
    var t := Clock.MonotonicNanoseconds();
    var made := Mongo.InsertAll(db, Rows, rows);
    t := Since(t);
    expect made.Success?, made;
    var all := Mongo.All(db, Rows.All());
    t := Since(t);
    expect all.Success? && |all.value| == 100_000;
    for i := 0 to 5_000 {
      var one := Mongo.First(db, Rows.Where(Id.Is(i * 19)));
      expect one.Success? && one.value.Some?;
    }
    t := Since(t);
    var _ := Mongo.Delete(db, Rows, D.Always);
  }

  class Putting extends Parallel.Task<bool> {
    const bucket: S3.Bucket
    const from: nat
    const bytes: seq<uint8>
    constructor (bucket: S3.Bucket, from: nat, bytes: seq<uint8>) { this.bucket, this.from, this.bytes := bucket, from, bytes; }
    method Do() returns (ok: bool)
      decreases *
    {
      for i := 0 to 100 {
        var put := bucket.Put(Key(from + i), bytes);
        var got := bucket.Get(Key(from + i));
        if put.Failure? || got.Failure? { return false; }
      }
      return true;
    }
  }

  method OnS3(endpoint: string, id: string, secret: string, folder: string)
    decreases *
  {
    var bucket := S3.Bucket("bench", Aws.Keys(id, secret), endpoint := Some(endpoint));
    var made := bucket.Create();
    expect made.Success?, made;
    var small := seq(10_000, i requires 0 <= i => (i % 251) as uint8);
    var t := Clock.MonotonicNanoseconds();
    for i := 0 to 300 {
      var put := bucket.Put(Key(i), small);
      var got := bucket.Get(Key(i));
      expect put.Success? && got.Success? && got.value.Some? && |got.value.value| == 10_000, put;
    }
    t := Since(t);
    var tasks: seq<Parallel.Task<bool>> := [];
    for i := 0 to 16 { var task := new Putting(bucket, i * 100, small); tasks := tasks + [task]; }
    t := Clock.MonotonicNanoseconds();
    var done := Parallel.Run(tasks, 16);
    t := Since(t);
    expect false !in done;
    var up := bucket.Upload("large", folder + "/large");
    t := Since(t);
    expect up.Success?, up;
    var down := bucket.Download("large", folder + "/back");
    t := Since(t);
    expect down == Success(true), down;
  }

  method Main(args: seq<string>)
    decreases *
  {
    if |args| == 3 && args[1] == "redis" { OnRedis(args[2]); }
    if |args| == 3 && args[1] == "mongo" { OnMongo(args[2]); }
    if |args| == 6 && args[1] == "s3" { OnS3(args[2], args[3], args[4], args[5]); }
  }
}
