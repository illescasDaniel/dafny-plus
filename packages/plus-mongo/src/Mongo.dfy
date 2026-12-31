// Plus.Mongo: documents in MongoDB, with the types of the program.
//
//   var db :- Mongo.Open("mongodb://localhost:27017/shop");
//   var _ :- Mongo.Insert(db, Books, Book("Emma", 1815));
//   var old :- Mongo.All(db, Books.Where(Year.Below(1900)).OrderBy(Title.Ascending()).Limit(10));
//   var n :- Mongo.Change(db, Books, [Year.To(1816)], Title.Is("Emma"));
//
// Books, Title and Year are of Plus.Documents. A database can be used by several threads at once.
module Plus.Mongo {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Values = Json
  import S = Schema
  import opened Documents
  import Clock
  import Format
  import Parallel
  import Random
  import Text

  // Messages are from the database: good for a log, not for the users of a program.
  datatype Error =
    // There already is a document with this value in the "_id" or in a unique index.
    | Duplicate(message: string)
    // A document that the database does not accept: larger than 16 MB, or against the rules of the collection.
    | NotAccepted(message: string)
    // The database does not understand it, or cannot do it, such as transactions on a server that is alone.
    | WrongCommand(message: string)
    // A number with more than 34 digits, a value that looks like one of the kinds that JSON does not have and is none or cannot be written, or a change of the same field twice.
    | OutOfRange(message: string)
    // The document is not one that the program expects.
    | WrongData(problems: seq<S.Problem>)
    // Something else changed the same document at the same time. Trying again helps: Transact does.
    | Conflict(message: string)
    | Timeout(message: string)
    // The database cannot be reached, or went away. Whether something was done is not known.
    | NoConnection(message: string)
    // The name or the password is wrong, or this user may not do it.
    | NotAllowed(message: string)
    // Close or Finish was called before.
    | Closed
    // For the program's own reasons not to go on with a transaction.
    | Refused(message: string)
    | Other(message: string)

  // In words, for a log: it can say more than a client of the program should know.
  function Describe(error: Error): string {
    match error
    case Closed => "it is closed already: the database, the transaction or the cursor"
    case WrongData(problems) => "a document that is not one of those expected" + if problems == [] then "" else ": " + S.DescribeReadError(S.Invalid(problems))
    case Duplicate(m) => Text.Printable(m) case NotAccepted(m) => Text.Printable(m) case WrongCommand(m) => Text.Printable(m) case OutOfRange(m) => Text.Printable(m)
    case Conflict(m) => Text.Printable(m) case Timeout(m) => Text.Printable(m) case NoConnection(m) => Text.Printable(m) case NotAllowed(m) => Text.Printable(m)
    case Refused(m) => Text.Printable(m) case Other(m) => Text.Printable(m)
  }

  // Connects to a server, or to several that keep the same data. The address has the name of the database:
  //   mongodb://user:password@host:27017/shop?authSource=admin      mongodb+srv://user:password@cluster.example.net/shop
  // and all options of MongoDB's own drivers, such as `replicaSet`, `tls` and `maxPoolSize` (100 connections). When no server answers for 10 seconds
  // (`serverSelectionTimeoutMS`), it is NoConnection.
  method {:extern "Plus.MongoExterns", "Open"} Open(address: string) returns (r: Result<Database, Error>)

  // A new id, as MongoDB makes them: newer ones are greater.
  method {:extern "Plus.MongoExterns", "NewId"} NewId() returns (id: string)

  // ---------------------------------------------------------------- where

  // A Database, where each call is on its own; or a Transaction, all or none. The methods are for documents as JSON; those below know types.
  trait {:termination false} Session extends object {
    method InsertJson(collection: string, documents: seq<Json>) returns (r: Result<(), Error>)
    method FindJson(collection: string, condition: Json, order: Json, skip: nat, limit: Option<nat>) returns (r: Result<Reader, Error>)
    // The stages of an "aggregation pipeline": groups, joins, sums. The documents that come out of the last one.
    method Aggregate(collection: string, stages: seq<Json>) returns (r: Result<Reader, Error>)
    method CountJson(collection: string, condition: Json) returns (r: Result<nat, Error>)
    // How many documents the condition was true for: the first one, or all if `many`. With `orInsert` a new one is made when there is none.
    method ChangeJson(collection: string, condition: Json, changes: Json, many: bool, orInsert: bool) returns (r: Result<nat, Error>)
    // The first one after the change.
    method ChangeFirstJson(collection: string, condition: Json, order: Json, changes: Json, orInsert: bool) returns (r: Result<Option<Json>, Error>)
    method ReplaceJson(collection: string, condition: Json, document: Json, orInsert: bool) returns (r: Result<nat, Error>)
    method DeleteJson(collection: string, condition: Json) returns (r: Result<nat, Error>)
    // Any command of MongoDB: {"ping": 1}. Not for those that begin and end transactions.
    method Command(command: Json) returns (r: Result<Json, Error>)
  }

  // Documents that come little by little.
  class {:extern} Reader {
    // The next ones, `most` at most; none at all when there are no more.
    method {:extern} Take(most: nat) returns (r: Result<seq<Json>, Error>)
    // Ends its connections. A second Close does nothing.
    method {:extern} Close()
  }

  class {:extern} Database extends Session {
    method {:extern} InsertJson(collection: string, documents: seq<Json>) returns (r: Result<(), Error>)
    method {:extern} FindJson(collection: string, condition: Json, order: Json, skip: nat, limit: Option<nat>) returns (r: Result<Reader, Error>)
    method {:extern} Aggregate(collection: string, stages: seq<Json>) returns (r: Result<Reader, Error>)
    method {:extern} CountJson(collection: string, condition: Json) returns (r: Result<nat, Error>)
    method {:extern} ChangeJson(collection: string, condition: Json, changes: Json, many: bool, orInsert: bool) returns (r: Result<nat, Error>)
    method {:extern} ChangeFirstJson(collection: string, condition: Json, order: Json, changes: Json, orInsert: bool) returns (r: Result<Option<Json>, Error>)
    method {:extern} ReplaceJson(collection: string, condition: Json, document: Json, orInsert: bool) returns (r: Result<nat, Error>)
    method {:extern} DeleteJson(collection: string, condition: Json) returns (r: Result<nat, Error>)
    method {:extern} Command(command: Json) returns (r: Result<Json, Error>)

    // Starts a transaction; it needs a Finish. Transact is the easier way.
    method {:extern} Begin() returns (r: Result<Transaction, Error>)
    method {:extern} Close()
  }

  // Changes that take effect together, in Finish(true), or not at all. For one thread at a time. MongoDB can do this on a replica set, which may be one server, and on a cluster.
  class {:extern} Transaction extends Session {
    method {:extern} InsertJson(collection: string, documents: seq<Json>) returns (r: Result<(), Error>)
    method {:extern} FindJson(collection: string, condition: Json, order: Json, skip: nat, limit: Option<nat>) returns (r: Result<Reader, Error>)
    method {:extern} Aggregate(collection: string, stages: seq<Json>) returns (r: Result<Reader, Error>)
    method {:extern} CountJson(collection: string, condition: Json) returns (r: Result<nat, Error>)
    method {:extern} ChangeJson(collection: string, condition: Json, changes: Json, many: bool, orInsert: bool) returns (r: Result<nat, Error>)
    method {:extern} ChangeFirstJson(collection: string, condition: Json, order: Json, changes: Json, orInsert: bool) returns (r: Result<Option<Json>, Error>)
    method {:extern} ReplaceJson(collection: string, condition: Json, document: Json, orInsert: bool) returns (r: Result<nat, Error>)
    method {:extern} DeleteJson(collection: string, condition: Json) returns (r: Result<nat, Error>)
    method {:extern} Command(command: Json) returns (r: Result<Json, Error>)

    // Keeps the changes, or forgets them. After a call that failed nothing can be kept: Finish(true) then forgets, and fails with the reason of that call.
    method {:extern} Finish(keep: bool) returns (r: Result<(), Error>)
  }

  // ---------------------------------------------------------------- transactions

  // What to do in a transaction. For Transact, which may run it several times: Do should change nothing but the database.
  trait {:termination false} Work<T> extends object {
    method Do(session: Session) returns (r: Result<T, Error>)
      decreases *
  }

  // Runs `work` in a transaction. Its changes are kept when it succeeds and forgotten when it fails. Starts again after a Conflict, `attempts` times in all.
  method Transact<T>(db: Database, work: Work<T>, attempts: nat := 10) returns (r: Result<T, Error>)
    decreases *
  {
    var left: nat, pause: nat := attempts, 10;
    while true
      decreases *
    {
      r := Try(db, work);
      if left <= 1 || r.Success? || !r.error.Conflict? { return; }
      // Those who got in each other's way would do so again if they all started at once.
      var milliseconds := Random.Below(pause + 1);
      Clock.Sleep(milliseconds);
      left, pause := left - 1, if pause > 500 then 1000 else 2 * pause;
    }
  }

  method Try<T>(db: Database, work: Work<T>) returns (r: Result<T, Error>)
    decreases *
  {
    var transaction :- db.Begin();
    r := work.Do(transaction);
    var finished := transaction.Finish(r.Success?);
    if finished.Failure? && r.Success? { r := Failure(finished.error); }
  }

  // ---------------------------------------------------------------- reading

  // So many documents at a time are in memory as JSON. With all of them at once, much of the time goes into collecting garbage.
  const Portion := 1000

  method All<T>(session: Session, find: Find<T>) returns (r: Result<seq<T>, Error>)
    ensures r.Success? && find.limit.Some? ==> |r.value| <= find.limit.value
    decreases *
  {
    var cursor :- Read(session, find);
    var all: seq<T> := [];
    while true
      decreases *
    {
      var some :- cursor.Next(Portion);
      if some == [] { break; }
      all := all + some;
    }
    return Success(if find.limit.Some? && |all| > find.limit.value then all[..find.limit.value] else all);
  }

  // Little by little: there are never more in memory than Next returns, and those that are on their way.
  method Read<T>(session: Session, find: Find<T>) returns (r: Result<Cursor<T>, Error>)
    ensures r.Success? ==> fresh(r.value)
  {
    var reader :- session.FindJson(find.collection, find.condition.ToJson(), OrderJson(find.orders), find.skip, find.limit);
    var cursor := new Cursor(reader, find.schema);
    return Success(cursor);
  }

  class Cursor<T> {
    const reader: Reader
    const schema: S.Schema<T>

    constructor (reader: Reader, schema: S.Schema<T>) { this.reader, this.schema := reader, schema; }

    // The next ones, `most` at most; none at all when there are no more.
    method Next(most: nat := 1000) returns (r: Result<seq<T>, Error>)
      requires most > 0
      ensures r.Success? ==> |r.value| <= most
    {
      var documents :- reader.Take(most);
      var values := OfDocuments(schema, documents);
      if values.Failure? { reader.Close(); return Failure(values.error); }
      return Success(if |values.value| > most then values.value[..most] else values.value);
    }

    // For a cursor that is not read to its end.
    method Close() { reader.Close(); }
  }

  function OfDocuments<T>(schema: S.Schema<T>, documents: seq<Json>): (r: Result<seq<T>, Error>)
    ensures r.Success? ==> |r.value| == |documents| && forall i | 0 <= i < |documents| :: schema.read(documents[i]) == Success(r.value[i])
  { OfDocumentsFrom(schema, documents, 0, []) }

  function {:tailrecursion} OfDocumentsFrom<T>(schema: S.Schema<T>, documents: seq<Json>, i: nat, done: seq<T>): (r: Result<seq<T>, Error>)
    requires i == |done| <= |documents|
    requires forall k | 0 <= k < i :: schema.read(documents[k]) == Success(done[k])
    ensures r.Success? ==> |r.value| == |documents| && forall k | 0 <= k < |documents| :: schema.read(documents[k]) == Success(r.value[k])
    decreases |documents| - i
  {
    if i == |documents| then Success(done)
    else match schema.read(documents[i]) case Success(value) => OfDocumentsFrom(schema, documents, i + 1, done + [value]) case Failure(problems) => Failure(WrongData(problems))
  }

  method First<T>(session: Session, find: Find<T>) returns (r: Result<Option<T>, Error>)
    decreases *
  {
    var some :- All(session, find.Limit(1));
    return Success(if some == [] then None else Some(some[0]));
  }

  // Without its limit and its beginning.
  method Count<T>(session: Session, find: Find<T>) returns (r: Result<nat, Error>) { r := session.CountJson(find.collection, find.condition.ToJson()); }

  method Exists<T>(session: Session, find: Find<T>) returns (r: Result<bool, Error>)
    decreases *
  {
    var reader :- session.FindJson(find.collection, find.condition.ToJson(), Object([]), 0, Some(1));
    var some :- reader.Take(1);
    reader.Close();
    return Success(some != []);
  }

  // Documents made by an aggregation, with a schema of their own.
  method Gathered<T>(session: Session, collection: string, stages: seq<Json>, schema: S.Schema<T>) returns (r: Result<seq<T>, Error>)
    decreases *
  {
    var reader :- session.Aggregate(collection, stages);
    var all: seq<T> := [];
    while true
      decreases *
    {
      var some :- reader.Take(Portion);
      if some == [] { return Success(all); }
      var values := OfDocuments(schema, some);
      if values.Failure? { reader.Close(); return Failure(values.error); }
      all := all + values.value;
    }
  }

  // ---------------------------------------------------------------- changing

  // Returns the id of the new document, as JSON: that in its field "_id", or a new one of MongoDB.
  method Insert<T>(session: Session, collection: Collection<T>, value: T) returns (r: Result<Json, Error>) {
    var new_ :- WithId(collection.schema.write(value));
    var _ :- session.InsertJson(collection.name, [new_.json]);
    return Success(new_.id);
  }

  // So many at once in InsertAll: with fewer, waiting for the disk of the server takes longer than it saves.
  const AtOnce := 10_000

  // Many times faster than one after the other. When one of them is not accepted, those before it are there and the others are not, but for a transaction.
  method InsertAll<T>(session: Session, collection: Collection<T>, values: seq<T>) returns (r: Result<(), Error>)
    decreases *
  {
    var done, before: Option<Parallel.Running<Result<(), Error>>> := 0, None;
    while |values| - done > AtOnce
      invariant done <= |values|
      decreases |values| - done
    {
      // While the server has the one before.
      var some := Written(collection.schema, values[done..done + AtOnce]);
      if before.Some? { var _ :- before.value.Wait(); }
      var documents :- some;
      var inserting := new Inserting(session, collection.name, documents);
      var running := Parallel.Start(inserting);
      done, before := done + AtOnce, Some(running);
    }
    var some := Written(collection.schema, values[done..]);
    if before.Some? { var _ :- before.value.Wait(); }
    var documents :- some;
    if documents == [] { return Success(()); }
    r := session.InsertJson(collection.name, documents);
  }

  method Written<T>(schema: S.Schema<T>, values: seq<T>) returns (r: Result<seq<Json>, Error>) {
    var documents := new Json[|values|](_ => Null);
    for i := 0 to |values| {
      var new_ :- WithId(schema.write(values[i]));
      documents[i] := new_.json;
    }
    return Success(documents[..]);
  }

  class Inserting extends Parallel.Task<Result<(), Error>> {
    const session: Session
    const collection: string
    const documents: seq<Json>
    constructor (session: Session, collection: string, documents: seq<Json>) { this.session, this.collection, this.documents := session, collection, documents; }
    method Do() returns (r: Result<(), Error>)
      decreases *
    { r := session.InsertJson(collection, documents); }
  }

  datatype Document = Document(json: Json, id: Json)

  method WithId(document: Json) returns (r: Result<Document, Error>) {
    if !document.Object? { return Failure(WrongData([S.Problem([], S.NotOfKind(ObjectKind))])); }
    var there := Get(document.fields, "_id");
    if there.Some? { return Success(Document(document, there.value)); }
    var id := NewId();
    return Success(Document(Object([("_id", IdJson(id))] + document.fields), IdJson(id)));
  }

  // Changes all for which the condition is true. How many these were: Year.To(1816), Stock.Increase(-1).
  method Change<T>(session: Session, collection: Collection<T>, changes: seq<Documents.Change>, condition: Condition) returns (r: Result<nat, Error>) {
    if changes == [] { r := session.CountJson(collection.name, condition.ToJson()); return; }
    r := session.ChangeJson(collection.name, condition.ToJson(), ChangesJson(changes), true, false);
  }

  // Changes the first one in this order, and returns it as it is now. Nobody else gets the same one meanwhile: so several programs can share work.
  method ChangeFirst<T>(session: Session, find: Find<T>, changes: seq<Documents.Change>) returns (r: Result<Option<T>, Error>)
    requires changes != []
  { r := ChangeOne(session, find, changes, false); }

  // The one for which the condition is true, or a new one: it has the values that the condition asks for with Is, and the changes. Two that do this at once can both insert, unless there is
  // a unique index: then one of them is a Duplicate, and works when it is done again.
  method ChangeOrInsert<T>(session: Session, collection: Collection<T>, changes: seq<Documents.Change>, condition: Condition) returns (r: Result<T, Error>)
    requires changes != []
  {
    var some :- ChangeOne(session, collection.Where(condition), changes, true);
    return if some.Some? then Success(some.value) else Failure(Other("the changed document did not come back"));
  }

  method ChangeOne<T>(session: Session, find: Find<T>, changes: seq<Documents.Change>, orInsert: bool) returns (r: Result<Option<T>, Error>)
    requires changes != []
  {
    var document :- session.ChangeFirstJson(find.collection, find.condition.ToJson(), OrderJson(find.orders), ChangesJson(changes), orInsert);
    if document.None? { return Success(None); }
    match find.schema.read(document.value)
    case Success(value) => return Success(Some(value));
    case Failure(problems) => return Failure(WrongData(problems));
  }

  // Puts the value in the place of the document with its "_id", or inserts it. Without such a field in the schema it is always new.
  method Save<T>(session: Session, collection: Collection<T>, value: T) returns (r: Result<(), Error>) {
    var new_ :- WithId(collection.schema.write(value));
    var _ :- session.ReplaceJson(collection.name, Object([("_id", Object([("$eq", new_.id)]))]), new_.json, true);
    return Success(());
  }

  // How many there were. Delete(db, Books, Always) takes all.
  method Delete<T>(session: Session, collection: Collection<T>, condition: Condition) returns (r: Result<nat, Error>) { r := session.DeleteJson(collection.name, condition.ToJson()); }

  // Makes finding by these fields fast, and does nothing when it is there. unique: no two documents with the same values. seconds: a document goes away by itself so long after the date in its
  // (only) field: see Dates.
  method CreateIndex<T>(session: Session, collection: Collection<T>, fields: seq<Order>, unique: bool := false, seconds: Option<nat> := None) returns (r: Result<(), Error>)
    requires fields != []
  {
    var name := Text.Join(seq(|fields|, i requires 0 <= i < |fields| => fields[i].name + if fields[i].descending then "_-1" else "_1"), "_");
    var index := [("key", OrderJson(fields)), ("name", String(name))] + (if unique then [("unique", Bool(true))] else [])
      + if seconds.Some? then [("expireAfterSeconds", Number(seconds.value, 0))] else [];
    var _ :- session.Command(Object([("createIndexes", String(collection.name)), ("indexes", Array([Object(index)]))]));
    return Success(());
  }
}
