module Plus.SqliteTests {
  import opened Std.Wrappers
  import Sqlite
  import Db
  import DbSuite
  import PlanSuite
  import Files

  method {:test} InMemory()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?, db.error;
    PlanSuite.All_(db.value);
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

  method {:test} NotADatabase() {
    var paths := ["", "/no/such/folder/x.db", "/", "a\0b"];
    for i := 0 to |paths| {
      var db := Sqlite.Open(paths[i]);
      expect db.Failure? && db.error.NoConnection?, i;
    }
  }
}
