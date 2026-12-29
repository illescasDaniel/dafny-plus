// Plus.Db: works with a database: runs queries and statements, alone or together in a transaction, and
// brings its tables up to date. Open one with Plus.Sqlite, Plus.Postgres or Plus.Mysql.
//
//   var db :- Sqlite.Open("notes.db");
//   var _ :- Migrate(db, Migrations());
//   var note :- Insert(db, Notes(), Note(0, "Buy milk"));
//   var found :- All(db, From(Notes()).Where(Title().Contains("milk")));
//
// Everything here can be used from several threads at once, except one Transaction or one Cursor.
module Plus.Db {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import Text
  import Clock
  import Random

  // Messages are from the database: good for a log, not for the users of a program.
  datatype Error =
    // There already is a row with this value in a Unique or Key column.
    | Duplicate(message: string)
    // It refers to a row that does not exist, or others still refer to the row to be deleted.
    | BrokenReference(message: string)
    // NULL where a value is needed, or a value that the table does not accept.
    | NotAccepted(message: string)
    // The database does not understand the statement: a table or column does not exist, or wrong SQL.
    | WrongStatement(message: string)
    // A number that does not fit into 64 bits.
    | OutOfRange(message: string)
    // The row is not one that the program expects.
    | WrongData(error: ReadError)
    // Something else changed the same data at the same time. Trying again helps: Transact does.
    | Conflict(message: string)
    | Timeout(message: string)
    // The database cannot be reached or opened.
    | NoConnection(message: string)
    // Close or Finish was called before.
    | Closed
    // The migrations are not the ones that were used on this database.
    | WrongMigrations(message: string)
    // For the program's own reasons not to go on with a transaction.
    | Refused(message: string)
    | Other(message: string)

  // In words, for a log: it can say more than a client of the program should know.
  function Describe(error: Error): string {
    match error
    case Closed => "it is closed already: the database, the transaction or the cursor"
    case WrongData(WrongValue(column, _)) => "a value in the column " + column + " is not one that is expected"
    case WrongData(WrongLength(_, _)) => "a row of another length than expected"
    case Duplicate(m) => m case BrokenReference(m) => m case NotAccepted(m) => m case WrongStatement(m) => m
    case OutOfRange(m) => m case Conflict(m) => m case Timeout(m) => m case NoConnection(m) => m
    case WrongMigrations(m) => m case Refused(m) => m case Other(m) => m
  }

  // Where statements run: a Database, each on its own; or a Transaction, all or none.
  trait {:termination false} Session extends object {
    function Dialect(): Dialect

    // Runs one statement and returns how many rows it added, changed or deleted. Not for BEGIN, COMMIT and
    // the like: that is what Begin and Finish are for.
    method Run(statement: Statement) returns (r: Result<nat, Error>)

    // Runs a statement and returns all its rows.
    method Rows(statement: Statement) returns (r: Result<seq<seq<Value>>, Error>)

    // Runs a statement and returns its rows little by little. See Read, which knows the type of the rows.
    method Open(statement: Statement) returns (r: Result<Reader, Error>)
  }

  // The rows of a statement that is still running. It needs a Close, unless Take came to the end or failed.
  class {:extern} Reader {
    // The next rows, `most` at most; none at all when there are no more.
    method {:extern} Take(most: nat) returns (r: Result<seq<seq<Value>>, Error>)

    // No more rows are needed. Take fails with Closed from now on; a second Close does nothing.
    method {:extern} Close()
  }

  // A database with its connections: as many as are needed at the same time. They stay open for later use.
  class {:extern} Database extends Session {
    function {:extern} Dialect(): Dialect

    method {:extern} Run(statement: Statement) returns (r: Result<nat, Error>)

    method {:extern} Rows(statement: Statement) returns (r: Result<seq<seq<Value>>, Error>)

    method {:extern} Open(statement: Statement) returns (r: Result<Reader, Error>)

    // Starts a transaction; it needs a Finish. Transact is the easier way.
    // Patient: waits for others, and lets its statements run, for as long as it takes. Otherwise there is a
    // Timeout after some seconds.
    method {:extern} Begin(patient: bool := false) returns (r: Result<Transaction, Error>)

    // A connection for one user, as Migrate needs it; without limits to waiting, and it needs a Finish. In MySQL
    // it is not a transaction: every statement takes effect on its own. Elsewhere it is Begin(patient := true).
    method {:extern} Connect() returns (r: Result<Transaction, Error>)

    // Does the job in a transaction, and keeps its changes if Do says so. When this fails, nothing was kept.
    // Where only one can write at a time, as in SQLite, jobs that would have to wait for each other share a transaction,
    // one after the other, each of them kept or forgotten on its own. That is many times faster than taking turns.
    method {:extern} Perform(job: Job) returns (r: Result<(), Error>)
      modifies job
      decreases *

    // Closes the connections that nobody uses, and the others when they are done.
    method {:extern} Close()
  }

  // What to do in a transaction, for Database.Perform. Do may run several times and on any thread, and only the last time counts: it starts
  // from the beginning each time, changes nothing but the database and this object, waits for nothing else, and leaves
  // Finish to Perform. Plus.Plans has such jobs; for anything else there is Transact.
  trait {:termination false} Job extends object {
    method Do(transaction: Transaction) returns (keep: bool)
      modifies this
      decreases *
  }

  // Statements that take effect together, in Finish(true), or not at all. The others do not see them before.
  // For one thread at a time. While a Reader is open here, everything else but Finish fails with Other.
  class {:extern} Transaction extends Session {
    function {:extern} Dialect(): Dialect

    method {:extern} Run(statement: Statement) returns (r: Result<nat, Error>)

    method {:extern} Rows(statement: Statement) returns (r: Result<seq<seq<Value>>, Error>)

    method {:extern} Open(statement: Statement) returns (r: Result<Reader, Error>)

    // Keeps the changes, or forgets them. Closes a Reader that is still open. A second Finish does nothing but fail with Closed.
    method {:extern} Finish(keep: bool) returns (r: Result<(), Error>)
  }

  // ---------------------------------------------------------------- transactions

  // What to do in a transaction. For Transact, which may run it several times: Do should change nothing
  // but the database.
  trait {:termination false} Work<T> extends object {
    method Do(session: Session) returns (r: Result<T, Error>)
      decreases *
  }

  // Runs `work` in a transaction. Its changes are kept when it succeeds and forgotten when it fails.
  // Starts again after a Conflict, `attempts` times in all and not after LongestTrying, each time after a pause: see PauseAfter.
  method Transact<T>(db: Database, work: Work<T>, attempts: nat := Attempts) returns (r: Result<T, Error>)
    decreases *
  {
    var first := Clock.MonotonicNanoseconds();
    var left, pause := attempts, FirstPause;
    while true
      decreases *
    {
      var started := Clock.MonotonicNanoseconds();
      r := Try(db, work);
      if left <= 1 || r.Success? || !r.error.Conflict? {
        return;
      }
      var late := IsLate(first);
      if late { return; }
      pause := PauseAfter(started, pause);
      left := left - 1;
    }
  }

  // How often a transaction is tried when others get in its way.
  const Attempts: nat := 10
  const FirstPause: nat := 10

  // After this many milliseconds nothing is tried again: whoever waits for the answer has waited long enough.
  const LongestTrying: nat := 10_000

  // Milliseconds since then, on the clock of MonotonicNanoseconds.
  method Since(started: nat) returns (milliseconds: nat) {
    var now := Clock.MonotonicNanoseconds();
    return if now > started then (now - started) / 1_000_000 else 0;
  }

  method IsLate(first: nat) returns (late: bool) {
    var trying := Since(first);
    return trying >= LongestTrying;
  }

  // Waits before the next attempt: those who got in each other's way would do so again if they all started at once. How long is up to
  // chance, from nothing to `pause` milliseconds, or to as long as the attempt took when that is more: on a slow database the others take
  // that long as well. Never more than a second. Returns twice that limit, for the next time.
  method PauseAfter(started: nat, pause: nat) returns (next: nat) {
    var took := Since(started);
    var longest := if took > pause then took else pause;
    var limit := if longest > 1000 then 1000 else longest;
    var milliseconds := Random.Below(limit + 1);
    Clock.Sleep(milliseconds);
    return 2 * limit;
  }

  method Try<T>(db: Database, work: Work<T>) returns (r: Result<T, Error>)
    decreases *
  {
    var transaction :- db.Begin();
    r := work.Do(transaction);
    var finished := transaction.Finish(r.Success?);
    // A statement that ended the transaction matters more than why the work failed: something was kept.
    if finished.Failure? && (r.Success? || finished.error.WrongStatement?) {
      r := Failure(finished.error);
    }
  }

  // ---------------------------------------------------------------- reading

  function ReadRows<T>(rows: seq<seq<Value>>, read: seq<Value> -> Result<T, ReadError>): Result<seq<T>, Error> {
    if |rows| == 0 then Success([])
    else
      match read(rows[0])
      case Failure(error) => Failure(WrongData(error))
      case Success(x) =>
        var rest :- ReadRows(rows[1..], read);
        Success([x] + rest)
  } by method {
    ghost var result := ReadRows(rows, read);
    var all: seq<T> := [];
    assert rows[0..] == rows;
    for i := 0 to |rows|
      invariant ReadRows(rows[i..], read).Success? ==>
        result.Success? && result.value == all + ReadRows(rows[i..], read).value
      invariant ReadRows(rows[i..], read).Failure? ==> result == ReadRows(rows[i..], read)
    {
      ghost var rest := rows[i..];
      assert rest[0] == rows[i] && rest[1..] == rows[i + 1..];
      var next := read(rows[i]);
      if next.Failure? {
        assert ReadRows(rest, read) == Failure(WrongData(next.error));
        return Failure(WrongData(next.error));
      }
      all := all + [next.value];
    }
    assert rows[|rows|..] == [];
    assert ReadRows(rows[|rows|..], read) == Success([]);
    assert all + [] == all;
    return Success(all);
  }

  // All rows of the query. For a large table, see Read.
  method All<T>(session: Session, query: Query<T>) returns (r: Result<seq<T>, Error>)
    ensures r.Success? && query.limit.Some? ==> |r.value| <= query.limit.value
  {
    var rows :- session.Rows(SelectStatement(query));
    var values :- ReadRows(rows, query.read);
    // The database keeps to the limit; this makes it certain.
    return Success(if query.limit.Some? && |values| > query.limit.value then values[..query.limit.value] else values);
  }

  // The rows of a query, read little by little: there are never more of them in memory than Next returns.
  //
  //   var tasks :- Read(db, From(Tasks()));
  //   while true decreases * {
  //     var some :- tasks.Next();
  //     if some == [] { break; }
  //     ...
  //   }
  class Cursor<T> {
    const reader: Reader
    const read: seq<Value> -> Result<T, ReadError>

    constructor (reader: Reader, read: seq<Value> -> Result<T, ReadError>) {
      this.reader, this.read := reader, read;
    }

    // The next rows, `most` at most; none at all when there are no more. The cursor is closed then, and also
    // after an error.
    method Next(most: nat := 1000) returns (r: Result<seq<T>, Error>)
      requires most > 0
      ensures r.Success? ==> |r.value| <= most
    {
      var rows :- reader.Take(most);
      var values := ReadRows(rows, read);
      if values.Failure? {
        reader.Close();
        return Failure(values.error);
      }
      return Success(if |values.value| > most then values.value[..most] else values.value);
    }

    // For a cursor that is not read to its end.
    method Close() {
      reader.Close();
    }
  }

  // Starts reading a query little by little. On a Database, the cursor has a connection of its own until it is
  // closed. In a Transaction nothing else can be done meanwhile.
  method Read<T>(session: Session, query: Query<T>) returns (r: Result<Cursor<T>, Error>)
    ensures r.Success? ==> fresh(r.value)
  {
    var reader :- session.Open(SelectStatement(query));
    var cursor := new Cursor(reader, query.read);
    return Success(cursor);
  }

  // The first row, if any.
  method First<T>(session: Session, query: Query<T>) returns (r: Result<Option<T>, Error>) {
    var rows :- All(session, if query.limit == Some(0) then query else query.Limit(1));
    return Success(if rows == [] then None else Some(rows[0]));
  }

  // How many rows there are, whatever the limit and the offset: for "page 2 of 7".
  method Count<T>(session: Session, query: Query<T>) returns (r: Result<nat, Error>) {
    r := Number(session, CountStatement(query));
  }

  // Is there any row, whatever the limit and the offset?
  method Exists<T>(session: Session, query: Query<T>) returns (r: Result<bool, Error>) {
    var found :- session.Rows(ExistsStatement(query));
    return Success(found != []);
  }

  // One row when there is any, else none.
  function ExistsStatement<T>(query: Query<T>): Statement {
    SelectStatement(query.(columns := [Raw("1")], order := [], limit := Some(1), offset := 0))
  }

  // A measure of all rows of the query, whatever the limit and the offset:
  // Measured(db, From(Sales()).Where(Day.Is(today)), Together(CountRows(), SumOf(Price))).
  method Measured<A, M>(session: Session, query: Query<A>, measure: Measure<M>) returns (r: Result<M, Error>)
    requires query.groups == []
  {
    var rows :- session.Rows(MeasureStatement(query, measure));
    var values :- ReadRows(rows, measure.read);
    return if |values| == 1 then Success(values[0]) else Failure(WrongData(WrongLength(1, |values|)));
  }

  method Number(session: Session, statement: Statement) returns (r: Result<nat, Error>) {
    var rows :- session.Rows(statement);
    var numbers :- ReadRows(rows, CountRows().read);
    return if |numbers| == 1 then Success(numbers[0]) else Failure(WrongData(WrongLength(1, |numbers|)));
  }

  // ---------------------------------------------------------------- changing

  // Adds a row and returns it as it is in the table: with its number, when that is generated.
  method Insert<Row>(session: Session, table: Table<Row>, row: Row) returns (r: Result<Row, Error>) {
    if session.Dialect().MySql? {
      if session is Database {
        // So that nobody changes the row before it is read.
        var transaction :- (session as Database).Begin();
        r := InsertThenRead(transaction, table, row);
        var finished := transaction.Finish(r.Success?);
        if r.Success? && finished.Failure? {
          r := Failure(finished.error);
        }
      } else {
        r := InsertThenRead(session, table, row);
      }
      return;
    }
    var rows :- session.Rows(InsertStatement(table, row));
    r := OnlyRow(rows, table);
  }

  function OnlyRow<Row>(rows: seq<seq<Value>>, table: Table<Row>): Result<Row, Error> {
    var read :- ReadRows(rows, table.fields.read);
    if |read| == 1 then Success(read[0]) else Failure(WrongData(WrongLength(1, |read|)))
  }

  // Insert for MySQL. Both statements need the same connection.
  method InsertThenRead<Row>(session: Session, table: Table<Row>, row: Row) returns (r: Result<Row, Error>) {
    var _ :- session.Run(InsertOnly(table, row));
    // Without a key there is no way to find the row again: what was written is what is there.
    var rows := [table.fields.write(row)];
    if HasKey(table) {
      rows :- session.Rows(SelectStatement(InsertedRow(table, row)));
    }
    r := OnlyRow(rows, table);
  }

  // How many rows go into one statement: databases limit the number of values.
  function RowsAtOnce(columns: nat): nat
    ensures RowsAtOnce(columns) > 0
  {
    if columns == 0 || columns > 10000 then 1 else if columns < 60 then 500 else 30000 / columns
  }

  // The library for SQLite looks for the place of each value among those before it: with many in a statement, that is most of the work.
  function FewRows(rows: nat, columns: nat): (r: nat)
    requires rows > 0
    ensures 0 < r <= rows
  {
    var few := if columns == 0 || columns > 128 then 1 else 128 / columns;
    if few < rows then few else rows
  }

  function RowsInOneInsert<Row>(table: Table<Row>): nat
    ensures RowsInOneInsert(table) > 0
  {
    if forall c <- table.fields.columns :: c.rules.generated then 1 else RowsAtOnce(|table.fields.columns|)
  }

  // Adds many rows, much faster than one by one. In a Transaction it is all or none.
  method InsertAll<Row>(session: Session, table: Table<Row>, rows: seq<Row>) returns (r: Result<(), Error>) {
    var size := RowsInOneInsert(table);
    if session.Dialect().Sqlite? { size := FewRows(size, |table.fields.columns|); }
    var i := 0;
    while i < |rows|
      invariant i <= |rows|
    {
      var end := if |rows| - i <= size then |rows| else i + size;
      var _ :- session.Run(InsertAllStatement(table, rows[i..end]));
      i := end;
    }
    return Success(());
  }

  // Replaces the row that has the same key. False if there is none.
  method Update<Row>(session: Session, table: Table<Row>, row: Row) returns (r: Result<bool, Error>) {
    var changed :- session.Run(UpdateStatement(table, row));
    return Success(changed > 0);
  }

  // Adds a row, or replaces the one with the same key. For keys that the program chooses, not for
  // generated ones: databases do not see that such a number is taken, and give it to another row later.
  // Without a key there is nothing to go by: that is a WrongStatement.
  method Save<Row>(session: Session, table: Table<Row>, row: Row) returns (r: Result<(), Error>) {
    if !HasKey(table) {
      return Failure(WrongStatement("Save needs a table with a key: " + table.name));
    }
    if !session.Dialect().MySql? {
      var _ :- session.Run(SaveStatement(table, row));
      return Success(());
    }
    var changed :- session.Run(UpdateStatement(table, row));
    if changed > 0 {
      return Success(());
    }
    var added := session.Run(InsertExactly(table, row));
    if added.Failure? {
      if added.error.Duplicate? {
        // Somebody else was faster and added the row in the meantime. If not, the duplicate is in another column.
        var again := session.Run(UpdateStatement(table, row));
        if again.Success? && again.value > 0 {
          return Success(());
        }
      }
      return Failure(added.error);
    }
    return Success(());
  }

  // Changes columns in every row for which `condition` is true. Returns how many.
  method Change<Row>(session: Session, table: Table<Row>, changes: seq<Assignment>, condition: Condition)
    returns (r: Result<nat, Error>)
  {
    if changes == [] {
      return Success(0);
    }
    r := session.Run(ChangeStatement(table, changes, condition));
  }

  // Deletes every row for which `condition` is true. Returns how many.
  method Delete<Row>(session: Session, table: Table<Row>, condition: Condition) returns (r: Result<nat, Error>) {
    r := session.Run(DeleteStatement(table, condition));
  }

  // ---------------------------------------------------------------- migrations

  // A step in the history of a database: [CreateStatement(Notes())], for example. Once it was used
  // anywhere, leave it as it is and add another one.
  datatype Migration = Migration(name: string, statements: seq<Statement>)
  {
    // What the database remembers of it.
    function Mark(dialect: Dialect): (string, string) {
      (name, Text.Join(StatementTexts(statements, dialect), ";\n"))
    }
  }

  function StatementTexts(statements: seq<Statement>, dialect: Dialect): seq<string> {
    seq(|statements|, i requires 0 <= i < |statements| => ToText(statements[i], dialect))
  }

  function Marks(migrations: seq<Migration>, dialect: Dialect): seq<(string, string)> {
    seq(|migrations|, i requires 0 <= i < |migrations| => migrations[i].Mark(dialect))
  }

  function Names(migrations: seq<Migration>): seq<string> {
    seq(|migrations|, i requires 0 <= i < |migrations| => migrations[i].name)
  }

  // Those that are still to do, given the marks of those that were done.
  function Pending(migrations: seq<Migration>, done: seq<(string, string)>, dialect: Dialect)
    : (r: Result<seq<Migration>, Error>)
    // Nothing is left out, repeated, changed or done in another order.
    ensures r.Success? ==> done + Marks(r.value, dialect) == Marks(migrations, dialect)
    ensures r.Failure? ==> !(done <= Marks(migrations, dialect))
  {
    var marks := Marks(migrations, dialect);
    if done <= marks then
      assert done + Marks(migrations[|done|..], dialect) == marks;
      Success(migrations[|done|..])
    else Failure(WrongMigrations(Difference(marks, done)))
  }

  function Difference(marks: seq<(string, string)>, done: seq<(string, string)>): string {
    if |marks| == 0 || |done| == 0 then "the database has migrations that this program does not know"
    else if marks[0] == done[0] then Difference(marks[1..], done[1..])
    else if marks[0].0 == done[0].0 then
      "migration \"" + done[0].0 + "\" was changed after it was used on this database: leave it as it was, and add another one"
    else "the database has migration \"" + done[0].0 + "\" where this program has \"" + marks[0].0 + "\""
  }

  const MigrationNumber := Col("plus_migrations", "number", Ints()).Key()
  const MigrationName := Col("plus_migrations", "name", Texts()).Unique()
  const MigrationSql := Col("plus_migrations", "sql", Texts())

  function DoneMigrations(): Table<(int, string, string)> {
    Table3("plus_migrations",
      MigrationNumber.From((row: (int, string, string)) => row.0),
      MigrationName.From((row: (int, string, string)) => row.1),
      MigrationSql.From((row: (int, string, string)) => row.2),
      make := (number, name, sql) => (number, name, sql))
  }

  // Runs the migrations that this database has not seen, all together or none, and returns their names.
  // Safe when several programs start at the same time: one does it, and the others wait.
  //
  // MySQL cannot take back a change of tables. There, what was done before a failure stays and is remembered, and
  // the next Migrate goes on with the statement that failed.
  method Migrate(db: Database, migrations: seq<Migration>) returns (r: Result<seq<string>, Error>) {
    if db.Dialect().MySql? {
      var connection :- db.Connect();
      r := MigrateInSteps(connection, migrations);
      var finished := connection.Finish(r.Success?);
      if r.Success? && finished.Failure? {
        r := Failure(finished.error);
      }
      return;
    }
    var transaction :- db.Begin(patient := true);
    r := MigrateIn(transaction, migrations);
    var finished := transaction.Finish(r.Success?);
    if r.Success? && finished.Failure? {
      r := Failure(finished.error);
    }
  }

  // The part of Migrate that is in the transaction: `session` must be one that has just begun.
  method MigrateIn(session: Session, migrations: seq<Migration>) returns (r: Result<seq<string>, Error>) {
    var dialect := session.Dialect();
    if dialect.Postgres? {
      // So that this transaction sees what others did while it waited for the lock.
      var _ :- session.Run(Raw("SET TRANSACTION ISOLATION LEVEL READ COMMITTED"));
      // Until the end of the transaction. The number is nothing but a name.
      var _ :- session.Run(Raw("SELECT pg_advisory_xact_lock(7596818462711)"));
    }
    var _ :- session.Run(Raw("CREATE TABLE IF NOT EXISTS plus_migrations "
                             + "(number BIGINT NOT NULL PRIMARY KEY, name TEXT NOT NULL UNIQUE, sql TEXT NOT NULL)"));
    var done :- All(session, From(DoneMigrations()).OrderBy(MigrationNumber.Ascending()));
    var pending :- Pending(migrations, seq(|done|, i requires 0 <= i < |done| => (done[i].1, done[i].2)), dialect);
    for i := 0 to |pending| {
      for j := 0 to |pending[i].statements| {
        var _ :- session.Run(pending[i].statements[j]);
      }
      var mark := pending[i].Mark(dialect);
      var _ :- session.Run(InsertOnly(DoneMigrations(), (|done| + i, mark.0, mark.1)));
    }
    return Success(Names(pending));
  }

  // ---------------------------------------------------------------- migrations in MySQL

  const StepMigration := Col("plus_migration_steps", "migration", Ints()).Key()
  const StepNumber := Col("plus_migration_steps", "number", Ints()).Key()
  const StepSql := Col("plus_migration_steps", "sql", Texts())

  // The statements that were run of a migration that is not complete.
  function DoneSteps(): Table<(int, int, string)> {
    Table3("plus_migration_steps",
      StepMigration.From((row: (int, int, string)) => row.0),
      StepNumber.From((row: (int, int, string)) => row.1),
      StepSql.From((row: (int, int, string)) => row.2),
      make := (migration, number, sql) => (migration, number, sql))
  }

  // The statements of a migration that are still to run, given the texts of those that were.
  function StepsLeft(migration: Migration, done: seq<string>, dialect: Dialect): (r: Result<seq<Statement>, Error>)
    // Nothing is left out, repeated, changed or done in another order.
    ensures r.Success? ==> done + StatementTexts(r.value, dialect) == StatementTexts(migration.statements, dialect)
  {
    var texts := StatementTexts(migration.statements, dialect);
    if done <= texts then
      assert done + StatementTexts(migration.statements[|done|..], dialect) == texts;
      Success(migration.statements[|done|..])
    else
      Failure(WrongMigrations("part of a migration was used on this database, and it is not the beginning of \"" + migration.name
                              + "\": leave the statements that were run as they were"))
  }

  // The part of Migrate that has one connection.
  method MigrateInSteps(session: Session, migrations: seq<Migration>) returns (r: Result<seq<string>, Error>) {
    var dialect := session.Dialect();
    // Until the end of the connection. The name is for this database only: the server has one set of locks.
    var locked :- session.Rows(Raw("SELECT GET_LOCK(CONCAT('plus_', SHA1(DATABASE())), -1)"));
    if locked != [[Int(1)]] {
      return Failure(Timeout("no lock for the migrations"));
    }
    var end := ") ENGINE = InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin";
    var _ :- session.Run(Raw("CREATE TABLE IF NOT EXISTS plus_migrations (number BIGINT NOT NULL PRIMARY KEY, "
                             + "name VARCHAR(255) NOT NULL UNIQUE, \"sql\" LONGTEXT NOT NULL" + end));
    var _ :- session.Run(Raw("CREATE TABLE IF NOT EXISTS plus_migration_steps (migration BIGINT NOT NULL, "
                             + "number BIGINT NOT NULL, \"sql\" LONGTEXT NOT NULL, PRIMARY KEY (migration, number)" + end));
    var done :- All(session, From(DoneMigrations()).OrderBy(MigrationNumber.Ascending()));
    var pending :- Pending(migrations, seq(|done|, i requires 0 <= i < |done| => (done[i].1, done[i].2)), dialect);
    for i := 0 to |pending| {
      var number := |done| + i;
      var steps :- All(session, From(DoneSteps()).Where(StepMigration.Is(number)).OrderBy(StepNumber.Ascending()));
      var left :- StepsLeft(pending[i], seq(|steps|, j requires 0 <= j < |steps| => steps[j].2), dialect);
      for j := 0 to |left| {
        // A statement that changes rows is kept together with its step. One that changes tables ends the
        // transaction: if the program stops right after it, nobody knows that it was done.
        var _ :- session.Run(Raw("START TRANSACTION"));
        var _ :- session.Run(left[j]);
        var _ :- session.Run(InsertOnly(DoneSteps(), (number, |steps| + j, ToText(left[j], dialect))));
        var _ :- session.Run(Raw("COMMIT"));
      }
      var mark := pending[i].Mark(dialect);
      var _ :- session.Run(Raw("START TRANSACTION"));
      var _ :- session.Run(InsertOnly(DoneMigrations(), (number, mark.0, mark.1)));
      var _ :- session.Run(DeleteStatement(DoneSteps(), Always));
      var _ :- session.Run(Raw("COMMIT"));
    }
    return Success(Names(pending));
  }
}
