module Plus.PostgresTests {
  import opened Std.Wrappers
  import Postgres
  import Db
  import DbSuite
  import PlanSuite
  import JobsSuite
  import Env
  import Console
  import opened Sql
  import Text

  // The suite needs a server: PLUS_TEST_POSTGRES says where. It makes and drops tables whose names start
  // with suite_, and plus_migrations.
  method {:test} WithAServer()
    decreases *
  {
    var address := Env.Get("PLUS_TEST_POSTGRES");
    if address.None? {
      print "SKIPPED: PLUS_TEST_POSTGRES is not set\n";
      return;
    }
    var db := Postgres.Open(address.value);
    expect db.Success?, db.error;
    // Text for columns of types that Plus.Db does not know.
    var made := db.value.Run(Raw("CREATE TABLE IF NOT EXISTS suite_types (id UUID, at TIMESTAMPTZ, day DATE, data JSONB, amount NUMERIC(20, 4))"));
    expect made.Success?, made;
    var texts := ["0f8fad5b-d9cb-469f-a165-70867728950e", "2026-01-02T03:04:05.678Z", "2026-01-02", "{\"a\": 1}"];
    var added := db.value.Run(
      Raw("INSERT INTO suite_types VALUES (")
      + Joined(seq(4, i requires 0 <= i < 4 => Arg(Value.Text(texts[i]))) + [Arg(Number(125, -1))], ", ") + Raw(")"));
    expect added == Success(1), added;
    var back := db.value.Rows(Raw("SELECT * FROM suite_types WHERE id = ") + Arg(Value.Text(texts[0])));
    expect back == Success([seq(4, i requires 0 <= i < 4 => Value.Text(texts[i])) + [Number(125000, -4)]]), back;
    var dropped := db.value.Run(Raw("DROP TABLE suite_types"));
    expect dropped.Success?, dropped;
    // More values, as they come; and those that would not be the same in Plus.Sql.
    var sql := ["TIME '01:02:03.5'", "TIMETZ '01:02:03+02'", "INTERVAL '1 hour'", "TIMESTAMP '2026-01-02 03:04:05'",
                "DATE '0001-01-01'"];
    var expected := ["01:02:03.5", "01:02:03+02:00", "01:00:00", "2026-01-02T03:04:05", "0001-01-01"];
    for i := 0 to |sql| {
      var got := db.value.Rows(Raw("SELECT " + sql[i]));
      expect got == Success([[Value.Text(expected[i])]]), (i, got);
    }
    var strange := ["TIMESTAMPTZ 'infinity'", "DATE '-infinity'", "INTERVAL '1 month'", "ARRAY[1, 2]", "INET '127.0.0.1'",
                    "'NaN'::numeric", "'NaN'::float8", "1e40::numeric"];
    for i := 0 to |strange| {
      var got := db.value.Rows(Raw("SELECT " + strange[i]));
      expect got.Failure? && (got.error.Other? || got.error.OutOfRange?), (i, got);
      expect Text.Contains(got.error.message, "to text in the statement"), (i, got);
      got := db.value.Rows(Raw("SELECT CAST(" + strange[i] + " AS TEXT)"));
      expect got.Success?, (i, got);
    }
    // A Number is a number, wherever it is; also one with more digits than .NET has.
    var sum := db.value.Rows(Raw("SELECT 1 + ") + Arg(Number(25, -1)) + Raw(", ") + Arg(Number(3, 2)) + Raw(" * 2"));
    expect sum == Success([[Number(35, -1), Number(600, 0)]]), sum;
    var large := db.value.Rows(Raw("SELECT CAST(1e40 + ") + Arg(Number(12345678901234567890123456789012345, -3)) + Raw(" AS TEXT)"));
    expect large == Success([[Value.Text("10000000012345678901234567890123456789012.345")]]), large;
    // Weaker than the others; and the way around it that Postgres.md shows.
    var none := db.value.Rows(Raw("SELECT ") + Arg(Value.Text("a\0b")));
    expect none.Failure? && none.error.NotAccepted?, none;
    var long := db.value.Run(Raw("CREATE TABLE suite_long (a TEXT)"));
    expect long.Success?, long;
    // 12800 characters that cannot be made much shorter.
    var insert := Raw("INSERT INTO suite_long SELECT string_agg(md5(CAST(n AS TEXT)), '' ORDER BY n) FROM generate_series(1, 400) AS n");
    long := db.value.Run(Raw("CREATE UNIQUE INDEX suite_long_a ON suite_long (a)"));
    expect long.Success?, long;
    long := db.value.Run(insert);
    expect long.Failure? && long.error.NotAccepted?, long;
    long := db.value.Run(Raw("DROP INDEX suite_long_a"));
    expect long.Success?, long;
    long := db.value.Run(Raw("CREATE UNIQUE INDEX suite_long_b ON suite_long (md5(a))"));
    expect long.Success?, long;
    long := db.value.Run(insert);
    expect long == Success(1), long;
    long := db.value.Run(insert);
    expect long.Failure? && long.error.Duplicate?, long;
    long := db.value.Run(Raw("DROP TABLE suite_long"));
    expect long.Success?, long;
    // Settings in the address.
    var other := Postgres.Open(address.value + (if '?' in address.value then "&" else "?") + "application_name=plus%20%C3%B1");
    expect other.Success?, other.error;
    var shown := other.value.Rows(Raw("SHOW application_name"));
    expect shown.Success? && |shown.value| == 1 && shown.value[0] != [Value.Text("")], shown;
    other.value.Close();
    PlanSuite.All_(db.value);
    JobsSuite.Check(db.value);
    DbSuite.All_(db.value);
  }

  method {:test} NoServer() {
    var addresses := ["postgres://user:secret@127.0.0.1:1/x", "Host=127.0.0.1;Port=1;Password=secret", "nonsense",
                      "postgres://user:secret@127.0.0.1:1/x?no-such-setting=1", ""];
    for i := 0 to |addresses| {
      var db := Postgres.Open(addresses[i]);
      expect db.Failure? && db.error.NoConnection?, i;
    }
  }
}
