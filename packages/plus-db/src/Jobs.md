# Plus.Jobs

Work for later, in a table of the database: mails, reports, calls of slow services. No other server is needed, on SQLite, PostgreSQL and MySQL.

```dafny
datatype {:json} Work = Welcome(user: nat) | Report(month: int)

const Later := Jobs.Queue("jobs", WorkSchema())

function SignUp(name: string): Plan<User> {
  Insert(Users, User(0, name)).Then((user: User) =>
  Later.Add(Welcome(user.id)).As(user))                    // both are there, or neither
}
```

**A job is added by a [plan](Plans.md),** in the same transaction as everything else that it does. So there is no user without a welcome, and no welcome for a user that was never made.

```dafny
class Doing extends Jobs.Doer<Work> {
  method Do(work: Work) returns (r: Result<(), string>) { ... }
}

var workers :- Jobs.Start(db, Later, new Doing(...), [Jobs.Repeat("monthly", "0 8 1 * *", Report(0), "Europe/Madrid")], count := 4);
...
var areDone := workers.Stop();
```

`Later.Migration()` makes the table: put it among those of [Db.Migrate](Db.md) or of `App`.

| In a plan | |
|---|---|
| `Add(job)`, `Add(job, Some(at))` | as soon as possible, or then. Ends in its number |
| `AddOnce(key, job)` | unless one with this key is still waiting |
| `Remove(id)`, `RemoveKey(key)` | takes it back |
| `Waiting()` | how many are not done yet |
| `GivenUp()`, `TryAgain(id)` | those that failed too often, with what was wrong; and once more |

- **At least once.** A job that fails, or whose program ends in the middle of it, is done again. So it can happen that it is done twice: it should not matter. A mail can come twice; an amount should be set, and not added.
- **After a failure** it waits 10 s, then twice as long each time, up to an hour, and is given up after 10 tries (`Queue(..., tries := 10, pauseMilliseconds := 10_000)`). A failure is a `Failure`, or an `expect` that does not hold. The log has it.
- **A job can take as long as it wants.** The program says three times a minute that it is still there. When it has said nothing for a minute (`leaseMilliseconds := 60_000`), others think it is gone and do its jobs again. So the clocks of several machines have to agree to within some seconds, as they do with NTP.
- But a job that never ends keeps one of the `count` threads for good: give whatever waits for others a time limit.
- **There is no order** among jobs that are due.
- **What the database refuses of one job stops no other one.** A job that was done and whose row it keeps, since a row of another table refers to it, is among those given up, and is not
  done again: say `References(Later.Id(), Cascade)` or `SetNull` there. A text of a problem that it does not take is written in short, in plain letters. When it refuses that too, the job
  begins again after `leaseMilliseconds`, also one that was done, but not more often than `tries`. All of this is in the log. When the database is away, everything waits for it, and nothing
  is lost. An error that a trigger of yours raises in PostgreSQL or MySQL looks like that too, so use a `CHECK` for rules.
- **Several programs can work on one table.** Each job goes to one of them. A new version of the program can add a kind of job; an old one that cannot read it fails, and tries again later.
- **`Repeat`** is for each time of a [schedule](../../plus-core/src/Cron.md), once, however many programs there are. When none ran at that time, it is done once when one runs again. One that is no longer in the list of any program stays in the table and is not done; `RemoveKey(name)` takes it out.
- One thread takes jobs and writes down what became of them, for all the others, many at a time when they are quick. So a job costs [a small part of a statement](../../../docs/benchmarks.md#jobs).

## Proved

| | Statement |
|---|---|
| `After` | a job is only taken out of the table when it was done; otherwise its row is there for the next time, or among those given up |
| `SettledByWhoHasIt` | whoever no longer has a job, since somebody else took it or it was written down already, changes nothing in it any more: provided that the random names of those who take jobs are different, and that the SQL does what the lemma says, which is tested |

That no job is lost was tested as well: three programs shared 3000 jobs on each of the databases, and were killed 28 times in the middle of them. All 3000 were done, and 25 of them twice. When the server of PostgreSQL was killed instead, and was away for some seconds, all were done as well, and one of them twice.
