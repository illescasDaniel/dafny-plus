// What Plus.Jobs should do in every database. plus-postgres/tests and plus-mysql/tests have a link to this file.
module Plus.JobsSuite {
  import opened Std.Wrappers
  import opened Plans
  import Clock
  import Db
  import Jobs
  import Log
  import S = Schema
  import Sql
  import Tables

  datatype Work = Note(text: string) | Bad(text: string) | Halt | Long(milliseconds: nat)

  function WorkSchema(): S.Schema<Work> {
    S.Refined(S.Strings(),
      (t: string) => if t == "" then None else if t[0] == 'n' then Some(Note(t[1..])) else if t[0] == 'f' then Some(Bad(t[1..])) else if t == "h" then Some(Halt)
        else if t[0] == 'l' then Some(Long(1 + |t|)) else None,
      (w: Work) => (match w case Note(t) => "n" + t case Bad(t) => "f" + t case Halt => "h" case Long(n) => seq(if n == 0 then 0 else n - 1, _ => 'l')), "a job")
  }

  const Later := Jobs.Queue("suite_jobs", WorkSchema(), tries := 2, pauseMilliseconds := 0)
  const Silent := Log.Log(shape := Log.Silent)

  const Text := Tables.Col("suite_notes", "text", Tables.Texts())
  const Notes: Tables.Table<string> := Tables.Table1("suite_notes", Text.From((s: string) => s), make := (s: string) => s)

  // It refers to jobs, and nobody has said what happens when they go.
  const Job := Tables.Col("suite_reminders", "job", Tables.Nats()).References(Later.Id())
  const Reminders: Tables.Table<nat> := Tables.Table1("suite_reminders", Job.From((n: nat) => n), make := (n: nat) => n)

  class Doing extends Jobs.Doer<Work> {
    const db: Db.Database
    constructor (db: Db.Database) { this.db := db; }

    method Do(job: Work) returns (r: Result<(), string>)
      decreases *
    {
      match job
      case Note(text) =>
        var done := Perform(db, Insert(Notes, text));
        return if done.Success? then Success(()) else Failure("no note");
      case Bad(text) => return Failure(text);
      case Long(milliseconds) =>
        Clock.Sleep(milliseconds);
        var done := Perform(db, Insert(Notes, "long"));
        return if done.Success? then Success(()) else Failure("no note");
      case Halt => expect false, "halted"; return Success(());
    }
  }

  method Check(db: Db.Database)
    decreases *
  {
    Drop(db);
    var _ :- expect db.Run(Tables.CreateStatement(Later.Table()));
    var _ :- expect db.Run(Tables.CreateStatement(Notes));
    var doer := new Doing(db);

    // A job is there when its plan went well, and only then.
    var stopped := Perform(db, Later.Add(Note("never")).And(Stop<()>(Missing("no"))));
    expect stopped.Failure?;
    var first :- expect Perform(db, Later.Add(Note("one")));
    var once :- expect Perform(db, Pair(Later.AddOnce("k", Note("two")), Later.AddOnce("k", Note("three"))));
    expect once == (true, false);
    var now := Clock.UnixMilliseconds();
    var late :- expect Perform(db, Later.Add(Note("late"), Some(now + 3_600_000)));
    expect first != late;
    var waiting :- expect Look(db, Later.Waiting());
    expect waiting == 3;
    var n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 2;
    var notes :- expect Look(db, All(Tables.From(Notes).OrderBy(Text.Ascending())));
    expect notes == ["one", "two"];
    var gone :- expect Perform(db, Later.Remove(late));
    var goneTwice :- expect Perform(db, Later.Remove(late));
    expect gone && !goneTwice;
    var again :- expect Perform(db, Later.AddOnce("k", Note("two")));
    var removed :- expect Perform(db, Later.RemoveKey("k"));
    expect again && removed;

    Failures(db, doer);
    Leases(db);
    Schedules(db, doer);
    Threads(db, doer);
    LongJobs(db, doer);
    Refusals(db, doer);
    Drop(db);
  }

  method Drop(db: Db.Database) {
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_reminders"));
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_jobs"));
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_notes"));
  }

  // What the database does not take of one job stops no other one.
  method Refusals(db: Db.Database, doer: Doing)
    decreases *
  {
    var _ :- expect Perform(db, DeleteWhere(Notes, Tables.Always));
    var _ :- expect db.Run(Tables.CreateStatement(Reminders));
    var kept :- expect Perform(db, Later.Add(Note("kept")));
    var _ :- expect Perform(db, Insert(Reminders, kept));
    var _ :- expect Perform(db, Later.Add(Note("other")));
    var rows :- expect Jobs.Take(db, Later, [], 5);
    expect |rows| == 2;
    // Both are done at the same time, and go in one statement.
    var settled :- expect Jobs.Settle(db, Later, rows[0].holder, [(rows[0], Jobs.Did), (rows[1], Jobs.Did)], []);
    expect settled == 2;
    var givenUp :- expect Look(db, Later.GivenUp());
    expect |givenUp| == 1 && givenUp[0].id == kept && |givenUp[0].problem| > 16 && givenUp[0].problem[..16] == "it was done, but", givenUp;
    var waiting :- expect Look(db, Later.Waiting());
    expect waiting == 0;
    // Through the whole of it: once more with the same job, and with others behind it.
    var _ :- expect Perform(db, Later.TryAgain(kept));
    for i := 0 to 3 { var _ :- expect Perform(db, Later.Add(Note("behind"))); }
    var n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    var behind :- expect Look(db, Count(Tables.From(Notes).Where(Text.Is("behind"))));
    var once :- expect Look(db, Count(Tables.From(Notes).Where(Text.Is("kept"))));
    expect n == 4 && behind == 3 && once == 1, (n, behind, once);
    n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 0;
    var _ :- expect Perform(db, DeleteWhere(Reminders, Tables.Always));
    var _ :- expect Perform(db, Later.Remove(kept));

    // A rule that somebody else has put on the table: a long text of a problem is written in short, and one that is refused in any form is left.
    var _ :- expect db.Run([Sql.CodeFor(
      "CREATE TRIGGER suite_rule BEFORE UPDATE ON suite_jobs WHEN LENGTH(NEW.problem) > 1000 OR NEW.problem LIKE 'never%' BEGIN SELECT RAISE(ABORT, 'no'); END",
      "ALTER TABLE suite_jobs ADD CONSTRAINT suite_rule CHECK (LENGTH(problem) <= 1000 AND problem NOT LIKE 'never%')",
      "ALTER TABLE suite_jobs ADD CONSTRAINT suite_rule CHECK (LENGTH(problem) <= 1000 AND problem NOT LIKE 'never%')")]);
    var never :- expect Perform(db, Later.Add(Bad("never")));
    var long :- expect Perform(db, Later.Add(Bad("\n" + seq(1500, _ => 'x'))));
    var _ :- expect Perform(db, Later.Add(Note("last")));
    n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 4, n;
    givenUp :- expect Look(db, Later.GivenUp());
    expect |givenUp| == 1 && givenUp[0].id == long && givenUp[0].problem == "?" + seq(299, _ => 'x'), givenUp;
    // It counts as begun, and comes again after the time in which others would take it for lost.
    var left :- expect Look(db, All(Tables.From(Later.Table()).Where(Later.Id().Is(never))));
    expect |left| == 1 && left[0].holder != "" && left[0].tries == 1, left;
  }

  method Failures(db: Db.Database, doer: Doing)
    decreases *
  {
    // What fails is tried again, and then given up, until somebody wants it.
    var bad :- expect Perform(db, Later.Add(Bad("no\0luck")));
    var halts :- expect Perform(db, Later.Add(Halt));
    var n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 4;
    var givenUp :- expect Look(db, Later.GivenUp());
    expect |givenUp| == 2 && givenUp[0].id == bad && givenUp[0].problem == "no\U{FFFD}luck" && givenUp[0].tries == 2, givenUp;
    expect givenUp[1].id == halts;
    var waiting :- expect Look(db, Later.Waiting());
    expect waiting == 0;
    var retried :- expect Perform(db, Later.TryAgain(bad));
    var notRetried :- expect Perform(db, Later.TryAgain(bad));
    expect retried && !notRetried;
    n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 2;
    var _ :- expect Perform(db, DeleteWhere(Later.Table(), Later.Id().OneOf([bad, halts])));
  }

  method Leases(db: Db.Database)
    decreases *
  {
    // Whoever is too slow does not disturb the next one.
    var slow := Later.(leaseMilliseconds := 0);
    var _ :- expect Perform(db, Later.Add(Note("slow")));
    var a :- expect Jobs.Take(db, slow, [], 5);
    var b :- expect Jobs.Take(db, Later, [], 5);
    expect |a| == 1 && |b| == 1 && a[0].id == b[0].id && a[0].holder != b[0].holder && b[0].tries == 2;
    var nobody :- expect Jobs.Take(db, Later, [], 5);
    expect nobody == [];
    var tooLate :- expect Jobs.Settle(db, Later, a[0].holder, [(a[0], Jobs.Did)], []);
    var waiting :- expect Look(db, Later.Waiting());
    expect tooLate == 0 && waiting == 1;
    // One that was not begun is there again, as if nothing had happened.
    var back :- expect Jobs.Settle(db, Later, b[0].holder, [(b[0], Jobs.NotBegun)], []);
    b :- expect Jobs.Take(db, Later, [], 5);
    expect back == 1 && |b| == 1 && b[0].tries == 2;
    var inTime :- expect Jobs.Settle(db, Later, b[0].holder, [(b[0], Jobs.Did)], []);
    waiting :- expect Look(db, Later.Waiting());
    expect inTime == 1 && waiting == 0;
  }

  method Schedules(db: Db.Database, doer: Doing)
    decreases *
  {
    // One row for each, which stays.
    var hourly := Jobs.Repeat("hourly", "0 * * * *", Note("hour"));
    var wrong := Jobs.DoDue(db, Later, doer, [hourly.(schedule := "61 * * * *")], Silent);
    expect wrong.Failure?;
    wrong := Jobs.DoDue(db, Later, doer, [hourly, hourly], Silent);
    expect wrong == Failure("hourly: there are two with this name");
    var n :- expect Jobs.DoDue(db, Later, doer, [hourly], Silent);
    var rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 0 && |rows| == 1 && rows[0].every == "0 * * * * UTC" && rows[0].due.Some? && rows[0].due.value % 3_600_000 == 0, rows;
    var _ :- expect Perform(db, Change(Later.Table(), [Later.Due().To(Some(5))], Later.Key().Is(Some("hourly"))));
    // A program with other schedules leaves it alone; this one does it once, however long ago it was due.
    var others :- expect Jobs.Take(db, Later, [], 5);
    expect others == [];
    n :- expect Jobs.DoDue(db, Later, doer, [hourly], Silent);
    rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 1 && |rows| == 1 && rows[0].tries == 0 && rows[0].due.Some? && rows[0].due.value > 5, rows;
    n :- expect Jobs.DoDue(db, Later, doer, [hourly.(zone := "Europe/Madrid")], Silent);
    rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 0 && |rows| == 1 && rows[0].every == "0 * * * * Europe/Madrid", rows;
    // Nobody takes away what somebody else repeats.
    n :- expect Jobs.DoDue(db, Later, doer, [Jobs.Repeat("daily", "0 0 * * *", Note("day"))], Silent);
    n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 0 && |rows| == 2, rows;
    for i := 0 to 2 {
      var gone :- expect Perform(db, Later.RemoveKey(["daily", "hourly"][i]));
      expect gone;
    }
    var _ :- expect Perform(db, Later.AddOnce("daily", Note("mine")));
    var clash := Jobs.DoDue(db, Later, doer, [Jobs.Repeat("daily", "0 0 * * *", Note("day"))], Silent);
    expect clash.Failure?;
    var _ :- expect Perform(db, Later.RemoveKey("daily"));
  }

  method Threads(db: Db.Database, doer: Doing)
    decreases *
  {
    // Each job once.
    var _ :- expect Perform(db, DeleteWhere(Notes, Tables.Always));
    var workers :- expect Jobs.Start(db, Later, doer, count := 4, pollMilliseconds := 20, log := Silent);
    for i := 0 to 100 {
      var _ :- expect Perform(db, Later.Add(Note("many")));
    }
    var waiting := 1;
    for i := 0 to 500 {
      waiting :- expect Look(db, Later.Waiting());
      if waiting == 0 { break; }
      Clock.Sleep(20);
    }
    var done := workers.Stop();
    var count :- expect Look(db, Count(Tables.From(Notes)));
    expect done && waiting == 0 && count == 100, count;
  }

  // A job that takes longer than the lease stays with the one that does it, and others do what waits behind it.
  method LongJobs(db: Db.Database, doer: Doing)
    decreases *
  {
    var _ :- expect Perform(db, DeleteWhere(Notes, Tables.Always));
    var short := Later.(leaseMilliseconds := 1000);
    var _ :- expect Perform(db, short.Add(Long(2500)));
    var a :- expect Jobs.Start(db, short, doer, count := 1, pollMilliseconds := 20, log := Silent);
    var i := 0;
    while i < 200 {
      var rows :- expect Look(db, All(Tables.From(short.Table())));
      if |rows| == 1 && rows[0].holder != "" { break; }
      Clock.Sleep(5);
      i := i + 1;
    }
    var b :- expect Jobs.Start(db, short, doer, count := 1, pollMilliseconds := 20, log := Silent);
    for j := 0 to 5 { var _ :- expect Perform(db, short.Add(Note("quick"))); }
    // It says that something is still being done, and that goes on.
    var isDone := a.Stop(100);
    expect !isDone;
    isDone := a.Stop(10_000);
    var bIsDone := b.Stop(10_000);
    var long :- expect Look(db, Count(Tables.From(Notes).Where(Text.Is("long"))));
    var quick :- expect Look(db, Count(Tables.From(Notes).Where(Text.Is("quick"))));
    var waiting :- expect Look(db, short.Waiting());
    expect isDone && bIsDone && long == 1 && quick == 5 && waiting == 0, (long, quick, waiting);
  }
}
