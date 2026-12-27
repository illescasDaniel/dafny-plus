// Plus.Db: works with a database: runs queries and statements, alone or together in a transaction, and
// brings its tables up to date. Open one with Plus.Sqlite or Plus.Postgres.
//
//   var db :- Sqlite.Open("notes.db");
//   var _ :- Migrate(db, Migrations());
//   var note :- Insert(db, Notes(), Note(0, "Buy milk"));
//   var found :- All(db, From(Notes()).Where(Title().Contains("milk")));
//
// Everything here can be used from several threads at once, except one Transaction.
module Plus.Db {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import Text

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

  // Where statements run: a Database, each on its own; or a Transaction, all or none.
  trait {:termination false} Session extends object {
    function Dialect(): Dialect

    // Runs one statement and returns how many rows it added, changed or deleted. Not for BEGIN, COMMIT and
    // the like: that is what Begin and Finish are for.
    method Run(statement: Statement) returns (r: Result<nat, Error>)

    // Runs a statement and returns all its rows.
    method Rows(statement: Statement) returns (r: Result<seq<seq<Value>>, Error>)
  }

  // A database with its connections: as many as are needed at the same time. They stay open for later use.
  class {:extern} Database extends Session {
    function {:extern} Dialect(): Dialect

    method {:extern} Run(statement: Statement) returns (r: Result<nat, Error>)

    method {:extern} Rows(statement: Statement) returns (r: Result<seq<seq<Value>>, Error>)

    // Starts a transaction; it needs a Finish. Transact is the easier way.
    // Patient: waits for others, and lets its statements run, for as long as it takes. Otherwise there is a
    // Timeout after some seconds.
    method {:extern} Begin(patient: bool := false) returns (r: Result<Transaction, Error>)

    // Closes the connections that nobody uses, and the others when they are done.
    method {:extern} Close()
  }

  // Statements that take effect together, in Finish(true), or not at all. The others do not see them before.
  // For one thread at a time.
  class {:extern} Transaction extends Session {
    function {:extern} Dialect(): Dialect

    method {:extern} Run(statement: Statement) returns (r: Result<nat, Error>)

    method {:extern} Rows(statement: Statement) returns (r: Result<seq<seq<Value>>, Error>)

    // Keeps the changes, or forgets them. A second Finish does nothing but fail with Closed.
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
  // Starts again after a Conflict, `attempts` times in all.
  method Transact<T>(db: Database, work: Work<T>, attempts: nat := 5) returns (r: Result<T, Error>)
    decreases *
  {
    var left := attempts;
    while true
      decreases *
    {
      r := Try(db, work);
      if left <= 1 || r.Success? || !r.error.Conflict? {
        return;
      }
      left := left - 1;
    }
  }

  method Try<T>(db: Database, work: Work<T>) returns (r: Result<T, Error>)
    decreases *
  {
    var transaction :- db.Begin();
    r := work.Do(transaction);
    var finished := transaction.Finish(r.Success?);
    if r.Success? && finished.Failure? {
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

  // All rows of the query. For a large table, read parts: with Limit, and Where after the last one.
  method All<T>(session: Session, query: Query<T>) returns (r: Result<seq<T>, Error>)
    ensures r.Success? && query.limit.Some? ==> |r.value| <= query.limit.value
  {
    var rows :- session.Rows(SelectStatement(query));
    var values :- ReadRows(rows, query.read);
    // The database keeps to the limit; this makes it certain.
    return Success(if query.limit.Some? && |values| > query.limit.value then values[..query.limit.value] else values);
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

  method Exists<T>(session: Session, query: Query<T>) returns (r: Result<bool, Error>) {
    var found :- session.Rows(SelectStatement(query.(columns := [Raw("1")], order := [], limit := Some(1))));
    return Success(found != []);
  }

  method Number(session: Session, statement: Statement) returns (r: Result<nat, Error>) {
    var rows :- session.Rows(statement);
    var numbers :- ReadRows(rows, (row: seq<Value>) => ReadColumn(row, "count", Nats().read));
    return if |numbers| == 1 then Success(numbers[0]) else Failure(WrongData(WrongLength(1, |numbers|)));
  }

  // ---------------------------------------------------------------- changing

  // Adds a row and returns it as it is in the table: with its number, when that is generated.
  method Insert<Row>(session: Session, table: Table<Row>, row: Row) returns (r: Result<Row, Error>) {
    var rows :- session.Rows(InsertStatement(table, row));
    var added :- ReadRows(rows, table.fields.read);
    return if |added| == 1 then Success(added[0]) else Failure(WrongData(WrongLength(1, |added|)));
  }

  // How many rows go into one statement: databases limit the number of values.
  function RowsAtOnce(columns: nat): nat
    ensures RowsAtOnce(columns) > 0
  {
    if columns == 0 || columns > 10000 then 1 else if columns < 60 then 500 else 30000 / columns
  }

  // Adds many rows, much faster than one by one. In a Transaction it is all or none.
  method InsertAll<Row>(session: Session, table: Table<Row>, rows: seq<Row>) returns (r: Result<(), Error>) {
    var generatedOnly := forall c <- table.fields.columns :: c.rules.generated;
    var size := if generatedOnly then 1 else RowsAtOnce(|table.fields.columns|);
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
  method Save<Row>(session: Session, table: Table<Row>, row: Row) returns (r: Result<(), Error>) {
    var _ :- session.Run(SaveStatement(table, row));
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
      (name, Text.Join(seq(|statements|, i requires 0 <= i < |statements| => ToText(statements[i], dialect)), ";\n"))
    }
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
    Table3("plus_migrations", MigrationNumber, MigrationName, MigrationSql,
           (n: int, name: string, sql: string) => (n, name, sql), (row: (int, string, string)) => row)
  }

  // Runs the migrations that this database has not seen, all together or none, and returns their names.
  // Safe when several programs start at the same time: one does it, and the others wait.
  method Migrate(db: Database, migrations: seq<Migration>) returns (r: Result<seq<string>, Error>) {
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
}
