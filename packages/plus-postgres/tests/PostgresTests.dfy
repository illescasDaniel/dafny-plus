module Plus.PostgresTests {
  import opened Std.Wrappers
  import Postgres
  import Db
  import DbSuite
  import Env
  import Console
  import opened Sql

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
