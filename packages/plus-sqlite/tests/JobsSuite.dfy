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

  datatype Work = Note(text: string) | Bad(text: string) | Halt

  function WorkSchema(): S.Schema<Work> {
    S.Refined(S.Strings(),
      (t: string) => if t == "" then None else if t[0] == 'n' then Some(Note(t[1..])) else if t[0] == 'f' then Some(Bad(t[1..])) else if t == "h" then Some(Halt) else None,
      (w: Work) => (match w case Note(t) => "n" + t case Bad(t) => "f" + t case Halt => "h"), "a job")
  }

  const Later := Jobs.Queue("suite_jobs", WorkSchema(), tries := 2, pauseMilliseconds := 0)
  const Silent := Log.Log(shape := Log.Silent)

  const Text := Tables.Col("suite_notes", "text", Tables.Texts())
  const Notes: Tables.Table<string> := Tables.Table1("suite_notes", Text.From((s: string) => s), make := (s: string) => s)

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
      case Halt => expect false, "halted"; return Success(());
    }
  }

  method Check(db: Db.Database)
    decreases *
  {
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_jobs"));
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_notes"));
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

    // What fails is tried again, and then given up, until somebody wants it.
    var bad :- expect Perform(db, Later.Add(Bad("no luck")));
    var halts :- expect Perform(db, Later.Add(Halt));
    n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 4;
    var givenUp :- expect Look(db, Later.GivenUp());
    expect |givenUp| == 2 && givenUp[0].id == bad && givenUp[0].problem == "no luck" && givenUp[0].tries == 2, givenUp;
    expect givenUp[1].id == halts;
    waiting :- expect Look(db, Later.Waiting());
    expect waiting == 0;
    var retried :- expect Perform(db, Later.TryAgain(bad));
    var notRetried :- expect Perform(db, Later.TryAgain(bad));
    expect retried && !notRetried;
    n :- expect Jobs.DoDue(db, Later, doer, log := Silent);
    expect n == 2;
    var _ :- expect Perform(db, DeleteWhere(Later.Table(), Later.Id().OneOf([bad, halts])));

    // Whoever is too slow does not disturb the next one.
    var slow := Later.(leaseMilliseconds := 0);
    var _ :- expect Perform(db, Later.Add(Note("slow")));
    var a :- expect Jobs.Take(db, slow, [], 5);
    var b :- expect Jobs.Take(db, Later, [], 5);
    expect |a| == 1 && |b| == 1 && a[0].id == b[0].id && a[0].holder != b[0].holder && b[0].tries == 2;
    var nobody :- expect Jobs.Take(db, Later, [], 5);
    expect nobody == [];
    var tooLate :- expect Jobs.Settle(db, Later, a[0].holder, [(a[0], Jobs.Did)], []);
    waiting :- expect Look(db, Later.Waiting());
    expect tooLate == 0 && waiting == 1;
    // One that was not begun is there again, as if nothing had happened.
    var back :- expect Jobs.Settle(db, Later, b[0].holder, [(b[0], Jobs.NotBegun)], []);
    b :- expect Jobs.Take(db, Later, [], 5);
    expect back == 1 && |b| == 1 && b[0].tries == 2;
    var inTime :- expect Jobs.Settle(db, Later, b[0].holder, [(b[0], Jobs.Did)], []);
    waiting :- expect Look(db, Later.Waiting());
    expect inTime == 1 && waiting == 0;

    // Schedules: one row for each, which stays.
    var hourly := Jobs.Repeat("hourly", "0 * * * *", Note("hour"));
    var wrong := Jobs.DoDue(db, Later, doer, [hourly.(schedule := "61 * * * *")], Silent);
    expect wrong.Failure?;
    wrong := Jobs.DoDue(db, Later, doer, [hourly, hourly], Silent);
    expect wrong == Failure("hourly: there are two with this name");
    n :- expect Jobs.DoDue(db, Later, doer, [hourly], Silent);
    var rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 0 && |rows| == 1 && rows[0].every == "0 * * * * UTC" && rows[0].due.Some? && rows[0].due.value % 3_600_000 == 0, rows;
    var _ :- expect Perform(db, Change(Later.Table(), [Later.Due().To(Some(5))], Later.Key().Is(Some("hourly"))));
    // A program with other schedules leaves it alone; this one does it once, however long ago it was due.
    var others :- expect Jobs.Take(db, Later, [], 5);
    expect others == [];
    n :- expect Jobs.DoDue(db, Later, doer, [hourly], Silent);
    rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 1 && |rows| == 1 && rows[0].tries == 0 && rows[0].due.Some? && rows[0].due.value > now, rows;
    n :- expect Jobs.DoDue(db, Later, doer, [hourly.(zone := "Europe/Madrid")], Silent);
    rows :- expect Look(db, All(Tables.From(Later.Table())));
    expect n == 0 && |rows| == 1 && rows[0].every == "0 * * * * Europe/Madrid", rows;

    // Threads: each job once.
    var _ :- expect Perform(db, DeleteWhere(Notes, Tables.Always));
    var workers :- expect Jobs.Start(db, Later, doer, count := 4, pollMilliseconds := 20, log := Silent);
    for i := 0 to 100 {
      var _ :- expect Perform(db, Later.Add(Note("many")));
    }
    for i := 0 to 500 {
      waiting :- expect Look(db, Later.Waiting());
      if waiting == 0 { break; }
      Clock.Sleep(20);
    }
    var done := workers.Stop();
    var count :- expect Look(db, Count(Tables.From(Notes)));
    expect done && waiting == 0 && count == 100, count;
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_jobs"));
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS suite_notes"));
  }
}
