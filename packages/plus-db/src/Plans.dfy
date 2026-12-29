// Plus.Plans: what to do with a database, as a value. A Plan does nothing by itself: it says which statements to run, and
// what to make of their rows. So it is a function's result like any other: immutable, put together from smaller ones,
// and there can be proofs about it.
//
//   function Rename(id: nat, name: string): Plan<Note> {
//     Find(Notes.Where(Id.Is(id)), "There is no such note.").Then((note: Note) =>
//     Change(Notes, [Name.To(name)], Id.Is(id)).And(
//     Done(note.(name := name))))
//   }
//
//   var note :- Perform(db, Rename(7, "Milk"));
//
// Perform runs a plan in one transaction, all of it or nothing, and again when somebody else got in the way: as a plan
// has no effects of its own, that is always safe.
module Plus.Plans {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Sql
  import Tables
  import Paging
  import Format
  import Db
  import Clock
  import Random
  import S = Schema

  // ---------------------------------------------------------------- plans

  // Why a plan stops. Whatever it changed is taken back then. The messages of all but the last are for the users of a
  // program: Plus.Web answers with them, as 404, 409, 403, 401, 422 and the status of your own. Those of `Broken` are for a log.
  datatype Reason =
    | Missing(message: string)
    | Taken(message: string)
    | Forbidden(message: string)
    | Unauthorized(message: string)
    | NotValid(message: string)
    | Refused(status: nat, message: string)   // for any other status of HTTP, such as 410 or 429
    | Broken(error: Db.Error)

  // What a plan can ask for. Rather use the functions below, which know what the reply is.
  datatype Question =
    | AskDialect
    | AskRows(statement: Sql.Statement, changing: bool)   // INSERT ... RETURNING has rows, and changes something
    | AskRun(statement: Sql.Statement)
    | AskTime
    | AskRandom(count: nat)
    | AskToTell(topic: string, message: string)
    // Nothing. Long loops ask it to keep the stack small.
    | AskNothing
  {
    predicate Changes() { AskRun? || (AskRows? && changing) }
  }

  datatype Returned =
    | IsDialect(dialect: Sql.Dialect)
    | IsRows(rows: seq<seq<Sql.Value>>)
    | IsCount(count: nat)
    | IsTime(unixMilliseconds: int)
    | IsRandom(bytes: seq<uint8>)
    | IsNothing
    | Failed(error: Db.Error)

  // Where a plan is: at its end, or at a question.
  datatype State<T> =
    | Ended(value: T)
    | Stopped(reason: Reason)
    | Asking(question: Question)

  // Steps that end in a T, or stop: what it is at, and how it goes on after the reply.
  //
  // A codatatype, as Dafny then lets Then go on inside of `next`. It has only one constructor because of a mistake in Dafny
  // 4.11: in C#, `p.Ask?` of a codatatype with several is false when p was not computed yet.
  codatatype Plan<T> = Plan(state: State<T>, next: Returned -> Plan<T>)
  {
    // Goes on with what this plan ends in. After a Stop, nothing goes on.
    //
    // Write a.Then(x => b.Then(y => c)), as the examples do. Each layer of (a.Then(...)).Then(...) costs time at every later
    // question, and stack: a loop that adds one for every item is for ForEach and Fold.
    function Then<U>(after: T -> Plan<U>): Plan<U> {
      match state
      case Ended(value) => after(value)
      case Stopped(reason) => Stop(reason)
      case Asking(question) => Plan(Asking(question), (reply: Returned) => next(reply).Then(after))
    }

    // Goes on with another plan, whatever this one ends in. That plan is made at once: a function that calls itself for the rest
    // should use Then, which makes it when it is its turn.
    function And<U>(next: Plan<U>): Plan<U> { Then((_: T) => next) }

    // Ends in this value instead.
    function As<U>(value: U): Plan<U> { Map((_: T) => value) }

    // Makes something else of what the plan ends in.
    function Map<U>(make: T -> U): Plan<U> {
      match state
      case Ended(value) => Done(make(value))
      case Stopped(reason) => Stop(reason)
      case Asking(question) => Plan(Asking(question), (reply: Returned) => next(reply).Map(make))
    }

    // Another reason, for when this plan stops. It stops all the same: a database may take no more statements in this
    // transaction after one has failed.
    function Instead(change: Reason -> Reason): Plan<T> {
      match state
      case Ended(value) => Done(value)
      case Stopped(reason) => Stop(change(reason))
      case Asking(question) => Plan(Asking(question), (reply: Returned) => next(reply).Instead(change))
    }

    // What to say when a value of a Unique or Key column is there already: Insert(...).IfTaken("The name is taken.").
    function IfTaken(message: string): Plan<T> {
      Instead((reason: Reason) => if reason.Broken? && reason.error.Duplicate? then Taken(message) else reason)
    }
  }

  // The plan that does nothing, and ends in this value.
  function Done<T>(value: T): Plan<T> { Plan(Ended(value), (_: Returned) => Done(value)) }

  // The plan that stops here.
  function Stop<T>(reason: Reason): Plan<T> { Plan(Stopped(reason), (_: Returned) => Stop(reason)) }

  function Ask<T>(question: Question, next: Returned -> Plan<T>): Plan<T> { Plan(Asking(question), next) }

  // Goes on only if `condition` is true.
  function Check(condition: bool, otherwise: Reason): Plan<()> {
    if condition then Done(()) else Stop(otherwise)
  }

  // The value, or stops when there is none.
  function OrStop<T>(value: Option<T>, otherwise: Reason): Plan<T> {
    if value.Some? then Done(value.value) else Stop(otherwise)
  }

  // One after the other, with the results of both.
  function Pair<A, B>(a: Plan<A>, b: Plan<B>): Plan<(A, B)> {
    a.Then((x: A) => b.Map((y: B) => (x, y)))
  }

  // The plan for every item, in order, with all the results. To add many rows, InsertAll is much faster.
  function ForEach<A, B>(items: seq<A>, plan: A -> Plan<B>): Plan<seq<B>> { ForEachFrom(items, plan, 0, []) }

  function ForEachFrom<A, B>(items: seq<A>, plan: A -> Plan<B>, i: nat, done: seq<B>): Plan<seq<B>>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Done(done)
    else plan(items[i]).Then((x: B) => Ask(AskNothing, (_: Returned) => ForEachFrom(items, plan, i + 1, done + [x])))
  }

  // Goes through the items in order, with what is known so far: from `start`, every item makes the next state.
  function Fold<A, S>(items: seq<A>, start: S, step: (S, A) -> Plan<S>): Plan<S> { FoldFrom(items, start, step, 0) }

  function FoldFrom<A, S>(items: seq<A>, state: S, step: (S, A) -> Plan<S>, i: nat): Plan<S>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Done(state)
    else step(state, items[i]).Then((next: S) => Ask(AskNothing, (_: Returned) => FoldFrom(items, next, step, i + 1)))
  }

  // ---------------------------------------------------------------- reading

  // Stops when the reply is not what was asked for.
  function Wrong<T>(reply: Returned): Plan<T> {
    Stop(Broken(if reply.Failed? then reply.error else Db.Other("a reply to another question")))
  }

  // Runs a statement of your own and reads its rows. Say so when it changes something too, such as UPDATE ... RETURNING.
  function Rows<T>(statement: Sql.Statement, read: seq<Sql.Value> -> Result<T, Tables.ReadError>, changing: bool := false)
    : Plan<seq<T>>
  {
    Ask(AskRows(statement, changing), (reply: Returned) =>
      if !reply.IsRows? then Wrong(reply)
      else
        match Db.ReadRows(reply.rows, read)
        case Success(values) => Done(values)
        case Failure(error) => Stop(Broken(error)))
  }

  // All rows of the query.
  function All<T>(query: Tables.Query<T>): Plan<seq<T>> {
    Rows(Tables.SelectStatement(query), query.read).Map((rows: seq<T>) => AtMost(rows, query.limit))
  }

  // The database keeps to the limit; this makes it certain.
  function AtMost<T>(rows: seq<T>, limit: Option<nat>): (r: seq<T>)
    ensures limit.Some? ==> |r| <= limit.value
  {
    if limit.Some? && |rows| > limit.value then rows[..limit.value] else rows
  }

  // The first row, if any.
  function First<T>(query: Tables.Query<T>): Plan<Option<T>> {
    All(if query.limit == Some(0) then query else query.Limit(1))
      .Map((rows: seq<T>) => if rows == [] then None else Some(rows[0]))
  }

  // The first row. Stops with Missing when there is none: Find(Notes.Where(Id.Is(id)), "There is no such note.").
  function Find<T>(query: Tables.Query<T>, message: string): Plan<T> {
    First(query).Then((row: Option<T>) => OrStop(row, Missing(message)))
  }

  function OnlyOne<T>(rows: seq<T>): Plan<T> {
    if |rows| == 1 then Done(rows[0]) else Stop(Broken(Db.WrongData(Tables.WrongLength(1, |rows|))))
  }

  // How many rows there are, whatever the limit and the offset: for "page 2 of 7".
  function Count<T>(query: Tables.Query<T>): Plan<nat> {
    Rows(Tables.CountStatement(query), Tables.CountRows().read).Then((counts: seq<nat>) => OnlyOne(counts))
  }

  // Is there any row, whatever the limit and the offset?
  function Exists<T>(query: Tables.Query<T>): Plan<bool> {
    Ask(AskRows(Db.ExistsStatement(query), false), (reply: Returned) => if reply.IsRows? then Done(reply.rows != []) else Wrong(reply))
  }

  // A measure of all rows of the query, whatever the limit and the offset: see Db.Measured.
  function Measured<A, M>(query: Tables.Query<A>, measure: Tables.Measure<M>): Plan<M>
    requires query.groups == []
  {
    Rows(Tables.MeasureStatement(query, measure), measure.read).Then((values: seq<M>) => OnlyOne(values))
  }

  // ---------------------------------------------------------------- changing

  // Runs a statement of your own, and says how many rows it added, changed or deleted.
  function Run(statement: Sql.Statement): Plan<nat> {
    Ask(AskRun(statement), (reply: Returned) => if reply.IsCount? then Done(reply.count) else Wrong(reply))
  }

  function WithDialect<T>(plan: Sql.Dialect -> Plan<T>): Plan<T> {
    Ask(AskDialect, (reply: Returned) => if reply.IsDialect? then plan(reply.dialect) else Wrong(reply))
  }

  // Adds a row, and ends in the row as it is in the table: with its number, when that is generated.
  function Insert<Row>(table: Tables.Table<Row>, row: Row): Plan<Row> {
    var read := table.fields.read;
    var added := WithDialect((dialect: Sql.Dialect) =>
      if !dialect.MySql? then Rows(Tables.InsertStatement(table, row), read, changing := true)
      else Run(Tables.InsertOnly(table, row)).And(
        // Without a key there is no way to find the row again: what was written is what is there.
        if Tables.HasKey(table) then Rows(Tables.SelectStatement(Tables.InsertedRow(table, row)), read) else Done([row])));
    added.Then((rows: seq<Row>) => OnlyOne(rows))
  }

  // Adds many rows, much faster than one by one.
  function InsertAll<Row>(table: Tables.Table<Row>, rows: seq<Row>): Plan<()> { InsertFrom(table, rows, 0) }

  function InsertFrom<Row>(table: Tables.Table<Row>, rows: seq<Row>, i: nat): Plan<()>
    requires i <= |rows|
    decreases |rows| - i
  {
    if i == |rows| then Done(())
    else
      var size := Db.RowsInOneInsert(table);
      var end := if |rows| - i <= size then |rows| else i + size;
      Run(Tables.InsertAllStatement(table, rows[i..end])).Then((_: nat) => InsertFrom(table, rows, end))
  }

  // Replaces the row that has the same key. False if there is none.
  function Update<Row>(table: Tables.Table<Row>, row: Row): Plan<bool> {
    Run(Tables.UpdateStatement(table, row)).Map((count: nat) => count > 0)
  }

  // Adds a row, or replaces the one with the same key: see Db.Save.
  function Save<Row>(table: Tables.Table<Row>, row: Row): Plan<()> {
    if !Tables.HasKey(table) then Stop(Broken(Db.WrongStatement("Save needs a table with a key: " + table.name)))
    else
      WithDialect((dialect: Sql.Dialect) =>
        if !dialect.MySql? then Run(Tables.SaveStatement(table, row)).As(())
        else Run(Tables.UpdateStatement(table, row)).Then((count: nat) =>
          if count > 0 then Done(()) else InsertOrUpdate(table, row)))
  }

  // When somebody else was faster and has added the row in the meantime, it is there to be replaced. If not, the
  // duplicate is in another column. (Only for MySQL: elsewhere no statement can follow one that failed.)
  function InsertOrUpdate<Row>(table: Tables.Table<Row>, row: Row): Plan<()> {
    Ask(AskRun(Tables.InsertExactly(table, row)), (reply: Returned) =>
      if reply.IsCount? then Done(())
      else if reply.Failed? && reply.error.Duplicate? then
        Run(Tables.UpdateStatement(table, row)).Then((count: nat) => if count > 0 then Done(()) else Wrong(reply))
      else Wrong(reply))
  }

  // Changes columns in every row for which `condition` is true. Ends in how many: also without any change to make.
  function Change<Row>(table: Tables.Table<Row>, changes: seq<Tables.Assignment>, condition: Tables.Condition): Plan<nat> {
    if changes == [] then Count(Tables.From(table).Where(condition)) else Run(Tables.ChangeStatement(table, changes, condition))
  }

  // Deletes every row for which `condition` is true. Ends in how many.
  function DeleteWhere<Row>(table: Tables.Table<Row>, condition: Tables.Condition): Plan<nat> {
    Run(Tables.DeleteStatement(table, condition))
  }

  // One page of what a query finds, and how much there is in all: for "page 3 of 7". The first page is 1, and there is always one.
  // The limit of the query itself does not matter. The database counts all rows, and reads those before the page, each time; more than
  // `deepest` it does not have to: the plan stops with NotValid. For a list that can get long, rather use Continued.
  function Paged<T>(query: Tables.Query<T>, page: S.Positive, size: S.Positive, deepest: nat := 100_000): Plan<S.Page<T>> {
    Count(query).Then((total: nat) => PageOf(query, page, size, deepest, total))
  }

  function PageOf<T>(query: Tables.Query<T>, page: S.Positive, size: S.Positive, deepest: nat, total: nat): Plan<S.Page<T>> {
    var before := (page - 1) * size;
    var pages := if total == 0 then 1 else (total + size - 1) / size;
    if before >= total then Done(S.Page([], page, pages, total))
    else if before > deepest then Stop(NotValid("This list can only be read up to page " + Format.Nat(deepest / size + 1) + "."))
    else All(query.Limit(size).Offset(before)).Map((rows: seq<T>) => S.Page(rows, page, pages, total))
  }

  // A part of what a query finds, `size` rows at most, and where to go on: `after` is the `next` of the part before, or None for the
  // first one. However long the list is, each part takes the same time, if there is an index on the columns of the order.
  //
  //   function Newest(after: Option<string>, limit: S.Positive): Plan<S.Part<Note>> {
  //     Continued(Notes.OrderBy(NoteCreated.Descending()), after, limit)
  //   }
  //
  // Any order will do, also none: the key of the table decides between rows that are equal in it. All parts one after the other are the
  // list, each row once: that is proved about the conditions (Plus.Paging.PagesAreTheList), and tested with databases. A row that is added
  // in the meantime may be missing, and one whose place in the order changes may be missing or come twice.
  // The limit and the offset of the query do not matter. For tables with a key, and not for groups.
  function Continued<T>(query: Tables.Query<T>, after: Option<string>, size: S.Positive): Plan<S.Part<T>> {
    match Paging.Decisive(query)
    case None => Stop(Broken(Db.WrongStatement("Continued needs tables with a key, and no groups")))
    case Some(orders) =>
      var everything := Paging.Placing(query, orders).Limit(size + 1).Offset(0);   // one more, to know whether it goes on
      if after.None? then All(everything).Then((rows: seq<(T, Paging.Place)>) => PartOf(rows, size))
      else
        match Paging.ReadPlaceText(after.value, orders, query.optional)
        case None => Stop(NotValid("This is not a place in this list."))
        case Some(place) =>
          var behind := Behind(everything, orders, place, size);
          // PostgreSQL has no U+0000, so it has no such place.
          if exists value <- place :: value.Text? && '\0' in value.s
          then behind.Instead((reason: Reason) => if reason.Broken? && reason.error.NotAccepted? then NotValid("This is not a place in this list.") else reason)
          else behind
  }

  // One or two questions: the second one when the first part of the rest is too short.
  function Behind<T>(everything: Tables.Query<(T, Paging.Place)>, orders: seq<Tables.Order>, place: Paging.Place, size: S.Positive): Plan<S.Part<T>>
    requires Paging.Columns(orders) && |orders| == |place|
  {
    All(everything.Where(Paging.Here(orders, everything.optional, place))).Then((rows: seq<(T, Paging.Place)>) =>
      match Paging.Beyond(orders, everything.optional, place)
      case None => PartOf(rows, size)
      case Some(beyond) =>
        if |rows| > size then PartOf(rows, size)
        else All(everything.Where(beyond).Limit(size + 1 - |rows|)).Then((more: seq<(T, Paging.Place)>) => PartOf(rows + more, size)))
  }

  function PartOf<T>(rows: seq<(T, Paging.Place)>, size: S.Positive): Plan<S.Part<T>> {
    if |rows| <= size then Done(S.Part(WithoutPlaces(rows), None))
    else
      var next := Paging.PlaceText(rows[size - 1].1);
      if |next| > Paging.MaxLength then Stop(Broken(Db.WrongStatement("a list in the order of such long values cannot be Continued")))
      else Done(S.Part(WithoutPlaces(rows[..size]), Some(next)))
  }

  function WithoutPlaces<T>(rows: seq<(T, Paging.Place)>): seq<T> { seq(|rows|, i requires 0 <= i < |rows| => rows[i].0) }

  // Stops with this reason when no row was changed or deleted. With a condition that says how things have to be, nobody comes in
  // between: MustChangeOr(Change(Books, [Lent.To(Some(name))], Id.Is(id).AndAlso(Lent.Is(None))), Taken("It is lent.")).
  function MustChangeOr(plan: Plan<nat>, reason: Reason): Plan<()> {
    plan.Then((count: nat) => Check(count > 0, reason))
  }

  // Stops with Missing when no row was changed or deleted: MustChange(DeleteWhere(Notes, Id.Is(id)), "There is no such note.").
  function MustChange(plan: Plan<nat>, message: string): Plan<()> {
    MustChangeOr(plan, Missing(message))
  }

  // ---------------------------------------------------------------- the world besides the database

  // The time, in milliseconds since 1970.
  function Now(): Plan<int> {
    Ask(AskTime, (reply: Returned) => if reply.IsTime? then Done(reply.unixMilliseconds) else Wrong(reply))
  }

  // Random bytes that nobody can guess: for tokens.
  function RandomBytes(count: nat): Plan<seq<uint8>>
    requires count <= Random.MaxBytes
  {
    Ask(AskRandom(count), (reply: Returned) => if reply.IsRandom? then Done(reply.bytes) else Wrong(reply))
  }

  // Something to tell others once the plan has succeeded and its changes are kept, and only then.
  function Tell(topic: string, message: string): Plan<()> {
    Ask(AskToTell(topic, message), (_: Returned) => Done(()))
  }

  // ---------------------------------------------------------------- performing

  datatype News = News(topic: string, message: string)

  // Runs the plan in a transaction: its changes are kept when it ends in a value, and forgotten when it stops. Starts
  // again after a Conflict, `attempts` times in all and not after Db.LongestTrying, each time after a pause: see Db.PauseAfter.
  // What the plan would Tell is for PerformWith; nobody is told here.
  method Perform<T>(db: Db.Database, plan: Plan<T>, attempts: nat := Db.Attempts) returns (r: Result<T, Reason>)
    decreases *
  {
    var news;
    r, news := PerformWith(Some(db), plan, false, attempts);
  }

  // The same for a plan that only reads: without a transaction, so it is in nobody's way. If the plan turns out to change
  // something, it starts again as Perform.
  method Look<T>(db: Db.Database, plan: Plan<T>, attempts: nat := Db.Attempts) returns (r: Result<T, Reason>)
    decreases *
  {
    var news;
    r, news := PerformWith(Some(db), plan, true, attempts);
  }

  // Both, with what the plan wants told, which is nothing when it stopped. For a program that may have no database: a plan
  // that asks for one stops with Closed. With `keeping := false` it only shows what would come out: every change is taken back, and
  // there is no news.
  method PerformWith<T>(db: Option<Db.Database>, plan: Plan<T>, looking: bool, attempts: nat := Db.Attempts, keeping: bool := true)
    returns (r: Result<T, Reason>, news: seq<News>)
    ensures r.Failure? ==> news == []
    decreases *
  {
    var first := Clock.MonotonicNanoseconds();
    var isLooking, left, pause := looking, attempts, Db.FirstPause;
    while true
      decreases *
    {
      var ending;
      var started := Clock.MonotonicNanoseconds();
      r, news, ending := Once(db, plan, isLooking, keeping);
      if ending.HasToChange? {
        isLooking := false;
      } else if ending.ThatWasIt? || left <= 1 {
        return;
      } else {
        var late := Db.IsLate(first);
        if late { return; }
        pause := Db.PauseAfter(started, pause);
        left := left - 1;
      }
    }
  }

  datatype Ending = ThatWasIt | GotInTheWay | HasToChange

  method Once<T>(db: Option<Db.Database>, plan: Plan<T>, isLooking: bool, keeping: bool)
    returns (r: Result<T, Reason>, news: seq<News>, ending: Ending)
    ensures r.Failure? ==> news == []
    ensures ending.HasToChange? ==> isLooking
    ensures !ending.ThatWasIt? ==> r.Failure?
    decreases *
  {
    // What comes before the first statement keeps nobody waiting.
    var here := Walk(db, None, At(plan), isLooking);
    if here.plan.state.Asking? && here.ending.ThatWasIt? && db.Some? {
      if isLooking {
        here := Walk(db, Some(db.value), here, true);
      } else {
        var attempt := new Attempt(db.value, here, keeping);
        var kept := db.value.Perform(attempt);
        here := match kept
          case Success(_) => if attempt.reached.At? then attempt.reached else here
          // When it could not even start, the plan has its say, as with any other statement that fails: see Instead.
          case Failure(error) =>
            var next := if attempt.reached.Nowhere? then here.plan.next(Failed(error)) else Stop(Broken(error));
            At(if next.state.Stopped? then next else Stop(Broken(error)), [], if error.Conflict? then GotInTheWay else ThatWasIt);
      }
    }
    ending := if here.ending.HasToChange? && !isLooking then ThatWasIt else here.ending;   // it is that already
    r := match here.plan.state
      case Ended(value) => if ending.ThatWasIt? then Success(value) else Failure(Broken(Db.Closed))
      case Stopped(reason) => Failure(reason)
      case Asking(_) => Failure(Broken(Db.Closed));   // it starts again
    news := if r.Success? && keeping then here.news else [];
  }

  // How far a plan has come, and what it wanted told on the way. `ending`: ThatWasIt, unless it has to start again.
  // (`Nowhere` is also what Dafny 4.11 needs for C#: it cannot make a default value of a type that always has a Plan<T>.)
  datatype Place<T> = Nowhere | At(plan: Plan<T>, news: seq<News> := [], ending: Ending := ThatWasIt)

  // The part of a plan that is in a transaction, from `start` on.
  class Attempt<T> extends Db.Job {
    const db: Db.Database
    const keeping: bool
    const start: Place<T>
    var reached: Place<T>   // by Do, the last time

    constructor (db: Db.Database, start: Place<T>, keeping: bool)
      ensures fresh(this)
    {
      this.db, this.start, this.keeping, reached := db, start, keeping, Nowhere;
    }

    method Do(transaction: Db.Transaction) returns (keep: bool)
      modifies this
      decreases *
    {
      reached := Nowhere;   // of an earlier time, whose changes are gone
      if start.Nowhere? { return false; }
      var end := Walk(Some(db), Some(transaction), start, false);
      reached := end;
      return keeping && end.ending.ThatWasIt? && end.plan.state.Ended?;
    }
  }

  // Goes on from there to the end of the plan, or to where it has to start again. Without a session, only to the first question for it.
  method Walk<T>(db: Option<Db.Database>, session: Option<Db.Session>, start: Place<T>, isLooking: bool) returns (end: Place<T>)
    requires start.At?
    ensures end.At?
    ensures end.ending.HasToChange? ==> isLooking
    decreases *
  {
    var plan, news := start.plan, start.news;
    while plan.state.Asking?
      decreases *
    {
      var reply := IsNothing;
      var question := plan.state.question;
      match question {
        case AskDialect => reply := if db.Some? then IsDialect(db.value.Dialect()) else Failed(Db.Closed);
        case AskTime =>
          var now := Clock.Now();
          reply := IsTime(now.unixMilliseconds);
        case AskRandom(count) =>
          if count <= Random.MaxBytes {
            var bytes := Random.Bytes(count);
            reply := IsRandom(bytes);
          } else {
            reply := Failed(Db.Other("too many random bytes"));
          }
        case AskToTell(topic, message) => news := news + [News(topic, message)];
        case AskNothing =>
        case AskRows(_, _) | AskRun(_) =>
          if db.None? {
            reply := Failed(Db.Closed);
          } else if isLooking && question.Changes() {
            return At(plan, news, HasToChange);
          } else if session.None? {
            return At(plan, news);
          } else {
            reply := Execute(session.value, question);
            if reply.Failed? && reply.error.Conflict? { return At(Stop(Broken(reply.error)), news, GotInTheWay); }
          }
      }
      plan := plan.next(reply);
    }
    return At(plan, news);
  }

  method Execute(session: Db.Session, question: Question) returns (reply: Returned) {
    match question
    case AskRows(statement, _) =>
      var rows := session.Rows(statement);
      return if rows.Success? then IsRows(rows.value) else Failed(rows.error);
    case AskRun(statement) =>
      var count := session.Run(statement);
      return if count.Success? then IsCount(count.value) else Failed(count.error);
    case _ => return IsNothing;
  }

  // ---------------------------------------------------------------- proofs about plans

  // Whatever the database replies: everything that the plan asks follows this rule.
  greatest predicate AsksOnly<T(!new)>(plan: Plan<T>, rule: Question -> bool) {
    plan.state.Asking? ==> rule(plan.state.question) && forall reply: Returned :: AsksOnly(plan.next(reply), rule)
  }

  // The plan never changes the database.
  ghost predicate OnlyReads<T(!new)>(plan: Plan<T>) { AsksOnly(plan, ChangesNothing) }

  // Plans that follow a rule, one after the other, follow it too.
  greatest lemma AsksOnlyThen<T(!new), U(!new)>(plan: Plan<T>, after: T -> Plan<U>, rule: Question -> bool)
    requires AsksOnly(plan, rule) && forall x: T :: AsksOnly(after(x), rule)
    ensures AsksOnly(plan.Then(after), rule)
  {
    if plan.state.Asking? {
      forall reply: Returned ensures AsksOnly#[_k - 1](plan.next(reply).Then(after), rule) {
        AsksOnlyThen#[_k - 1](plan.next(reply), after, rule);
      }
    }
  }

  greatest lemma AsksOnlyMap<T(!new), U(!new)>(plan: Plan<T>, make: T -> U, rule: Question -> bool)
    requires AsksOnly(plan, rule)
    ensures AsksOnly(plan.Map(make), rule)
  {
    if plan.state.Asking? {
      forall reply: Returned ensures AsksOnly#[_k - 1](plan.next(reply).Map(make), rule) {
        AsksOnlyMap#[_k - 1](plan.next(reply), make, rule);
      }
    }
  }

  greatest lemma AsksOnlyInstead<T(!new)>(plan: Plan<T>, change: Reason -> Reason, rule: Question -> bool)
    requires AsksOnly(plan, rule)
    ensures AsksOnly(plan.Instead(change), rule)
  {
    if plan.state.Asking? {
      forall reply: Returned ensures AsksOnly#[_k - 1](plan.next(reply).Instead(change), rule) {
        AsksOnlyInstead#[_k - 1](plan.next(reply), change, rule);
      }
    }
  }

  lemma AsksOnlyPair<A(!new), B(!new)>(a: Plan<A>, b: Plan<B>, rule: Question -> bool)
    requires AsksOnly(a, rule) && AsksOnly(b, rule)
    ensures AsksOnly(Pair(a, b), rule)
  {
    var after := (x: A) => b.Map((y: B) => (x, y));
    forall x: A ensures AsksOnly(after(x), rule) { AsksOnlyMap(b, (y: B) => (x, y), rule); }
    AsksOnlyThen(a, after, rule);
  }

  // Queries change nothing. For plans made of them, use the lemmas above with ChangesNothing.
  const ChangesNothing: Question -> bool := (question: Question) => !question.Changes()

  lemma RowsOnlyReads<T(!new)>(statement: Sql.Statement, read: seq<Sql.Value> -> Result<T, Tables.ReadError>)
    ensures OnlyReads(Rows(statement, read))
  {}

  lemma AllOnlyReads<T(!new)>(query: Tables.Query<T>)
    ensures OnlyReads(All(query))
  {
    RowsOnlyReads(Tables.SelectStatement(query), query.read);
    AsksOnlyMap(Rows(Tables.SelectStatement(query), query.read), (rows: seq<T>) => AtMost(rows, query.limit), ChangesNothing);
  }

  lemma FirstOnlyReads<T(!new)>(query: Tables.Query<T>)
    ensures OnlyReads(First(query))
  {
    var some := if query.limit == Some(0) then query else query.Limit(1);
    AllOnlyReads(some);
    AsksOnlyMap(All(some), (rows: seq<T>) => if rows == [] then None else Some(rows[0]), ChangesNothing);
  }

  lemma FindOnlyReads<T(!new)>(query: Tables.Query<T>, message: string)
    ensures OnlyReads(Find(query, message))
  {
    FirstOnlyReads(query);
    AsksOnlyThen(First(query), (row: Option<T>) => OrStop(row, Missing(message)), ChangesNothing);
  }

  lemma CountOnlyReads<T(!new)>(query: Tables.Query<T>)
    ensures OnlyReads(Count(query))
  {
    var rows := Rows(Tables.CountStatement(query), Tables.CountRows().read);
    RowsOnlyReads(Tables.CountStatement(query), Tables.CountRows().read);
    AsksOnlyThen(rows, (counts: seq<nat>) => OnlyOne(counts), ChangesNothing);
  }

  lemma PagedOnlyReads<T(!new)>(query: Tables.Query<T>, page: S.Positive, size: S.Positive, deepest: nat := 100_000)
    ensures OnlyReads(Paged(query, page, size, deepest))
  {
    CountOnlyReads(query);
    forall total: nat ensures AsksOnly(PageOf(query, page, size, deepest, total), ChangesNothing) {
      var before := (page - 1) * size;
      var pages := if total == 0 then 1 else (total + size - 1) / size;
      AllOnlyReads(query.Limit(size).Offset(before));
      AsksOnlyMap(All(query.Limit(size).Offset(before)), (rows: seq<T>) => S.Page(rows, page, pages, total), ChangesNothing);
    }
    AsksOnlyThen(Count(query), (total: nat) => PageOf(query, page, size, deepest, total), ChangesNothing);
  }

  lemma ContinuedOnlyReads<T(!new)>(query: Tables.Query<T>, after: Option<string>, size: S.Positive)
    ensures OnlyReads(Continued(query, after, size))
  {
    var orders := Paging.Decisive(query);
    if orders.None? { return; }
    var everything := Paging.Placing(query, orders.value).Limit(size + 1).Offset(0);
    var end := (rows: seq<(T, Paging.Place)>) => PartOf(rows, size);
    if after.None? {
      AllOnlyReads(everything);
      AsksOnlyThen(All(everything), end, ChangesNothing);
      return;
    }
    var read := Paging.ReadPlaceText(after.value, orders.value, query.optional);
    if read.None? { return; }
    var behind := Behind(everything, orders.value, read.value, size);
    BehindOnlyReads(everything, orders.value, read.value, size);
    AsksOnlyInstead(behind, (reason: Reason) => if reason.Broken? && reason.error.NotAccepted? then NotValid("This is not a place in this list.") else reason, ChangesNothing);
  }

  lemma BehindOnlyReads<T(!new)>(everything: Tables.Query<(T, Paging.Place)>, orders: seq<Tables.Order>, place: Paging.Place, size: S.Positive)
    requires Paging.Columns(orders) && |orders| == |place|
    ensures OnlyReads(Behind(everything, orders, place, size))
  {
    var here := everything.Where(Paging.Here(orders, everything.optional, place));
    var there := Paging.Beyond(orders, everything.optional, place);
    var rest := (rows: seq<(T, Paging.Place)>) =>
      match there
      case None => PartOf(rows, size)
      case Some(beyond) =>
        if |rows| > size then PartOf(rows, size)
        else All(everything.Where(beyond).Limit(size + 1 - |rows|)).Then((more: seq<(T, Paging.Place)>) => PartOf(rows + more, size));
    forall rows: seq<(T, Paging.Place)> ensures AsksOnly(rest(rows), ChangesNothing) {
      if there.Some? && |rows| <= size {
        var some := everything.Where(there.value).Limit(size + 1 - |rows|);
        AllOnlyReads(some);
        AsksOnlyThen(All(some), (more: seq<(T, Paging.Place)>) => PartOf(rows + more, size), ChangesNothing);
      }
    }
    AllOnlyReads(here);
    AsksOnlyThen(All(here), rest, ChangesNothing);
  }

  lemma ExistsOnlyReads<T>(query: Tables.Query<T>)
    ensures OnlyReads(Exists(query))
  {}
}
