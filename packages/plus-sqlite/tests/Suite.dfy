// What every database should do. plus-postgres/tests and plus-mysql/tests have a link to this file.
module Plus.DbSuite {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import opened Db
  import S = Schema
  import Format

  datatype Priority = Low | High
  datatype Label = Label(name: string, color: int)
  datatype Person = Person(id: int, name: string, email: string)
  datatype Task = Task(
    id: int, owner: int, title: string, done: bool, priority: Priority, due: Option<int>, labels: seq<Label>,
    photo: seq<uint8>)

  const Priorities := [("low", Low), ("high", High)]

  function Labels(): S.Schema<seq<Label>> {
    S.ListOf(S.Object2("Label",
      S.Required("name", S.Strings(), from := (l: Label) => l.name),
      S.Required("color", S.Ints(), from := (l: Label) => l.color),
      make := (name, color) => Label(name, color)))
  }

  const PersonId := Col("suite_people", "id", Ints()).Generated()
  const Name_ := Col("suite_people", "name", Tables.Texts())
  const Email := Col("suite_people", "email", Tables.Texts()).Unique()

  function People(): Table<Person> {
    Table3("suite_people",
      PersonId.From((p: Person) => p.id),
      Name_.From((p: Person) => p.name),
      Email.From((p: Person) => p.email),
      make := (id, name, email) => Person(id, name, email))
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
    Table8("suite_tasks",
      TaskId.From((t: Task) => t.id),
      Owner.From((t: Task) => t.owner),
      Title.From((t: Task) => t.title),
      Done.From((t: Task) => t.done),
      Priority_.From((t: Task) => t.priority),
      Due.From((t: Task) => t.due),
      LabelList.From((t: Task) => t.labels),
      Photo.From((t: Task) => t.photo),
      make := (id, owner, title, done, priority, due, labels, photo) => Task(id, owner, title, done, priority, due, labels, photo))
  }

  const Key_ := Col("suite_settings", "key", Tables.Texts()).Key()
  const Count_ := Col("suite_settings", "value", Ints())
  function Settings(): Table<(string, int)> {
    Table2("suite_settings",
      Key_.From((s: (string, int)) => s.0),
      Count_.From((s: (string, int)) => s.1),
      make := (key, value) => (key, value))
  }

  const First_ := [Migration("people and tasks",
                             [CreateStatement(People()), CreateStatement(Tasks()),
                              IndexStatement("suite_tasks_owner", "suite_tasks", [Done.About(), Owner.About()])])]
  const Second := First_ + [Migration("settings", [CreateStatement(Settings())]),
                            Migration("later column", [AddColumnStatement(
                              Col("suite_people", "score", Ints()).Initially(7)), DropIndexStatement("suite_tasks_owner", "suite_tasks")])]

  method Fresh(db: Database) {
    var names := ["suite_tags", "suite_tasks", "suite_people", "suite_settings", "suite_parts", "suite_late", "suite_bad",
                  "suite_words", "suite_loose", "plus_migrations", "plus_migration_steps"];
    for i := 0 to |names| {
      var name := names[i];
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
    var edited := Migrate(db, [First_[0].(statements := First_[0].statements[..2])] + Second[1..]);
    expect edited.Failure? && edited.error.WrongMigrations?, edited;
    var older := Migrate(db, First_);
    expect older.Failure? && older.error.WrongMigrations?, older;
    var broken := Migrate(db, Second + [Migration("bad", [Raw("CREATE TABLE suite_bad (id INTEGER)"), Raw("CREATE NONSENSE")])]);
    expect broken.Failure? && broken.error.WrongStatement?, broken;
    if db.Dialect().MySql? {
      Unfinished(db);
      return;
    }
    // A migration that fails leaves nothing behind.
    var absent := db.Rows(Raw("SELECT * FROM suite_bad"));
    expect absent.Failure? && absent.error.WrongStatement?, absent;
    var known := Migrate(db, Second);
    expect known == Success([]), known;
  }

  // Where a migration that fails leaves behind what it did, the next one goes on from there.
  method Unfinished(db: Database) {
    var there := db.Rows(Raw("SELECT * FROM suite_bad"));
    expect there == Success([]), there;
    var changed := Migrate(db, Second + [Migration("bad", [Raw("CREATE TABLE suite_bad (id BIGINT)")])]);
    expect changed.Failure? && changed.error.WrongMigrations?, changed;
    var insert, wrong := Raw("INSERT INTO suite_bad VALUES (7)"), Raw("INSERT INTO suite_bad VALUES ('x')");
    var first := Raw("CREATE TABLE suite_bad (id INTEGER)");
    changed := Migrate(db, Second + [Migration("bad", [first, insert, wrong])]);
    expect changed.Failure? && changed.error.NotAccepted?, changed;
    changed := Migrate(db, Second + [Migration("bad", [first, insert]), Migration("last", [insert])]);
    expect changed == Success(["bad", "last"]), changed;
    there := db.Rows(Raw("SELECT * FROM suite_bad"));
    expect there == Success([[Int(7)], [Int(7)]]), there;
    changed := Migrate(db, Second + [Migration("bad", [first, insert]), Migration("last", [insert])]);
    expect changed == Success([]), changed;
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
    // Rows that have nothing of the other table are first when ascending, also for a column without NULL.
    var titles := LeftJoin(From(People()), Tasks(), Owner.Matches(PersonId));
    var first := First(db, titles.OrderBy(Title.Ascending()));
    expect first == Success(Some((eva.value, None))), first;
    var end := All(db, titles.OrderBy(Title.Descending()).Offset(1200));
    expect end == Success([(eva.value, None)]), end;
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

  // Measures of 1200 tasks, computed here and by the database.
  method Measures(db: Database) {
    var emptied := Change(db, Tasks(), [Due.To(None)], Due.Is(Some(15)));
    expect emptied == Success(240), emptied;
    var read := All(db, From(Tasks()));
    expect read.Success?, read;
    var tasks := read.value;
    var sum, with, high, smallest, largest := 0, 0, 0, 0x7fff_ffff_ffff_ffff, 0;
    for i := 0 to |tasks| {
      if tasks[i].due.Some? {
        var due := tasks[i].due.value;
        sum, with := sum + due, with + 1;
        smallest, largest := (if due < smallest then due else smallest), (if due > largest then due else largest);
      }
      if tasks[i].priority == High {
        high := high + 1;
      }
    }
    expect with > 0 && with < |tasks|;
    var all := Measured(db, From(Tasks()).OrderBy(Title.Ascending()).Limit(3),
      Together(Together(CountRows(), CountOf(Due)), Together(Together(SumOf(Due), MeanOf(Due)),
        Together(CountDistinct(Title), Together(SmallestOf(Due), LargestOf(Due))))));
    expect all == Success(((|tasks|, with), ((sum, Some(Mean(sum, with))), (3, (Some(Some(smallest)), Some(Some(largest))))))), all;
    var some := Measured(db, From(Tasks()).Where(Priority_.Is(High)), Together(CountRows(), SmallestOf(Title)));
    expect some == Success((high, Some("Task C"))), some;
    var none := Measured(db, From(Tasks()).Where(Not(Always)),
      Together(Together(CountRows(), SumOf(Due)), Together(MeanOf(Due), LargestOf(Title))));
    expect none == Success(((0, 0), (None, None))), none;

    // People with their tasks, those with the most first.
    var people := LeftJoin(From(People()), Tasks(), Owner.Matches(PersonId));
    var top := All(db, GroupBy(people, Name_, CountOf(TaskId)).OrderBy(CountOf(TaskId).Descending()).Limit(10));
    expect top == Success([("Ana", 800), ("Ben", 400), ("Eva", 0)]), top;
    top := All(db, GroupBy(people, Name_, CountOf(TaskId)).Having(CountOf(TaskId).Above(0)).Having(CountOf(TaskId).Below(800)));
    expect top == Success([("Ben", 400)]), top;
    var groups := Count(db, GroupBy(people, Name_, CountOf(TaskId)).Having(Not(CountOf(TaskId).Equals(0))));
    expect groups == Success(2), groups;
    // A group without any value: first when ascending, unless said otherwise.
    var lasts := GroupBy(people, Name_, LargestOf(TaskId));
    var order := [LargestOf(TaskId).Ascending(), LargestOf(TaskId).Descending(), LargestOf(TaskId).Ascending().EmptyLast(),
                  LargestOf(TaskId).Descending().EmptyFirst()];
    for i := 0 to |order| {
      var rows := All(db, lasts.OrderBy(order[i]));
      expect rows.Success? && |rows.value| == 3, rows;
      expect rows.value[if i in {0, 3} then 0 else 2] == ("Eva", None), (i, rows);
    }
    var both := All(db, GroupByBoth(From(Tasks()), Priority_, Done, CountRows()).OrderBy(Priority_.Ascending()).OrderBy(Done.Ascending()));
    expect both == Success([((High, false), 120), ((High, true), 360), ((Low, false), 480), ((Low, true), 240)]), both;

    // More than 64 bits.
    var large := 0x7fff_ffff_ffff_ffff;
    for i := 0 to 2 {
      var added := Insert(db, Tasks(), tasks[0].(title := "large", due := Some(large)));
      expect added.Success?, added;
    }
    var most := Measured(db, From(Tasks()).Where(Title.Is("large")), MeanOf(Due));
    expect if db.Dialect().Sqlite? then most.Failure? && most.error.OutOfRange? else most == Success(Some(Mean(2 * large, 2))), most;
    var removed := Delete(db, Tasks(), Title.Is("large"));
    expect removed == Success(2), removed;
  }

  method FailsLate(session: Session, query: Query<int>) {
    var reading := Read(session, query);
    expect reading.Success?, reading.error;
    var some := reading.value.Next(2);
    expect some == Success([1, 2]), some;
    for i := 0 to 2 {
      some := reading.value.Next(2);
      expect some.Failure? && some.error.OutOfRange?, some;
    }
    reading.value.Close();
  }

  // Rows little by little.
  method Cursors(db: Database)
    decreases *
  {
    var query := From(Tasks()).OrderBy(TaskId.Ascending());
    var all := All(db, query);
    expect all.Success? && |all.value| == 1200, all;
    var sizes := [1000, 500, 1, 5000];
    for i := 0 to |sizes| {
      var reading := Read(db, query);
      expect reading.Success?, reading.error;
      var cursor: Cursor<Task> := reading.value;
      var got: seq<Task> := [];
      while true
        decreases *
      {
        var next := cursor.Next(sizes[i]);
        expect next.Success?, next;
        expect |next.value| == if 1200 - |got| > sizes[i] then sizes[i] else 1200 - |got|, |next.value|;
        if next.value == [] {
          break;
        }
        got := got + next.value;
      }
      expect got == all.value;
      var end := cursor.Next();
      expect end == Success([]), end;
      cursor.Close();
      end := cursor.Next();
      expect end == Failure(Closed), end;
    }
    // Not read to the end, and more often than there are connections.
    for i := 0 to 150 {
      var reading := Read(db, query);
      expect reading.Success?, reading.error;
      var cursor: Cursor<Task> := reading.value;
      var next := cursor.Next(2);
      expect next == Success(all.value[..2]), next;
      cursor.Close();
      cursor.Close();
      next := cursor.Next();
      expect next == Failure(Closed), next;
    }
    var wrong := Read(db, query.(columns := [Raw("nonsense")]));
    expect wrong.Failure? && wrong.error.WrongStatement?;
    var strange := Read(db, query.(columns := [Raw("1")]));
    expect strange.Success?, strange.error;
    var values := strange.value.Next();
    expect values.Failure? && values.error.WrongData?, values;
    values := strange.value.Next();
    expect values == Failure(Closed), values;

    // A statement that fails after some rows.
    var added := InsertAll(db, Settings(), [("x1", 1), ("x2", -2), ("x3", -0x8000_0000_0000_0000)]);
    expect added.Success?, added;
    var absolute := Only(From(Settings()).OrderBy(Key_.Ascending()), Count_).(columns := [Raw("ABS(") + Count_.ref.Full() + Raw(")")]);
    FailsLate(db, absolute);
    var after := Count(db, absolute);
    expect after == Success(3), after;
    var failing := db.Begin();
    expect failing.Success?, failing.error;
    FailsLate(failing.value, absolute);
    after := Count(failing.value, absolute);
    expect after.Failure? && after.error.OutOfRange?, after;
    var refused := failing.value.Finish(true);
    expect refused.Failure? && refused.error.OutOfRange?, refused;
    // The same for a change past the last number, in all three.
    var less := Change(db, Settings(), [Count_.Increase(-1)], Key_.Is("x3"));
    expect less.Failure? && less.error.OutOfRange?, less;
    var emptied := Delete(db, Settings(), Always);
    expect emptied == Success(3), emptied;

    // In a transaction: nothing else meanwhile, which is no reason to give up the transaction.
    var begun := db.Begin();
    expect begun.Success?, begun.error;
    var t: Transaction := begun.value;
    var changed := Change(t, Tasks(), [Title.To("changed")], TaskId.Is(all.value[0].id));
    expect changed == Success(1), changed;
    var reading := Read(t, query);
    expect reading.Success?, reading.error;
    var cursor: Cursor<Task> := reading.value;
    var first := cursor.Next(1);
    expect first == Success([all.value[0].(title := "changed")]), first;
    var meanwhile := Count(t, query);
    expect meanwhile.Failure? && meanwhile.error.Other?, meanwhile;
    var another := Read(t, query);
    expect another.Failure? && another.error.Other?;
    cursor.Close();
    meanwhile := Count(t, query);
    expect meanwhile == Success(1200), meanwhile;
    reading := Read(t, query);
    expect reading.Success?, reading.error;
    cursor := reading.value;
    first := cursor.Next(1);
    expect first.Success?, first;
    var finished := t.Finish(true);
    expect finished == Success(()), finished;
    first := cursor.Next(1);
    expect first == Failure(Closed), first;
    cursor.Close();
    var kept := Count(db, query.Where(Title.Is("changed")));
    expect kept == Success(1), kept;
  }

  // None is equal to None, and neither less nor greater than anything. A column that is NULL has no match.
  method Nothing(db: Database) {
    var conditions := [Due.AtMost(None), Due.AtLeast(None), Due.Above(None), Due.Below(None), Due.Matches(Due),
                       Not(Due.Matches(Due))];
    var there := Insert(db, People(), Person(0, "Leo", "leo@example.com"));
    expect there.Success?, there;
    var added := InsertAll(db, Tasks(), [Task(0, there.value.id, "none", false, Low, None, [], [])]);
    expect added.Success?, added;
    var counts := [1, 1, 0, 0, 0, 1];
    for i := 0 to |conditions| {
      var count := Count(db, From(Tasks()).Where(Title.Is("none")).Where(conditions[i]));
      expect count == Success(counts[i]), (i, count);
    }
  }

  datatype Part = Part(book: int, page: int, note: string)
  const Book := Col("suite_parts", "book", Ints()).Key()
  const Page := Col("suite_parts", "page", Ints()).Key()
  const Note := Col("suite_parts", "note", Tables.Texts())
  function Parts(): Table<Part> {
    Table3("suite_parts",
      Book.From((p: Part) => p.book),
      Page.From((p: Part) => p.page),
      Note.From((p: Part) => p.note),
      make := (book, page, note) => Part(book, page, note))
  }
  // Nothing but a key.
  const Tag := Col("suite_tags", "tag", Tables.Texts()).Key()
  function Tags(): Table<string> { Table1("suite_tags", Tag.From((tag: string) => tag), make := tag => tag) }

  method Keys(db: Database) {
    for i := 0 to 2 {
      // A statement that changes no rows says so, whatever the one before it did.
      var made := db.Run([CreateStatement(Parts()), CreateStatement(Tags())][i]);
      expect made == Success(0), made;
    }
    var parts := [Part(1, 1, "a"), Part(1, 2, "b"), Part(2, 1, "c")];
    var added := InsertAll(db, Parts(), parts);
    expect added.Success?, added;
    var twice := InsertAll(db, Parts(), [Part(3, 3, "d"), Part(1, 2, "e")]);
    expect twice.Failure? && twice.error.Duplicate?, twice;
    var updated := Update(db, Parts(), Part(1, 2, "B"));
    expect updated == Success(true), updated;
    var saved := Save(db, Parts(), Part(2, 1, "C"));
    expect saved.Success?, saved;
    var all := All(db, From(Parts()).OrderBy(Book.Ascending()).OrderBy(Page.Ascending()));
    expect all == Success([Part(1, 1, "a"), Part(1, 2, "B"), Part(2, 1, "C")]), all;
    for i := 0 to 2 {
      saved := Save(db, Tags(), "x");
      expect saved.Success?, saved;
    }
    updated := Update(db, Tags(), "x");
    expect updated == Success(true), updated;
    updated := Update(db, Tags(), "y");
    expect updated == Success(false), updated;
    var tags := All(db, From(Tags()));
    expect tags == Success(["x"]), tags;

    // Columns for a table that has rows.
    var statements := [
      AddColumnStatement(Col("suite_tags", "word", Tables.Texts()).Initially("it's \\ \"\nñ 🦤 \\n")),
      AddColumnStatement(Col("suite_tags", "number", Nullable(Ints())).References(PersonId)),
      AddColumnStatement(Col("suite_tags", "yes", Bools()).Initially(true)),
      AddColumnStatement(Col("suite_tags", "data", Blobs()).Initially([0, 39, 255])),
      IndexStatement("suite_tags_word", "suite_tags", [Col("suite_tags", "word", Tables.Texts()).About()], unique := true)];
    for i := 0 to |statements| {
      var done := db.Run(statements[i]);
      expect done == Success(0), (i, done);
    }
    var row := db.Rows(Raw("SELECT * FROM suite_tags"));
    expect row.Success? && |row.value| == 1 && |row.value[0]| == 5, row;
    var values := row.value[0];
    expect values[..3] == [Value.Text("x"), Value.Text("it's \\ \"\nñ 🦤 \\n"), Null] && values[3] in [Bool(true), Int(1)]
        && values[4] == Blob([0, 39, 255]), row;
    // The new column is a reference.
    var nobody := Change(db, Tags(), [Col("suite_tags", "number", Ints()).To(999_999)], Always);
    expect nobody.Failure? && nobody.error.BrokenReference?, nobody;
  }

  const WordId := Col("suite_words", "id", Ints()).Generated()
  const Word := Col("suite_words", "word", Tables.Texts())
  const Short := Col("suite_words", "short", Nullable(Tables.Texts())).Unique()
  function Words(): Table<(int, string, Option<string>)> {
    Table3("suite_words",
      WordId.From((w: (int, string, Option<string>)) => w.0),
      Word.From((w: (int, string, Option<string>)) => w.1),
      Short.From((w: (int, string, Option<string>)) => w.2),
      make := (id, word, short) => (id, word, short))
  }

  // Texts are the same when they have the same characters, also for keys and unique columns; however long they are.
  method Equality(db: Database) {
    var statements := [CreateStatement(Words()), IndexStatement("suite_words_word", "suite_words", [Word.About()], unique := true),
                       IndexStatement("suite_words_both", "suite_words", [Word.About(), Short.About()])];
    for i := 0 to |statements| {
      var done := db.Run(statements[i]);
      expect done.Success?, (i, done);
    }
    var long := seq(5000, _ => 'x');
    var words := ["a", "A", "a ", "á", "a\U{0301}", "ß", "ss", "", " ", "\t", long + "1", long + "2"];
    for i := 0 to |words| {
      var short := if |words[i]| > 255 then None else Some(words[i]);
      var added := Insert(db, Words(), (0, words[i], short));
      expect added.Success? && added.value.1 == words[i] && added.value.2 == short, (i, added);
      var twice := Insert(db, Words(), (0, words[i], None));
      expect twice.Failure? && twice.error.Duplicate?, (i, twice);
      if short.Some? {
        twice := Insert(db, Words(), (0, words[i] + "?", short));
        expect twice.Failure? && twice.error.Duplicate?, (i, twice);
      }
    }
    for i := 0 to |words| {
      var found := All(db, Only(From(Words()).Where(Word.Is(words[i])), Word));
      expect found == Success([words[i]]), (i, found);
    }
    var empty := Count(db, From(Words()).Where(Short.IsNull()));
    expect empty == Success(2), empty;
    // Save goes by the key, and by nothing else.
    var saved := Save(db, Words(), (1000, "new", Some("a")));
    expect saved.Failure? && saved.error.Duplicate?, saved;
    saved := Save(db, Words(), (1000, "new", Some("new")));
    expect saved.Success?, saved;
    saved := Save(db, Words(), (1000, "newer", Some("a")));
    expect saved.Failure? && saved.error.Duplicate?, saved;
    saved := Save(db, Words(), (1000, "newer", Some("new")));
    expect saved.Success?, saved;
    var last := First(db, From(Words()).Where(WordId.Is(1000)));
    expect last == Success(Some((1000, "newer", Some("new")))), last;
    var gone := Delete(db, Words(), Always);
    expect gone == Success(|words| + 1), gone;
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

    // MySQL checks everything at once.
    if db.Dialect().MySql? {
      return;
    }
    // An error that only shows at the end; what was there before is still there.
    var made := db.Run(Raw("CREATE TABLE suite_late (id INTEGER PRIMARY KEY, "
                           + "other INTEGER REFERENCES suite_late (id) DEFERRABLE INITIALLY DEFERRED)"));
    expect made.Success?, made;
    begun := db.Begin(patient := true);
    expect begun.Success?, begun.error;
    var late := begun.value.Run(Raw("INSERT INTO suite_late VALUES (1, 2)"));
    expect late == Success(1), late;
    finished := begun.value.Finish(true);
    expect finished.Failure? && finished.error.BrokenReference?, finished;
    after := Count(db, From(Settings()));
    expect after == Success(2), after;
  }

  // Statements stay prepared, but not without end.
  method ManyStatements(db: Database) {
    for i := 0 to 450 {
      var row := db.Rows(Raw("SELECT " + Format.Nat(i) + " + ") + Arg(Int(1)));
      expect row == Success([[Int(i + 1)]]), row;
    }
    var again := db.Rows(Raw("SELECT 449 + ") + Arg(Int(2)));
    expect again == Success([[Int(451)]]), again;
  }

  // Adds 100 to a setting, while the same setting is changed outside of the transaction until it is `last`.
  class Disturbed extends Work<int> {
    const db: Database
    const last: int
    constructor (db: Database, last: int) {
      this.db := db;
      this.last := last;
    }

    method Do(session: Session) returns (r: Result<int, Error>)
      decreases *
    {
      var now :- First(session, From(Settings()).Where(Key_.Is("a")));
      var value := if now.Some? then now.value.1 else 0;
      if value < last {
        var _ :- Change(db, Settings(), [Count_.Increase(1)], Key_.Is("a"));
      }
      var _ :- Save(session, Settings(), ("a", value + 100));
      return Success(value + 100);
    }
  }

  method Conflicts(db: Database)
    decreases *
  {
    var saved := Save(db, Settings(), ("a", 13));
    expect saved.Success?, saved;
    var work := new Disturbed(db, 15);
    var r := Transact(db, work, attempts := 1);
    if db.Dialect().Postgres? {
      expect r.Failure? && r.error.Conflict?, r;
      r := Transact(db, work);
      expect r == Success(115), r;
    } else {
      // One writer at a time: the other one waits, and here it waits for itself.
      expect r.Failure? && r.error.Timeout?, r;
    }
    var now := First(db, From(Settings()).Where(Key_.Is("a")));
    expect now == Success(Some(("a", if db.Dialect().Postgres? then 115 else 13))), now;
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

  const Loose_ := Col("suite_loose", "a", Ints()).Unique()
  function Loose(): Table<int> {
    Table1("suite_loose", Loose_.From((n: int) => n), make := n => n)
  }

  // Where databases would differ, if the library let them.
  method SameEverywhere(db: Database)
    decreases *
  {
    var made := db.Run(CreateStatement(Loose()));
    expect made.Success?, made;
    var saved := Save(db, Loose(), 1);
    expect saved.Failure? && saved.error.WrongStatement?, saved;
    var added := InsertAll(db, Loose(), [3, 1, 2]);
    expect added.Success?, added;
    var groups := All(db, CountBy(From(Loose()).OrderBy(Loose_.Descending()), Loose_));
    expect groups == Success([(3, 1), (2, 1), (1, 1)]), groups;
    groups := All(db, CountBy(From(Tasks()).OrderBy(TaskId.Descending()), Owner));
    expect groups == Success([]), groups;
    var any := Exists(db, From(Loose()).Offset(100));
    expect any == Success(true), any;
    any := Exists(db, From(Loose()).Limit(0));
    expect any == Success(true), any;
    any := Exists(db, From(Loose()).Where(Loose_.Is(4)));
    expect any == Success(false), any;

    // The end of a transaction is for Finish alone.
    var ends := ["COMMIT", " commit;", "ROLLBACK", "BEGIN", "\nROLLBACK WORK", "/* x */ COMMIT", "-- x\nCOMMIT", ";COMMIT", "/**/END",
                 "RELEASE plus_db_job", "ROLLBACK TO plus_db_begin", "SAVEPOINT PLUS_DB_x", "SELECT 1; COMMIT", "SELECT 1; COMMIT; BEGIN"]
      + (match db.Dialect()
         case Sqlite => ["end transaction"]
         case Postgres => ["/* a /* b */ c */ COMMIT", "/**/COMMIT AND CHAIN", "DO $$ BEGIN COMMIT; END $$", "PREPARE TRANSACTION 'x'"]
         case MySql => ["# x\nCOMMIT", "/*!50000 COMMIT */", "/* x */ CREATE TABLE suite_hidden (id INT)", "SET autocommit = 0",
                        "SET @@session.AutoCommit = 1", "TRUNCATE suite_loose", "LOCK TABLES suite_loose READ"]);
    for i := 0 to |ends| {
      var t := db.Begin();
      expect t.Success?, t.error;
      var four := t.value.Run(InsertOnly(Loose(), 4));
      expect four == Success(1), four;
      var ended := t.value.Run(Raw(ends[i]));
      expect ended.Failure? && (ended.error.WrongStatement? || ends[i][..2] == "DO"), (ends[i], ended);
      var undone := t.value.Finish(false);
      expect undone.Success?, (i, undone);
    }
    PastTheGuard(db);
    var t := db.Begin();
    expect t.Success?, t.error;
    var back := ["SAVEPOINT here", "INSERT INTO suite_loose VALUES (4)", "ROLLBACK TO SAVEPOINT here"];
    for i := 0 to |back| {
      var done := t.value.Run(Raw(back[i]));
      expect done.Success?, (i, done);
    }
    var finished := t.value.Finish(true);
    expect finished.Success?, finished;
    var rows := Count(db, From(Loose()));
    expect rows == Success(3), rows;
    var dropped := db.Run(Raw("DROP TABLE suite_loose"));
    expect dropped.Success?, dropped;
  }

  // What no words tell: a routine of MySQL that ends the transaction. It cannot be undone, but it is not silent, and the connection does not go
  // to somebody else. In PostgreSQL a procedure cannot do that, and SQLite has none.
  method PastTheGuard(db: Database)
    decreases *
  {
    if db.Dialect().Sqlite? {
      var cleaned := db.Run(Raw("VACUUM"));   // has a transaction of its own
      expect cleaned.Success?, cleaned;
      cleaned := db.Run(Raw("VACUUM; BEGIN"));
      expect cleaned.Failure? && cleaned.error.WrongStatement?, cleaned;
      // An error that ends the transaction is still the one to tell.
      var t := db.Begin();
      expect t.Success?, t.error;
      var six := t.value.Run(InsertOnly(Loose(), 6));
      expect six == Success(1), six;
      var twice := t.value.Run(Raw("INSERT OR ROLLBACK INTO suite_loose VALUES (6)"));
      expect twice.Failure? && twice.error.Duplicate?, twice;
      var finished := t.value.Finish(false);
      expect finished.Success?, finished;
    }
    if !db.Dialect().MySql? { return; }
    // Transactions that are left open, on a Database.
    var open := ["-- x\rSELECT 1\nBEGIN", "CREATE TABLE IF NOT EXISTS suite_open (id INT); START TRANSACTION; -- function", "CALL suite_open()", "CALL suite_off()",
                 "CREATE PROCEDURE suite_f() SELECT 1; BEGIN"];
    var before := ["DROP PROCEDURE IF EXISTS suite_open", "DROP PROCEDURE IF EXISTS suite_off", "DROP PROCEDURE IF EXISTS suite_f",
                   "CREATE PROCEDURE suite_open() BEGIN START TRANSACTION; INSERT INTO suite_loose VALUES (7); END",
                   "/* x */ CREATE DEFINER = CURRENT_USER PROCEDURE suite_off() BEGIN SET autocommit = 0; END"];
    for i := 0 to |before| {
      var done := db.Run(Raw(before[i]));
      expect done.Success?, (before[i], done);
    }
    for i := 0 to |open| {
      var left := db.Run(Raw(open[i]));
      expect left.Failure? && left.error.WrongStatement?, (open[i], left);
    }
    var t := db.Begin();
    expect t.Success?, t.error;
    var off := t.value.Run(Raw("CALL suite_off()"));
    var _ := t.value.Finish(true);
    var settings := db.Rows(Raw("SELECT @@autocommit"));
    expect settings == Success([[Int(1)]]), settings;
    for i := 0 to 3 { var _ := db.Run(Raw(before[i])); }
    var made := db.Run(Raw("DROP PROCEDURE IF EXISTS suite_ends"));
    expect made.Success?, made;
    made := db.Run(Raw("CREATE PROCEDURE suite_ends() BEGIN COMMIT; START TRANSACTION; END"));
    expect made.Success?, made;
    for i := 0 to 3 {
      var t := db.Begin();
      expect t.Success?, t.error;
      var four := t.value.Run(InsertOnly(Loose(), 6 + i));
      expect four == Success(1), four;
      var called := t.value.Run(Raw("CALL suite_ends()"));
      expect called.Success?, called;
      // The last time with an error behind it, which must not hide it.
      var more := t.value.Run(InsertOnly(Loose(), if i == 2 then 6 else 5));
      expect more.Success? == (i != 2), more;
      var finished := t.value.Finish(i == 0);
      expect finished.Failure? && finished.error.WrongStatement?, (i, finished);
    }
    var five := Count(db, From(Loose()).Where(Loose_.Is(5)));
    expect five == Success(0), five;
    var gone := db.Run(Raw("DELETE FROM suite_loose WHERE a > 5"));
    expect gone == Success(3), gone;
    made := db.Run(Raw("DROP PROCEDURE suite_ends"));
    expect made.Success?, made;
  }

  // Mistakes of a program: they have an error of their own, and leave nothing behind.
  method Mistakes(db: Database)
    decreases *
  {
    var alone := ["BEGIN", " begin;", "COMMIT", "ROLLBACK", "START TRANSACTION", "SAVEPOINT s", "/* x */ BEGIN", " ;BEGIN", "-- x\nBEGIN",
                  "SELECT 1; BEGIN", "SELECT 1; SAVEPOINT s"];
    for i := 0 to |alone| {
      var r := db.Run(Raw(alone[i]));
      expect r.Failure? && r.error.WrongStatement?, (i, r);
      var rows := db.Rows(Raw(alone[i]));
      expect rows.Failure? && rows.error.WrongStatement?, (i, rows);
    }
    var r := db.Run(Raw("SELECT 1 \0 SELECT 2"));
    expect r.Failure? && (r.error.WrongStatement? || db.Dialect().MySql?), r;
    // Nobody gave the value.
    r := db.Run(Raw("INSERT INTO suite_settings (\"key\", value) VALUES ('a', " + (if db.Dialect().Postgres? then "$1" else "?") + ")"));
    expect r.Failure? && !r.error.NoConnection?, r;
    expect Describe(Closed) != "the database is closed";
  }

  // A key has 255 characters at most in MySQL, which cuts spaces that are too many off without a word.
  method LongKeys(db: Database)
    decreases *
  {
    var short := seq(250, _ => 'x');
    var full := short + seq(5, _ => ' ');
    var long := [short + seq(6, _ => ' '), short + seq(20, _ => ' '), short + seq(7, _ => 'x')];
    var first := InsertAll(db, Settings(), [(full, 1)]);
    expect first.Success?, first;
    var found := First(db, From(Settings()).Where(Key_.Is(full)));
    expect found == Success(Some((full, 1))), found;
    for i := 0 to |long| {
      var added := InsertAll(db, Settings(), [(long[i], 2)]);
      var saved := Save(db, Settings(), (long[i], 3));
      var t := db.Begin();
      expect t.Success?, t.error;
      var changed := Change(t.value, Settings(), [Key_.To(long[i])], Key_.Is(full));
      var _ := t.value.Finish(false);
      if db.Dialect().MySql? {
        expect added.Failure? && added.error.NotAccepted?, (i, added);
        expect saved.Failure? && saved.error.NotAccepted?, (i, saved);
        expect changed.Failure? && changed.error.NotAccepted?, (i, changed);
      } else {
        expect added.Success? && saved.Success?, (i, added, saved);
        expect changed.Failure? && changed.error.Duplicate?, (i, changed);
      }
    }
    var gone := Delete(db, Settings(), Key_.StartsWith(short));
    expect gone == Success(if db.Dialect().MySql? then 1 else 1 + |long|), gone;
  }

  // Characters that a database reads in its own way must not find more rows than they should.
  method OddTexts(db: Database)
    decreases *
  {
    var added := InsertAll(db, Settings(), [("odd one", 1), ("odd \U{FFFE}", 2)]);
    expect added.Success?, added;
    var odd := ["\U{FFFF}", "odd \U{FFFD}", "\0", "odd\0", "\0one"];
    for i := 0 to |odd| {
      // PostgreSQL has no U+0000, so there it is an error.
      var n := Delete(db, Settings(), Key_.Contains(odd[i]));
      expect n == Success(0) || (db.Dialect().Postgres? && n.Failure? && n.error.NotAccepted?), (i, n);
      n := Delete(db, Settings(), Key_.StartsWith(odd[i]));
      expect n == Success(0) || (db.Dialect().Postgres? && n.Failure? && n.error.NotAccepted?), (i, n);
    }
    var none := Delete(db, Settings(), Like(Key_.ref, "%\0%"));
    expect none.Failure? || none.value == 0, none;
    none := Delete(db, Settings(), Not(Like(Key_.ref, "%\0%")).AndAlso(Key_.Is("nobody")));
    expect none.Failure? || none.value == 0, none;
    var one := Delete(db, Settings(), Key_.Contains("\U{FFFE}"));
    expect one == Success(1), one;
    one := Delete(db, Settings(), Key_.StartsWith("ODD "));
    expect one == Success(1), one;
  }

  method All_(db: Database)
    decreases *
  {
    Migrations(db);
    SameEverywhere(db);
    Mistakes(db);
    LongKeys(db);
    OddTexts(db);
    Rows(db);
    Queries(db);
    Measures(db);
    Cursors(db);
    Nothing(db);
    Keys(db);
    Equality(db);
    ManyStatements(db);
    Saving(db);
    Transactions(db);
    Conflicts(db);
    Values(db);
    Fresh(db);
    db.Close();
    var closed := db.Run(Raw("SELECT 1"));
    expect closed == Failure(Closed), closed;
  }
}
