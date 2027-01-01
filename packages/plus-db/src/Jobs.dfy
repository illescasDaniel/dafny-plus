// Plus.Jobs: work for later, in a table of the database: mails, reports, calls of slow services. A job is added by a plan, together with everything else that the plan
// does: both are there or neither. A job that fails is done again later, also when the whole program ended in the middle of it.
//
//   datatype Work = Welcome(user: nat) | Report(month: int)
//   const Later := Jobs.Queue("jobs", WorkSchema())
//
//   function SignUp(name: string): Plan<User> { Insert(Users, ...).Then((user: User) => Later.Add(Welcome(user.id)).As(user)) }
//
//   class Doing extends Jobs.Doer<Work> {
//     method Do(work: Work) returns (r: Result<(), string>) { match work { case Welcome(user) => ... case Report(month) => ... } }
//   }
//   var workers :- Jobs.Start(db, Later, new Doing(), [Jobs.Repeat("monthly", "0 8 1 * *", Report(0), "Europe/Madrid")]);
module Plus.Jobs {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plans
  import opened Tables
  import Clock
  import Cron
  import Db
  import Format
  import Log
  import Random
  import Sql
  import Retry
  import S = Schema
  import Text
  import Zone
  import Zones

  // ---------------------------------------------------------------- the table

  // One job. It is there until it is done.
  datatype Row = Row(
    id: nat,
    // When it is to be done, in milliseconds since 1970. While somebody does it, when others may think that whoever does it is gone. None: it was given up.
    due: Option<int>,
    // No two jobs have the same one.
    key: Option<string>,
    // For jobs that come again and again: the schedule and the zone.
    every: string,
    // How often it was begun since it was added or done.
    tries: nat,
    // Who took it the last time: a new random text each time.
    holder: string,
    job: string,
    // What was wrong the last time.
    problem: string)

  // A table with jobs that are all values of one datatype.
  datatype Queue<!T> = Queue(
    name: string,
    schema: S.Schema<T>,
    // How often a job is begun before it is given up.
    tries: nat := 10,
    // How long after a program has gone without a word others begin its jobs again. As long as it runs it says so three times in this time, so a job can take as long as it wants.
    leaseMilliseconds: nat := 60_000,
    // The first pause after a failure. Each is twice the one before, up to an hour.
    pauseMilliseconds: nat := 10_000)
  {
    function Id(): Column<nat> { Col(name, "id", Nats()).Generated() }
    function Due(): Column<Option<int>> { Col(name, "due", Nullable(Ints())) }
    function Key(): Column<Option<string>> { Col(name, "key", Nullable(Texts())).Unique() }
    function Every(): Column<string> { Col(name, "every", Texts()) }
    function Tries(): Column<nat> { Col(name, "tries", Nats()) }
    function Holder(): Column<string> { Col(name, "holder", Texts()) }
    function Job(): Column<string> { Col(name, "job", Texts()) }
    function Problem(): Column<string> { Col(name, "problem", Texts()) }

    function Table(): Table<Row> {
      Table8(name,
        Id().From((r: Row) => r.id), Due().From((r: Row) => r.due), Key().From((r: Row) => r.key), Every().From((r: Row) => r.every),
        Tries().From((r: Row) => r.tries), Holder().From((r: Row) => r.holder), Job().From((r: Row) => r.job), Problem().From((r: Row) => r.problem),
        make := (id, due, key, every, tries, holder, job, problem) => Row(id, due, key, every, tries, holder, job, problem))
    }

    // For Db.Migrate.
    function Migration(): Db.Migration {
      Db.Migration("jobs: " + name, [CreateStatement(Table()), IndexStatement(name + "_by_due", name, [Due().About()])])
    }

    // -------------------------------------------------------------- for plans

    // A job for as soon as possible, or for later. Ends in its number.
    function Add(job: T, at: Option<int> := None): Plan<nat> {
      Now().Then((now: int) => Insert(Table(), New(job, at.GetOr(now), None)).Map((row: Row) => row.id))
    }

    // The same, unless there is a job with this key that is not done yet: "reminder of invoice 7". False if there was one. When two plans add the same key at the
    // same moment, one of them fails with Duplicate.
    function AddOnce(key: string, job: T, at: Option<int> := None): Plan<bool> {
      Exists(From(Table()).Where(Key().Is(Some(key)))).Then((there: bool) =>
      if there then Done(false) else Now().Then((now: int) => Insert(Table(), New(job, at.GetOr(now), Some(key))).As(true)))
    }

    function New(job: T, at: int, key: Option<string>): Row { Row(0, Some(at), key, "", 0, "", S.ToText(schema, job), "") }

    // Takes back a job, whether it was begun or not. False if there is none.
    function Remove(id: nat): Plan<bool> { DeleteWhere(Table(), Id().Is(id)).Map((n: nat) => n > 0) }
    function RemoveKey(key: string): Plan<bool> { DeleteWhere(Table(), Key().Is(Some(key))).Map((n: nat) => n > 0) }

    // How many are not done yet, without those that were given up.
    function Waiting(): Plan<nat> { Count(From(Table()).Where(Due().IsNot(None))) }

    // The jobs that were given up, each with what was wrong.
    function GivenUp(most: nat := 100): Plan<seq<Row>> { All(From(Table()).Where(Due().Is(None)).OrderBy(Id().Ascending()).Limit(most)) }

    // Begins again with one that was given up.
    function TryAgain(id: nat): Plan<bool> {
      Now().Then((now: int) => Change(Table(), [Due().To(Some(now)), Tries().To(0)], Id().Is(id).AndAlso(Due().Is(None))).Map((n: nat) => n > 0))
    }
  }

  // ---------------------------------------------------------------- doing

  // Does the jobs, several at the same time, on different threads. It may be asked to do the same job again: when it failed, and when the program ended before it could say that the
  // job was done. So it should not matter if something is done twice.
  //
  // As with a Handler, Do has no `modifies` clause, so it cannot change an object that others see. For state that jobs share, use the database or Plus.Shared.
  trait {:termination false} Doer<T> {
    method Do(job: T) returns (r: Result<(), string>)
      decreases *
  }

  // A job for each time of a schedule of Plus.Cron, by the clocks of a zone. The name is its key. When the program did not run at that time, it is done once when it runs again.
  datatype Repeat<T> = Repeat(name: string, schedule: string, job: T, zone: string := "UTC") {
    function Every(): string { schedule + " " + zone }
  }

  datatype Timer = Timer(every: string, schedule: Cron.Schedule, zone: Zone.Zone)

  // Puts these repeated jobs into the table. Those of other programs, and of other versions of this one, stay: RemoveKey takes one away.
  method SetUp<T>(db: Db.Database, queue: Queue<T>, repeats: seq<Repeat<T>>) returns (r: Result<seq<Timer>, string>)
    decreases *
  {
    var timers: seq<Timer> := [];
    var rows: seq<Row> := [];
    var now := Clock.UnixMilliseconds();
    for i := 0 to |repeats| {
      var one := repeats[i];
      var schedule :- Cron.Parse(one.schedule).MapFailure((e: string) => one.name + ": " + e);
      var loaded := Zones.Load(one.zone);
      var zone :- loaded.MapFailure((e: string) => one.name + ": " + e);
      if exists row <- rows :: row.key == Some(one.name) { return Failure(one.name + ": there are two with this name"); }
      timers := timers + [Timer(one.Every(), schedule, zone)];
      rows := rows + [Row(0, Cron.Next(schedule, now, zone), Some(one.name), one.Every(), 0, "", S.ToText(queue.schema, one.job), "")];
    }
    var kept := Perform(db, Keep(queue, rows));
    // When two programs begin at the same moment, one of them finds what the other has just added.
    if kept.Failure? && kept.error.Broken? && kept.error.error.Duplicate? { kept := Perform(db, Keep(queue, rows)); }
    if kept.Failure? { return Failure(MessageOf(kept.error)); }
    return Success(timers);
  }

  function Keep<T>(queue: Queue<T>, rows: seq<Row>): Plan<()> { ForEach(rows, (row: Row) => KeepOne(queue, row)).As(()) }

  // One with the same schedule keeps its time: it may be due since the program ended.
  function KeepOne<T>(queue: Queue<T>, row: Row): Plan<()> {
    Change(queue.Table(), [queue.Job().To(row.job)], queue.Key().Is(row.key).AndAlso(queue.Every().Is(row.every))).Then((n: nat) =>
    if n > 0 then Done(())
    else DeleteWhere(queue.Table(), queue.Key().Is(row.key).AndAlso(queue.Every().IsNot(""))).Then((_: nat) => Insert(queue.Table(), row).As(())))
  }

  // ---------------------------------------------------------------- how a job goes on

  datatype Outcome =
    | Did
    | Went(problem: string)
    // The program ends before its turn came.
    | NotBegun

  function Taken(row: Row, holder: string, until: int): Row { row.(due := Some(until), tries := row.tries + 1, holder := holder) }

  // What becomes of a job that was taken: nothing if it is done, and otherwise the row, for the next time. `next` is that of its schedule.
  function After<T>(queue: Queue<T>, taken: Row, outcome: Outcome, now: int, next: Option<int>): (r: Option<Row>)
    // It is only gone when it was done, and it stays the same job.
    ensures r.None? <==> (outcome.Did? && taken.every == "")
    ensures r.Some? ==> r.value.(due := None, tries := 0, problem := "") == taken.(due := None, tries := 0, problem := "")
  {
    match outcome
    case Did => if taken.every == "" then None else Some(taken.(due := next, tries := 0, problem := ""))
    case NotBegun => Some(taken.(due := Some(now), tries := if taken.tries == 0 then 0 else taken.tries - 1))
    case Went(problem) =>
      // It may repeat what a stranger sent, and PostgreSQL has no texts with U+0000: it would not write this down, nor what comes with it.
      var problem := Text.Replace(problem, "\0", "\U{FFFD}");
      var problem := if |problem| > 2000 then problem[..2000] + "..." else problem;
      if taken.tries < queue.tries then
        Some(taken.(due := Some(now + Retry.Pause(if taken.tries == 0 then 0 else taken.tries - 1, queue.pauseMilliseconds, 3_600_000)), problem := problem))
      else if taken.every == "" then Some(taken.(due := None, problem := problem))
      else Some(taken.(due := next, tries := 0, problem := problem))
  }

  // Takes up to `most` jobs that are due, those that were due first, in no order. One statement, so no two get the same job; those that somebody else is just taking are left out. `every` are the
  // schedules that this program knows.
  method Take<T>(db: Db.Database, queue: Queue<T>, every: seq<string>, most: nat) returns (r: Result<seq<Row>, Db.Error>) {
    if most == 0 { return Success([]); }
    var now := Clock.UnixMilliseconds();
    var holder := Random.Uuid();
    var free := queue.Due().AtMost(Some(now)).AndAlso(queue.Every().OneOf([""] + every));
    var changes := [queue.Due().To(Some(now + queue.leaseMilliseconds)), queue.Tries().Increase(1), queue.Holder().To(holder)];
    if db.Dialect().MySql? {
      var _ :- db.Run(ChangeStatement(queue.Table(), changes, free) + Sql.Raw(" ORDER BY due, id LIMIT ") + Sql.Arg(Sql.Int(most)));
      r := Db.All(db, From(queue.Table()).Where(queue.Due().Is(Some(now + queue.leaseMilliseconds)).AndAlso(queue.Holder().Is(holder))));
    } else {
      // In the order of the index, which is another one in PostgreSQL; there are no rows without a time among these.
      var order := if db.Dialect().Postgres? then queue.Due().Ascending().EmptyLast() else queue.Due().Ascending();
      var first := SelectStatement(Only(From(queue.Table()).Where(free).OrderBy(order).OrderBy(queue.Id().Ascending()).Limit(most), queue.Id()));
      var chosen := Condition.Where([Sql.Name("id"), Sql.CodeFor(" IN (", " = ANY(ARRAY(", " IN (")] + first + [Sql.CodeFor(")", " FOR UPDATE SKIP LOCKED))", ")")]);
      var rows :- db.Rows(ChangeStatement(queue.Table(), changes, chosen) + Returning(queue.Table()));
      r := Db.ReadRows(rows, queue.Table().fields.read);
    }
  }

  // They are still being done: nobody else may have them for another lease. Those that somebody else has by now stay theirs.
  method Renew<T>(db: Db.Database, queue: Queue<T>, held: seq<Row>) returns (r: Result<nat, Db.Error>) {
    if held == [] { return Success(0); }
    var now := Clock.UnixMilliseconds();
    var ids, holders := seq(|held|, i requires 0 <= i < |held| => held[i].id), Holders(held, 0, []);
    r := db.Run(ChangeStatement(queue.Table(), [queue.Due().To(Some(now + queue.leaseMilliseconds))], queue.Id().OneOf(ids).AndAlso(queue.Holder().OneOf(holders))));
  }

  function {:tailrecursion} Holders(rows: seq<Row>, i: nat, done: seq<string>): seq<string>
    requires i <= |rows|
    decreases |rows| - i
  { if i == |rows| then done else Holders(rows, i + 1, if rows[i].holder in done then done else done + [rows[i].holder]) }

  // Writes down what became of jobs, all of one holder. How many of them there were: fewer when somebody else has one by now, because this program could not say for so long that it is there. Nothing changes in
  // those: see SettledByWhoHasIt. What the database refuses of one job stops no other one; it is in the log.
  method Settle<T>(db: Db.Database, queue: Queue<T>, holder: string, done: seq<(Row, Outcome)>, timers: seq<Timer>, log: Log.Log := Log.Log(shape := Log.Silent))
    returns (r: Result<nat, Db.Error>)
  {
    var now := Clock.UnixMilliseconds();
    var gone: seq<nat> := [];
    var settled: nat := 0;
    for i := 0 to |done|
    {
      var row := done[i].0;
      var timer := TimerOf(timers, row.every, 0);
      var after := After(queue, row, done[i].1, now, if timer.Some? then Cron.Next(timer.value.schedule, now, timer.value.zone) else None);
      match after
      case None => gone := gone + [row.id];
      case Some(new_) =>
        var n :- Write(db, queue, holder, new_, log);
        settled := settled + n;
    }
    if gone != [] {
      var all := db.Run(DeleteStatement(queue.Table(), StillWith(queue, holder).AndAlso(queue.Id().OneOf(gone))));
      if all.Success? { return Success(settled + all.value); }
      if !IsRefusal(all.error) { return Failure(all.error); }
      // Perhaps a row of another table refers to one of them. The others go.
      for i := 0 to |gone| {
        var one := db.Run(DeleteStatement(queue.Table(), StillWith(queue, holder).AndAlso(queue.Id().Is(gone[i]))));
        if one.Failure? {
          if !IsRefusal(one.error) { return Failure(one.error); }
          var words := Db.Describe(one.error);
          log.Error("a job was done, but the database keeps its row", [Log.Number("job", gone[i]), Log.Text("problem", words)]);
          // Among those that were given up, so that nobody does it again.
          one := Write(db, queue, holder, Row(gone[i], None, None, "", 0, "", "", "it was done, but the database keeps its row: " + Plain(words)), log);
          if one.Failure? { return one; }
        }
        settled := settled + one.value;
      }
    }
    return Success(settled);
  }

  // Writes down when a job is to be done again, if ever, and what was wrong. Nobody has it any more then.
  method Write<T>(db: Db.Database, queue: Queue<T>, holder: string, row: Row, log: Log.Log) returns (r: Result<nat, Db.Error>) {
    r := db.Run(WriteStatement(queue, holder, row));
    if r.Failure? && IsRefusal(r.error) && row.problem != "" { r := db.Run(WriteStatement(queue, holder, row.(problem := Plain(row.problem)))); }
    if r.Failure? && IsRefusal(r.error) {
      // It would refuse it the next time too, and all others would wait behind it. Somebody begins with this job again when its time is over, but not more often than `tries`.
      log.Error("the database does not take what became of a job", [Log.Number("job", row.id), Log.Text("problem", Db.Describe(r.error))]);
      r := Success(1);
    }
  }

  function WriteStatement<T>(queue: Queue<T>, holder: string, row: Row): Sql.Statement {
    ChangeStatement(queue.Table(), [queue.Due().To(row.due), queue.Holder().To(""), queue.Tries().To(row.tries), queue.Problem().To(row.problem)],
                    StillWith(queue, holder).AndAlso(queue.Id().Is(row.id)))
  }

  // The database says no to what the statement holds, and would say so again. Everything else, such as a server that is away or a full disk, is over at some time.
  predicate IsRefusal(error: Db.Error) { error.NotAccepted? || error.BrokenReference? || error.OutOfRange? || error.Duplicate? }

  // A text that every database takes.
  function Plain(text: string): (r: string)
    ensures |r| <= 300 && forall c <- r :: ' ' <= c <= '~'
  { seq(if |text| < 300 then |text| else 300, i requires 0 <= i < |text| => if ' ' <= text[i] <= '~' then text[i] else '?') }

  function StillWith<T>(queue: Queue<T>, holder: string): Condition { queue.Holder().Is(holder) }

  // Does everything that is due now, one after the other, and ends: for tests, and for programs that something else starts now and then. How many times something was done.
  // While it does a job it says nothing, so others wait an hour before they take it for lost.
  method DoDue<T>(db: Db.Database, queue: Queue<T>, doer: Doer<T>, repeats: seq<Repeat<T>> := [], log: Log.Log := Log.Log()) returns (r: Result<nat, string>)
    decreases *
  {
    var timers :- SetUp(db, queue, repeats);
    var worker := new Worker<T>(db, queue.(leaseMilliseconds := if queue.leaseMilliseconds > 3_600_000 then queue.leaseMilliseconds else 3_600_000), doer, timers, log);
    var done: seq<(Row, Outcome)> := [];
    var count := 0;
    while true
      decreases *
    {
      var next := worker.Exchange(done, [], 1);
      if next.Failure? { return Failure(Db.Describe(next.error)); }
      if next.value == [] { return Success(count); }
      var outcome := worker.Do(next.value[0]);
      done := [(next.value[0], outcome)];
      count := count + 1;
    }
  }

  // Does the jobs beside the rest of the program, `count` at the same time, until Stop. One more thread takes them from the database, looks for more every `pollMilliseconds` when there
  // are none, and writes down what became of them. What goes wrong is in the log, and the program goes on.
  method Start<T>(db: Db.Database, queue: Queue<T>, doer: Doer<T>, repeats: seq<Repeat<T>> := [], count: nat := 1, pollMilliseconds: nat := 1000, log: Log.Log := Log.Log())
    returns (r: Result<Workers, string>)
    requires 0 < count && 1000 <= queue.leaseMilliseconds
    decreases *
  {
    var timers :- SetUp(db, queue, repeats);
    var worker := new Worker<T>(db, queue, doer, timers, log);
    r := Begin(worker, count, pollMilliseconds, queue.leaseMilliseconds / 3);
  }

  // The threads that Start began.
  class {:extern "Workers"} Workers {
    // Begins no more jobs, and waits for those that were begun, at most so long. False if some are still not done: they will be done again if the program ends now.
    method {:extern "Stop"} Stop(milliseconds: nat := 30_000) returns (areDone: bool)
  }

  // ---------------------------------------------------------------- what is proved

  // What a row was, one after the other. Take writes a name that was not there before, Settle takes it away, and everything else leaves it.
  ghost predicate IsHistory(rows: seq<Row>) {
    forall i | 0 < i < |rows| :: rows[i].holder == rows[i - 1].holder || rows[i].holder == "" || IsNew(rows, i)
  }

  ghost predicate IsNew(rows: seq<Row>, i: nat)
    requires i < |rows|
  { forall j | 0 <= j < i :: rows[j].holder != rows[i].holder }

  // Whoever took a job does not find it any more after somebody else took it, or after it was settled. So nothing that was written since gets lost, and settling twice changes nothing.
  // That the SQL of Take and Settle makes such a history is not proved.
  lemma SettledByWhoHasIt(rows: seq<Row>, mine: nat, other: nat, now: nat)
    requires IsHistory(rows) && mine < other <= now < |rows| && rows[mine].holder != ""
    requires rows[other].holder != rows[other - 1].holder
    ensures rows[now].holder != rows[mine].holder
    decreases now
  {
    if other < now { SettledByWhoHasIt(rows, mine, other, now - 1); }
  }

  // ---------------------------------------------------------------- how

  // What the threads do: one of them Exchange, the others Do.
  trait {:termination false} Side {
    // Writes down what was done, keeps what is `held`, and takes up to `most` jobs.
    method Exchange(done: seq<(Row, Outcome)>, held: seq<Row>, most: nat) returns (r: Result<seq<Row>, Db.Error>)
      modifies this

    method Do(row: Row) returns (outcome: Outcome)
      decreases *
  }

  class Worker<T> extends Side {
    const db: Db.Database
    // An Option, because of a mistake in Dafny 4.11: its C# for a field that is a Queue<T> does not compile.
    const queue: Option<Queue<T>>
    const doer: Doer<T>
    const timers: seq<Timer>
    const log: Log.Log
    // The last Exchange failed, perhaps in the middle, so some may be settled already.
    var isAgain: bool

    constructor (db: Db.Database, queue: Queue<T>, doer: Doer<T>, timers: seq<Timer>, log: Log.Log) {
      this.db, this.queue, this.doer, this.timers, this.log := db, Some(queue), doer, timers, log.With([Log.Text("queue", queue.name)]);
      isAgain := false;
    }

    method Exchange(done: seq<(Row, Outcome)>, held: seq<Row>, most: nat) returns (r: Result<seq<Row>, Db.Error>)
      modifies this
    {
      if queue.None? { return Success([]); }
      // Writing the same down twice changes nothing the second time, so all of it can be done again.
      r := ExchangeOnce(done, held, most, !isAgain);
      for attempt := 0 to 8 {
        if r.Success? || !r.error.Conflict? { break; }
        Retry.Wait(attempt, 5, 500);
        r := ExchangeOnce(done, held, most, false);
      }
      isAgain := r.Failure?;
      if r.Failure? { log.Error("no jobs from the database", [Log.Text("problem", Db.Describe(r.error))]); }
    }

    method ExchangeOnce(done: seq<(Row, Outcome)>, held: seq<Row>, most: nat, isFirst: bool) returns (r: Result<seq<Row>, Db.Error>)
      requires queue.Some?
    {
      var left := done;
      while left != []
        decreases |left|
      {
        var holder := left[0].0.holder;
        var some, others := WithHolder(left, holder);
        var settled :- Settle(db, queue.value, holder, some, timers, log);
        if settled < |some| && isFirst { log.Warning("the database was out of reach for so long that somebody else may have done a job too"); }
        left := others;
      }
      var _ :- Renew(db, queue.value, held);
      r := Take(db, queue.value, seq(|timers|, i requires 0 <= i < |timers| => timers[i].every), most);
    }

    method Do(row: Row) returns (outcome: Outcome)
      decreases *
    {
      if queue.None? { return NotBegun; }
      if row.tries > queue.value.tries {
        outcome := Went("it was begun " + Format.Nat(queue.value.tries) + " times, and the program ended in the middle of it");
      } else {
        match S.OfText(queue.value.schema, row.job)
        case Failure(error) => outcome := Went("this version of the program cannot read the job: " + S.DescribeReadError(error));
        case Success(job) =>
          var result := Try(doer, job);
          outcome := if result.Success? then Did else Went(result.error);
      }
      if outcome.Went? { log.Warning("a job failed", [Log.Number("job", row.id), Log.Number("try", row.tries), Log.Text("problem", outcome.problem)]); }
    }
  }

  // Those that one took, and the others.
  method WithHolder(all: seq<(Row, Outcome)>, holder: string) returns (some: seq<(Row, Outcome)>, others: seq<(Row, Outcome)>)
    ensures |some| + |others| == |all| && ((all != [] && all[0].0.holder == holder) ==> some != [])
  {
    some, others := [], [];
    for i := 0 to |all|
      invariant |some| + |others| == i && ((i > 0 && all[0].0.holder == holder) ==> some != [])
    {
      if all[i].0.holder == holder { some := some + [all[i]]; } else { others := others + [all[i]]; }
    }
  }

  // Calls `doer`; an `expect` that fails in it is a failure of the job, and not the end of the program.
  method {:extern "Plus.JobsExterns", "Try"} Try<T>(doer: Doer<T>, job: T) returns (r: Result<(), string>)
    decreases *

  method {:extern "Plus.JobsExterns", "Begin"} Begin(side: Side, count: nat, pollMilliseconds: nat, renewMilliseconds: nat) returns (r: Result<Workers, string>)

  function {:tailrecursion} TimerOf(timers: seq<Timer>, every: string, i: nat): Option<Timer>
    requires i <= |timers|
    decreases |timers| - i
  { if i == |timers| then None else if timers[i].every == every then Some(timers[i]) else TimerOf(timers, every, i + 1) }

  function MessageOf(reason: Reason): string {
    match reason
    case Broken(error) => Db.Describe(error)
    case Refused(_, message) => message
    case Missing(message) => message
    case Taken(message) => message
    case Forbidden(message) => message
    case Unauthorized(message) => message
    case NotValid(message) => message
  }
}
