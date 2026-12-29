// Where a database reads a text in its own way, and Plus.Opening has to read it in the same.
module Plus.OpeningTests {
  import opened Opening
  import opened Sql

  method {:test} Examples() {
    expect EffectOf("COMMIT", Sqlite) == Ends;
    expect EffectOf("/* x */ COMMIT", Postgres) == Ends;
    expect EffectOf("-- x\nCOMMIT", MySql) == Ends;
    expect EffectOf("-- x\rcommit", Postgres) == Ends;
    expect EffectOf(";COMMIT", Postgres) == Ends;
    expect EffectOf("# x\nCOMMIT", MySql) == Ends;
    expect EffectOf("/*!50000 COMMIT */", MySql) == Ends;
    expect EffectOf("/* a /* b */ c */ COMMIT", Postgres) == Ends;
    expect EffectOf("/* a /* b */ COMMIT", MySql) == Ends;
    expect EffectOf("/* a /* b */ COMMIT */ SELECT 1", Postgres) == Plain;
    expect EffectOf("rollback /* x */ to a", Postgres) == Marks;
    expect EffectOf("ROLLBACK WORK", Postgres) == Ends;
    expect EffectOf("SELECT 'COMMIT'", Postgres) == Plain;
    expect EffectOf("CREATE TABLE t (id INT)", MySql) == Commits;
    expect EffectOf("CREATE TEMPORARY TABLE t (id INT)", MySql) == Plain;
    expect EffectOf("CREATE TABLE t (id INT)", Postgres) == Plain;
    expect EffectOf("PREPARE TRANSACTION 'x'", Postgres) == Ends;
    expect EffectOf("set @x = 1, @@session.autoCommit = 0", MySql) == Ends;
    // MySQL and SQLite go on behind the \r.
    expect EffectOf("-- x\rSELECT 1\nBEGIN", MySql) == Ends && EffectOf("-- x\rSELECT 1\nBEGIN", Sqlite) == Ends;
    expect EffectOf("-- x\rSELECT 1\nBEGIN", Postgres) == Plain;
    expect EffectOf("SET @a = 'autocommit' -- autocommit", MySql) == Plain && EffectOf("SET /* ' */ autocommit = 0 -- '", MySql) == Ends;
    expect EffectOf("/* autocommit */ SET NAMES utf8mb4", MySql) == Plain;
    expect EffectOf("INSTALL PLUGIN x SONAME 'y'", MySql) == Commits && EffectOf("INSERT INTO t VALUES (1)", MySql) == Plain;
    expect EffectOf("", Sqlite) == Plain && EffectOf("/* COMMIT", Sqlite) == Plain && EffectOf("SELECT", Postgres) == Plain;
    expect EffectOf("COMMITTED", Postgres) == Plain;
    expect IsLead("/* x */ ", Sqlite) && IsLead("-- x\n", MySql) && IsLead(" ;\t", Postgres) && IsLead("/* a /* b */ c */", Postgres);
    expect !IsLead("-- x", MySql) && !IsLead("/* x", Sqlite) && !IsLead("/*! x */", MySql) && !IsLead("/* a /* b */", Postgres);
  }

  method {:test} OneOrSeveral() {
    var one := ["", "SELECT 1", "SELECT 1;", "SELECT 1 ; -- x; y\n ;; /* z */", "SELECT ';', \"a;b\", `c;d`", "SELECT 'it''s; one'",
                "SELECT /* a; b */ 1", "SELECT 1 # ; COMMIT", "SELECT '/*! x */'", "SELECT 'no end; COMMIT"];
    for i := 0 to |one| { expect !HasSecond(one[i]), one[i]; }
    var several := ["SELECT 1; COMMIT", ";COMMIT", "SELECT 5--3; COMMIT", "SELECT 'a''';COMMIT", "SELECT 1 /*! ; COMMIT */", "SELECT 1; /*!50000 COMMIT */",
                    "SELECT 1 -- x\n; COMMIT", "SELECT 1 -- x\r ' \n; BEGIN -- '", "SELECT '\\'; COMMIT"];
    for i := 0 to |several| { expect HasSecond(several[i]), several[i]; }
  }
}
