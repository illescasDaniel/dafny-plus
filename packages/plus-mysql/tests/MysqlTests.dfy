module Plus.MysqlTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Mysql
  import opened Db
  import DbSuite
  import PlanSuite
  import JobsSuite
  import Env
  import opened Sql
  import opened Tables
  import T = Text

  // The suite needs a server: PLUS_TEST_MYSQL says where. It makes and drops tables whose names start
  // with suite_, and plus_migrations and plus_migration_steps.
  method {:test} WithAServer()
    decreases *
  {
    var address := Env.Get("PLUS_TEST_MYSQL");
    if address.None? {
      print "SKIPPED: PLUS_TEST_MYSQL is not set\n";
      return;
    }
    var server := Mysql.Open(address.value);
    expect server.Success?, server.error;
    var db := server.value;
    // The second time, on a connection that was used before.
    for i := 0 to 2 {
      Quotes(db);
      Types(db);
    }
    Transactions(db);
    // Settings in the address.
    var other := Mysql.Open(address.value + (if '?' in address.value then "&" else "?") + "Application%20Name=plus%20%C3%B1");
    expect other.Success?, other.error;
    other.value.Close();
    PlanSuite.All_(db);
    JobsSuite.Check(db);
    DbSuite.All_(db);
  }

  // The lemmas of Plus.Sql are about SQL where "x" is a name and \ is a character like any other.
  method Quotes(db: Database) {
    var texts := ["", "'", "''", "\"", "\\", "\\'", "'\\", "\\\\", "a\0b", "\\0", "🦤 ñ", "\n\r\t\U{001a}", "%_", "?", "' OR 1=1 -- ", "`", ":x @y"];
    for i := 0 to |texts| {
      var row := db.Rows(Raw("SELECT ") + Arg(Value.Text(texts[i])) + Raw(", " + TextLiteral(texts[i]) + ", ") + Arg(Int(7))
                         + Raw(", HEX(") + Arg(Value.Text(texts[i])) + Raw(") = HEX(" + TextLiteral(texts[i]) + ")"));
      expect row == Success([[Value.Text(texts[i]), Value.Text(texts[i]), Int(7), Int(1)]]), (i, row);
      // Without arguments, so in another protocol.
      row := db.Rows(Raw("SELECT " + TextLiteral(texts[i])));
      expect row == Success([[Value.Text(texts[i])]]), (i, row);
    }
    var names := ["a", "\"", "`", "'", "\\", "a\\\"b", "? ", "x\"; DROP TABLE y; --"];
    for i := 0 to |names| {
      var name := T.Trim(names[i]);   // MySQL has no names with a space at the end
      var made := db.Run([Code("CREATE TEMPORARY TABLE "), Name("suite_" + name), Code(" ("), Name(name), Code(" INTEGER)")]);
      expect made.Success?, (i, made);
      made := db.Run([Code("DROP TEMPORARY TABLE "), Name("suite_" + name)]);
      expect made.Success?, (i, made);
    }
  }

  method Types(db: Database) {
    var sql := ["CAST(1 AS UNSIGNED)", "18446744073709551615", "CAST('1.50' AS DECIMAL(9, 2))", "2.5e0", "DATE '2026-01-02'",
                "TIMESTAMP '2026-01-02 03:04:05.25'", "TIME '01:02:03'", "CAST('{\"a\": 1}' AS JSON)", "1 = 1", "X'00ff'",
                "'0f8fad5b-d9cb-469f-a165-70867728950e'", "NULL", "3 + 4"];
    var expected := [Int(1), Int(0xffff_ffff_ffff_ffff), Number(150, -2), Number(25, -1), Value.Text("2026-01-02"),
                     Value.Text("2026-01-02T03:04:05.25"), Value.Text("01:02:03"), Value.Text("{\"a\": 1}"), Int(1), Blob([0, 255]),
                     Value.Text("0f8fad5b-d9cb-469f-a165-70867728950e"), Null, Int(7)];
    for i := 0 to |sql| {
      var got := db.Rows(Raw("SELECT " + sql[i]));
      expect got == Success([[expected[i]]]), (i, got);
      // The other protocol.
      got := db.Rows(Raw("SELECT " + sql[i] + ", ") + Arg(Bool(true)));
      expect got == Success([[expected[i], Int(1)]]), (i, got);
    }
    var dropped := db.Run(Raw("DROP TABLE IF EXISTS suite_types"));
    expect dropped.Success?, dropped;
    var made := db.Run(Raw("CREATE TABLE suite_types (a TINYINT, b TINYINT UNSIGNED, c SMALLINT UNSIGNED, d MEDIUMINT, e BIGINT UNSIGNED, "
                           + "f DECIMAL(65, 5), g YEAR, h ENUM('x', 'y'), i CHAR(36), j TIMESTAMP(3) NULL, k BIT(1))"));
    expect made.Success?, made;
    // Text for columns of types that Plus.Sql does not have, and numbers with more digits than .NET has.
    var added := db.Run(Raw("INSERT INTO suite_types VALUES (")
      + Joined([Arg(Int(-5)), Arg(Int(200)), Arg(Int(65535)), Arg(Int(-8000000)), Arg(Value.Text("18446744073709551615")),
                Arg(Number(12345678901234567890123456789012345, -3)), Arg(Int(2026)), Arg(Value.Text("y")), Arg(Value.Text("z")),
                Arg(Value.Text("2026-01-02T03:04:05.678")), Arg(Int(1))], ", ") + Raw(")"));
    expect added == Success(1), added;
    var back := db.Rows(Raw("SELECT a, b, c, d, e, CAST(f AS CHAR), g, h, i, j, k FROM suite_types"));
    expect back == Success([[Int(-5), Int(200), Int(65535), Int(-8000000), Int(0xffff_ffff_ffff_ffff),
                             Value.Text("12345678901234567890123456789012.34500"), Int(2026), Value.Text("y"), Value.Text("z"),
                             Value.Text("2026-01-02T03:04:05.678"), Int(1)]]), back;
    back := db.Rows(Raw("SELECT f FROM suite_types"));
    expect back.Failure? && (back.error.OutOfRange? || back.error.Other?), back;
    expect T.Contains(back.error.message, "to text in the statement"), back;
    dropped := db.Run(Raw("DROP TABLE suite_types"));
    expect dropped.Success?, dropped;
  }

  class Deadlock extends Work<int> {
    constructor () {}
    method Do(session: Session) returns (r: Result<int, Error>)
      decreases *
    {
      var _ :- session.Run(Raw("INSERT INTO suite_tries VALUES (1)"));
      var _ :- session.Run(Raw("SET @tries = COALESCE(@tries, 0) + 1"));
      var tries :- session.Rows(Raw("SELECT @tries < 3"));
      if tries == [[Int(1)]] {
        // What the server says when it chose this transaction to break a deadlock.
        var _ :- session.Run(Raw("SIGNAL SQLSTATE '40001' SET MYSQL_ERRNO = 1213"));
      }
      return Success(1);
    }
  }

  method Transactions(db: Database)
    decreases *
  {
    var made := db.Run(Raw("CREATE TABLE IF NOT EXISTS suite_tries (n INTEGER)"));
    expect made.Success?, made;
    var work := new Deadlock();
    var once := Transact(db, work, attempts := 1);
    expect once.Failure? && once.error.Conflict?, once;
    var again := Transact(db, work);
    expect again == Success(1), again;
    var rows := db.Rows(Raw("SELECT COUNT(*) FROM suite_tries"));
    expect rows == Success([[Int(1)]]), rows;
    // Statements that would end a transaction, and keep what was done.
    var ends := ["CREATE TABLE suite_x (n INTEGER)", "  drop table suite_tries", "\nTRUNCATE TABLE suite_tries", "COMMIT", "START TRANSACTION"];
    for i := 0 to |ends| {
      var t := db.Begin();
      expect t.Success?, t.error;
      var added := t.value.Run(Raw("INSERT INTO suite_tries VALUES (2)"));
      expect added == Success(1), added;
      var ended := t.value.Run(Raw(ends[i]));
      expect ended.Failure? && ended.error.WrongStatement?, ended;
      var kept := t.value.Finish(true);
      expect kept.Failure? && kept.error.WrongStatement?, kept;
    }
    rows := db.Rows(Raw("SELECT COUNT(*) FROM suite_tries"));
    expect rows == Success([[Int(1)]]), rows;
    var dropped := db.Run(Raw("DROP TABLE suite_tries"));
    expect dropped.Success?, dropped;
  }

  method {:test} NoServer() {
    var addresses := ["mysql://user:secret@127.0.0.1:1/x", "Server=127.0.0.1;Port=1;Password=secret;Database=x", "nonsense",
                      "mysql://user:secret@127.0.0.1:1/x?no-such-setting=1", "mysql://user:secret@127.0.0.1:1/x?sslmode=secret",
                      "mysql://user:secret@127.0.0.1:1", ""];
    for i := 0 to |addresses| {
      var db := Mysql.Open(addresses[i]);
      expect db.Failure? && db.error.NoConnection?, i;
      expect !T.Contains(db.error.message, "secret"), db.error;
    }
  }
}
