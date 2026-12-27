// What every database should do. plus-postgres/tests has a link to this file.
module Plus.DbSuite {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import opened Db
  import S = Schema

  datatype Priority = Low | High
  datatype Label = Label(name: string, color: int)
  datatype Person = Person(id: int, name: string, email: string)
  datatype Task = Task(
    id: int, owner: int, title: string, done: bool, priority: Priority, due: Option<int>, labels: seq<Label>,
    photo: seq<uint8>)

  const Priorities := [("low", Low), ("high", High)]

  function Labels(): S.Schema<seq<Label>> {
    S.ListOf(S.Object2("Label", S.Required("name", S.Strings()), S.Required("color", S.Ints()),
                       (name: string, color: int) => Label(name, color), (l: Label) => (l.name, l.color)))
  }

  const PersonId := Col("suite_people", "id", Ints()).Generated()
  const Name_ := Col("suite_people", "name", Tables.Texts())
  const Email := Col("suite_people", "email", Tables.Texts()).Unique()

  function People(): Table<Person> {
    Table3("suite_people", PersonId, Name_, Email,
           (id: int, name: string, email: string) => Person(id, name, email), (p: Person) => (p.id, p.name, p.email))
  }

  const TaskId := Col("suite_tasks", "id", Ints()).Generated()
  const Owner := Col("suite_tasks", "owner", Ints()).References(PersonId, Cascade)
  const Title := Col("suite_tasks", "title", Tables.Texts())
  const Done := Col("suite_tasks", "done", Bools())
  const Priority_ := Col("suite_tasks", "priority", Tables.Choice(Priorities))
  const Due := Col("suite_tasks", "due", Nullable(Ints()))
  // A name that needs quotes.
  const LabelList := Col("suite_tasks", "the \"labels\"", JsonOf(Labels()))
  const Photo := Col("suite_tasks", "photo", Blobs())

  function Tasks(): Table<Task> {
    Table8("suite_tasks", TaskId, Owner, Title, Done, Priority_, Due, LabelList, Photo,
           (id: int, owner: int, title: string, done: bool, priority: Priority, due: Option<int>, labels: seq<Label>,
            photo: seq<uint8>) => Task(id, owner, title, done, priority, due, labels, photo),
           (t: Task) => (t.id, t.owner, t.title, t.done, t.priority, t.due, t.labels, t.photo))
  }

  const Key_ := Col("suite_settings", "key", Tables.Texts()).Key()
  const Count_ := Col("suite_settings", "value", Ints())
  function Settings(): Table<(string, int)> {
    Table2("suite_settings", Key_, Count_, (key: string, value: int) => (key, value), (s: (string, int)) => s)
  }

  const First_ := [Migration("people and tasks",
                             [CreateStatement(People()), CreateStatement(Tasks()),
                              IndexStatement("suite_tasks_owner", "suite_tasks", [Owner.ref, Done.ref])])]
  const Second := First_ + [Migration("settings", [CreateStatement(Settings())]),
                            Migration("later column", [AddColumnStatement(
                              Col("suite_people", "score", Ints()).Initially(7)), Raw("DROP INDEX suite_tasks_owner")])]

  method Fresh(db: Database) {
    for i := 0 to 4 {
      var name := ["suite_tasks", "suite_people", "suite_settings", "plus_migrations"][i];
      var dropped := db.Run([Code("DROP TABLE IF EXISTS "), Name(name)]);
      expect dropped.Success?, dropped;
    }
  }

  method Migrations(db: Database) {
    Fresh(db);
    var one := Migrate(db, First_);
    expect one == Success(["people and tasks"]), one;
    var again := Migrate(db, First_);
    expect again == Success([]), again;
    var two := Migrate(db, Second);
    expect two == Success(["settings", "later column"]), two;
    var older := Migrate(db, First_);
    expect older.Failure? && older.error.WrongMigrations?, older;
    // A migration that fails leaves nothing behind.
    var broken := Migrate(db, Second + [Migration("bad", [Raw("CREATE TABLE suite_bad (id INTEGER)"), Raw("CREATE NONSENSE")])]);
    expect broken.Failure? && broken.error.WrongStatement?, broken;
    var absent := db.Rows(Raw("SELECT * FROM suite_bad"));
    expect absent.Failure? && absent.error.WrongStatement?, absent;
    var known := Migrate(db, Second);
    expect known == Success([]), known;
  }

  // Texts that would do harm in SQL that is put together from strings.
  const Hostile := ["'; DROP TABLE suite_people; --", "\"", "\\", "100%", "a_c", "ñandú 🦤", "$1 ?1", "", "line\nline", "abc"]

  method Rows(db: Database) {
    for i := 0 to |Hostile| {
      var added := Insert(db, People(), Person(0, Hostile[i], Hostile[i]));
      expect added.Success? && added.value.name == Hostile[i], added;
      var id := added.value.id;
      expect id == i + 1, id;
      var found := First(db, From(People()).Where(Name_.Is(Hostile[i])));
      expect found == Success(Some(added.value)), found;
      // Also when it is only part of the text, and only there.
      var part := All(db, From(People()).Where(Name_.Contains(Hostile[i])));
      expect part.Success? && (Hostile[i] == "" || part.value == [added.value]), part;
    }
    var twice := Insert(db, People(), Person(0, "x", "abc"));
    expect twice.Failure? && twice.error.Duplicate?, twice;

    var task := Task(0, 1, "Buy milk", false, High, None, [Label("home", 3), Label("ñ", -1)], [0, 255, 10]);
    var one := Insert(db, Tasks(), task);
    expect one.Success? && one.value == task.(id := one.value.id), one;
    var read := First(db, From(Tasks()).Where(TaskId.Is(one.value.id)));
    expect read == Success(Some(one.value)), read;
    var nobody := Insert(db, Tasks(), task.(owner := 999));
    expect nobody.Failure? && nobody.error.BrokenReference?, nobody;

    var changed := one.value.(done := true, due := Some(0x7fff_ffff_ffff_ffff), labels := [], photo := []);
    var updated := Update(db, Tasks(), changed);
    expect updated == Success(true), updated;
    read := First(db, From(Tasks()));
    expect read == Success(Some(changed)), read;
    updated := Update(db, Tasks(), changed.(id := 12345));
    expect updated == Success(false), updated;
    var tooLarge := Update(db, Tasks(), changed.(due := Some(0x8000_0000_0000_0000)));
    expect tooLarge.Failure? && tooLarge.error.OutOfRange?, tooLarge;
    var none := Delete(db, Tasks(), TaskId.Is(12345));
    expect none == Success(0), none;
    // Deletes the tasks of the person too: Cascade.
    var deleted := Delete(db, People(), PersonId.Is(1));
    expect deleted == Success(1), deleted;
    var left := Count(db, From(Tasks()));
    expect left == Success(0), left;
  }

  method Queries(db: Database) {
    var cleared := Delete(db, People(), Always);
    expect cleared.Success?, cleared;
    var ana := Insert(db, People(), Person(0, "Ana", "ana@example.com"));
    var ben := Insert(db, People(), Person(0, "Ben", "ben@example.com"));
    var eva := Insert(db, People(), Person(0, "Eva", "eva@example.com"));
    expect ana.Success? && ben.Success? && eva.Success?;
    var tasks: seq<Task> := [];
    for i := 0 to 1200 {
      tasks := tasks + [Task(0, if i % 3 == 0 then ben.value.id else ana.value.id, "Task " + [['a', 'b', 'C'][i % 3]],
                             i % 2 == 0, if i % 4 == 0 then High else Low, if i % 5 == 0 then None else Some(i), [], [])];
    }
    var added := InsertAll(db, Tasks(), tasks);
    expect added.Success?, added;
    var nothing := InsertAll(db, Tasks(), []);
    expect nothing.Success?, nothing;

    // What the condition says about each row, computed here and by the database.
    var conditions: seq<(Condition, Task -> bool)> := [
      (Always, (t: Task) => true),
      (Not(Always), (t: Task) => false),
      (Done.Is(true), (t: Task) => t.done),
      (Done.IsNot(true), (t: Task) => !t.done),
      (Priority_.Is(High).AndAlso(Done.Is(true)), (t: Task) => t.priority == High && t.done),
      (Priority_.Is(High).OrElse(Due.Is(None)), (t: Task) => t.priority == High || t.due == None),
      (Due.Is(None), (t: Task) => t.due == None),
      (Due.IsNull(), (t: Task) => t.due == None),
      (Due.IsNot(None), (t: Task) => t.due != None),
      (Due.IsNot(Some(7)), (t: Task) => t.due != Some(7)),
      (Due.Below(Some(100)), (t: Task) => t.due.Some? && t.due.value < 100),
      (Not(Due.Below(Some(100))), (t: Task) => !(t.due.Some? && t.due.value < 100)),
      (Due.AtLeast(Some(1190)), (t: Task) => t.due.Some? && t.due.value >= 1190),
      (Due.Above(Some(1190)), (t: Task) => t.due.Some? && t.due.value > 1190),
      (Due.AtMost(Some(3)), (t: Task) => t.due.Some? && t.due.value <= 3),
      (Due.OneOf([]), (t: Task) => false),
      (Not(Due.OneOf([])), (t: Task) => true),
      (Due.OneOf([Some(1), Some(2), None]), (t: Task) => t.due in [Some(1), Some(2), None]),
      (Not(Due.OneOf([Some(1), Some(2), None])), (t: Task) => t.due !in [Some(1), Some(2), None]),
      (Not(Due.OneOf([Some(1), Some(2)])), (t: Task) => t.due !in [Some(1), Some(2)]),
      (Title.Contains("SK c"), (t: Task) => t.title == "Task C"),
      (Title.StartsWith("task"), (t: Task) => true),
      (Title.StartsWith("a"), (t: Task) => false),
      (Where(Done.ref.Full() + Raw(" = ") + Arg(Bool(true)) + Raw(" OR ") + Due.ref.Full() + Raw(" = ") + Arg(Int(1))),
        (t: Task) => t.done || t.due == Some(1))
    ];
    for i := 0 to |conditions| {
      var (condition, expected) := conditions[i];
      var count := Count(db, From(Tasks()).Where(condition));
      var wanted := 0;
      for j := 0 to |tasks| {
        if expected(tasks[j]) {
          wanted := wanted + 1;
        }
      }
      expect count == Success(wanted), (i, count, wanted);
      var any := Exists(db, From(Tasks()).Where(condition));
      expect any == Success(wanted > 0), (i, any);
    }

    var page := All(db, From(Tasks()).OrderBy(Due.Ascending()).OrderBy(TaskId.Descending()).Limit(3).Offset(239));
    expect page.Success? && |page.value| == 3, page;
    // 240 tasks without a due time come first.
    expect page.value[0].due == None && page.value[1].due == Some(1) && page.value[2].due == Some(2), page;
    var last := All(db, From(Tasks()).OrderBy(Due.Descending()).Offset(1199));
    expect last.Success? && |last.value| == 1 && last.value[0].due == None, last;
    last := All(db, From(Tasks()).OrderBy(Due.Ascending().EmptyLast()).Limit(1));
    expect last.Success? && |last.value| == 1 && last.value[0].due == Some(1), last;
    last := All(db, From(Tasks()).OrderBy(Due.Descending().EmptyFirst()).Limit(1));
    expect last.Success? && |last.value| == 1 && last.value[0].due == None, last;
    var some := Count(db, From(Tasks()).WhereSome(Some("b"), (text: string) => Title.Contains(text)).Limit(1));
    expect some == Success(400), some;
    some := Count(db, From(Tasks()).WhereSome(None, (text: string) => Title.Contains(text)));
    expect some == Success(1200), some;

    var joined := All(db, Join(From(Tasks()), People(), Owner.Matches(PersonId)).Where(Due.Is(Some(3))));
    expect joined.Success? && |joined.value| == 1 && joined.value[0].1 == ben.value, joined;
    var all := All(db, LeftJoin(From(People()), Tasks(), Owner.Matches(PersonId).AndAlso(Due.Is(Some(3))))
                         .OrderBy(Name_.Ascending()));
    expect all.Success? && |all.value| == 3 && all.value[0] == (ana.value, None) && all.value[2] == (eva.value, None), all;
    expect all.value[1].1.Some? && all.value[1].1.value.due == Some(3), all;
    // A table with itself: pairs of people in the order of the alphabet.
    var others := People().As("others");
    var pairs := All(db, Map(
      Join(From(People()), others, Where(Name_.ref.Full() + Raw(" < ") + Name_.In("others").ref.Full()))
        .OrderBy(Name_.Ascending()).OrderBy(Name_.In("others").Ascending()),
      (pair: (Person, Person)) => pair.0.name + pair.1.name));
    expect pairs == Success(["AnaBen", "AnaEva", "BenEva"]), pairs;
    var counts := All(db, CountBy(From(Tasks()).OrderBy(Owner.Ascending()), Owner));
    expect counts == Success([(ana.value.id, 800), (ben.value.id, 400)]), counts;
    var groups := Count(db, CountBy(From(Tasks()), Owner));
    expect groups == Success(2), groups;
    var names := All(db, Only(From(People()).OrderBy(Name_.Descending()), Name_));
    expect names == Success(["Eva", "Ben", "Ana"]), names;

    var changed := Change(db, Tasks(), [Due.To(Some(5)), Priority_.To(High)], Due.Is(None));
    expect changed == Success(240), changed;
    changed := Change(db, Tasks(), [Due.Increase(10)], Due.Is(Some(5)));
    expect changed == Success(240), changed;
    changed := Change(db, Tasks(), [], Always);
    expect changed == Success(0), changed;
    var fifteen := Count(db, From(Tasks()).Where(Due.Is(Some(15))));
    expect fifteen == Success(240), fifteen;
  }

  method Saving(db: Database) {
    var saved := Save(db, Settings(), ("a", 1));
    expect saved.Success?, saved;
    saved := Save(db, Settings(), ("b", 2));
    expect saved.Success?, saved;
    saved := Save(db, Settings(), ("a", 3));
    expect saved.Success?, saved;
    var all := All(db, From(Settings()).OrderBy(Key_.Ascending()));
    expect all == Success([("a", 3), ("b", 2)]), all;
  }

  class Adding extends Work<int> {
    const amount: int
    const refuse: bool
    constructor (amount: int, refuse: bool) {
      this.amount := amount;
      this.refuse := refuse;
    }

    method Do(session: Session) returns (r: Result<int, Error>)
      decreases *
    {
      var now :- First(session, From(Settings()).Where(Key_.Is("a")));
      var next := (if now.Some? then now.value.1 else 0) + amount;
      var _ :- Save(session, Settings(), ("a", next));
      if refuse {
        return Failure(Refused("no"));
      }
      return Success(next);
    }
  }

  method Transactions(db: Database)
    decreases *
  {
    var add := new Adding(10, false);
    var added := Transact(db, add);
    expect added == Success(13), added;
    var refuse := new Adding(10, true);
    var refused := Transact(db, refuse);
    expect refused == Failure(Refused("no")), refused;
    var now := First(db, From(Settings()).Where(Key_.Is("a")));
    expect now == Success(Some(("a", 13))), now;

    var begun := db.Begin();
    expect begun.Success?, begun.error;
    var t: Transaction := begun.value;
    var gone := Delete(t, Settings(), Always);
    expect gone == Success(2), gone;
    // After an error nothing can be kept, even if the program goes on.
    var wrong := t.Run(Raw("nonsense"));
    expect wrong.Failure? && wrong.error.WrongStatement?, wrong;
    var after := Count(t, From(Settings()));
    expect after.Failure? && after.error.WrongStatement?, after;
    var finished := t.Finish(true);
    expect finished.Failure? && finished.error.WrongStatement?, finished;
    finished := t.Finish(true);
    expect finished == Failure(Closed), finished;
    after := Count(t, From(Settings()));
    expect after == Failure(Closed), after;
    after := Count(db, From(Settings()));
    expect after == Success(2), after;
  }

  method Values(db: Database) {
    var row := db.Rows(Raw("SELECT 1, 'x', 2.5, NULL, 1.0E+20, -0.001"));
    expect row.Success? && |row.value| == 1 && |row.value[0]| == 6, row;
    var values := row.value[0];
    expect values[0] == Int(1) && values[1] == Value.Text("x") && values[2] == Number(25, -1) && values[3] == Null, row;
    expect values[4].Number? && values[4].exponent >= 0 && values[5] == Number(-1, -3), row;
    var wrong := All(db, From(People()).(columns := [Raw("1")]));
    expect wrong.Failure? && wrong.error.WrongData?, wrong;
  }

  method All_(db: Database)
    decreases *
  {
    Migrations(db);
    Rows(db);
    Queries(db);
    Saving(db);
    Transactions(db);
    Values(db);
    Fresh(db);
    db.Close();
    var closed := db.Run(Raw("SELECT 1"));
    expect closed == Failure(Closed), closed;
  }
}
