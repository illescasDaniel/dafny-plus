module Plus.SqliteTests {
  import opened Std.Wrappers
  import Sqlite
  import Db
  import DbSuite
  import PlanSuite
  import JobsSuite
  import Files
  import opened Sql

  method {:test} InMemory()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?, db.error;
    // It would be Infinity.
    var huge := db.value.Rows(Raw("SELECT ") + Arg(Number(1, 400)));
    expect huge.Failure? && huge.error.OutOfRange?, huge;
    huge := db.value.Rows(Raw("SELECT ") + Arg(Number(-17, 307)));
    expect huge == Success([[Number(-17, 307)]]), huge;
    PlanSuite.All_(db.value);
    JobsSuite.Check(db.value);
    DbSuite.All_(db.value);
  }

  method {:test} InAFile()
    decreases *
  {
    var folder := "/tmp/plus-sqlite-tests";
    var _ := Files.CreateDirectory(folder);
    var path := folder + "/test ñ.db";
    var db := Sqlite.Open(path);
    expect db.Success?, db.error;
    PlanSuite.All_(db.value);
    JobsSuite.Check(db.value);
    DbSuite.All_(db.value);
    var again := Sqlite.Open(path);
    expect again.Success?, again.error;
    // Two that know nothing of each other, like two programs: the second one that writes waits, but not for ever.
    var here := Sqlite.Open(path);
    expect here.Success?, here.error;
    var theirs := again.value.Begin();
    expect theirs.Success?, theirs.error;
    var late := here.value.Begin();
    expect late.Failure? && late.error.Timeout?, late;
    var finished := theirs.value.Finish(true);
    expect finished.Success?, finished.error;
    var ours := here.value.Begin();
    expect ours.Success?, ours.error;
    finished := ours.value.Finish(true);
    expect finished.Success?, finished.error;
    here.value.Close();
    again.value.Close();
    var _ := Files.Delete(path);
  }

  // Writers of one database wait in its line: a second one gives up in time, and what gave up does not hold up the next.
  method {:test} TakesTurns()
    decreases *
  {
    var folder := "/tmp/plus-sqlite-tests";
    var _ := Files.CreateDirectory(folder);
    var path := folder + "/turns.db";
    var db := Sqlite.Open(path);
    expect db.Success?, db.error;
    var first := db.value.Begin();
    expect first.Success?, first.error;
    var late := db.value.Begin();
    expect late.Failure? && late.error.Timeout?, late;
    var finished := first.value.Finish(true);
    expect finished.Success?, finished.error;
    for i := 0 to 3 {
      var next := db.value.Begin();
      expect next.Success?, next.error;
      finished := next.value.Finish(i % 2 == 0);
      expect finished.Success?, finished.error;
    }
    db.value.Close();
    var _ := Files.Delete(path);
  }

  method {:test} NotADatabase() {
    var paths := ["", "/no/such/folder/x.db", "/", "a\0b"];
    for i := 0 to |paths| {
      var db := Sqlite.Open(paths[i]);
      expect db.Failure? && db.error.NoConnection?, i;
    }
  }

  // A text has every character that it was given, also one that ends texts in C; what is no UTF-8 becomes U+FFFD.
  method {:test} Cells() {
    var encodings := ["UTF-8", "UTF-16le"];
    for i := 0 to |encodings| {
      var db := Sqlite.OpenMemory();
      expect db.Success?, db.error;
      var done := db.value.Run(Raw("PRAGMA encoding = '" + encodings[i] + "'"));
      expect done.Success?, done.error;
      done := db.value.Run(Raw("CREATE TABLE cells (a TEXT, b TEXT, c ANY, d INTEGER, e ANY) STRICT"));
      expect done.Success?, done.error;
      done := db.value.Run(Raw("INSERT INTO cells VALUES (") + Arg(Text("a\0b ñ😀")) + Raw(", '', ") + Arg(Blob([0, 255])) + Raw(", ")
                           + Arg(Int(-9223372036854775808)) + Raw(", NULL)"));
      expect done.Success?, done.error;
      var rows := db.value.Rows(Raw("SELECT * FROM cells"));
      expect rows == Success([[Text("a\0b ñ😀"), Text(""), Blob([0, 255]), Int(-9223372036854775808), Null]]), encodings[i];
      if i == 0 {
        rows := db.value.Rows(Raw("SELECT CAST(x'41FF42' AS TEXT), 1.5, x''"));
        expect rows == Success([[Text("A\U{FFFD}B"), Number(15, -1), Blob([])]]), rows;
      }
      db.value.Close();
    }
  }
}
