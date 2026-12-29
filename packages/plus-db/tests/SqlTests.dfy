// The pure parts: what the statements look like, and that tables read back what they write. What a database
// makes of them is tested in plus-sqlite and plus-postgres.
module Plus.SqlTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import opened Db
  import T = Text

  datatype Book = Book(id: int, title: string, year: Option<int>)

  const Id := Col("books", "id", Ints()).Generated()
  const Title := Col("books", "title", Texts()).Unique()
  const Year := Col("books", "year", Nullable(Ints()))

  function MakeBook(id: int, title: string, year: Option<int>): Book { Book(id, title, year) }
  function IdOf(): Filled<Book, int> { Id.From((b: Book) => b.id) }
  function TitleOf(): Filled<Book, string> { Title.From((b: Book) => b.title) }
  function YearOf(): Filled<Book, Option<int>> { Year.From((b: Book) => b.year) }
  function Books(): Table<Book> { Table3("books", IdOf(), TitleOf(), YearOf(), make := MakeBook) }

  // Whatever the book, the table gives it back.
  lemma BooksAreCorrect()
    ensures CorrectFields(Books().fields)
  {
    SimpleTypesAreCorrect();
    NullableIsCorrect(Ints());
    Table3IsCorrect("books", IdOf(), TitleOf(), YearOf(), MakeBook);
  }

  // The text for MySQL, when none is given, is that for PostgreSQL with other placeholders.
  method Expect(statement: Statement, sqlite: string, postgres: string, arguments: seq<Value>, mysql: string := "") {
    var lite, big, my := ToText(statement, Sqlite), ToText(statement, Postgres), ToText(statement, MySql);
    expect lite == sqlite, lite;
    expect big == postgres, big;
    expect my == if mysql == "" then WithoutNumbers(postgres) else mysql, my;
    expect Arguments(statement) == arguments, Arguments(statement);
  }

  function WithoutNumbers(postgres: string): string {
    if |postgres| < 2 then postgres
    else if postgres[0] == '$' then "?" + WithoutNumbers(postgres[2..])
    else [postgres[0]] + WithoutNumbers(postgres[1..])
  }

  method {:test} Selects() {
    var query := From(Books()).Where(Title.Contains("50%")).Where(Year.IsNot(None)).OrderBy(Year.Descending())
      .Limit(5).Offset(10);
    var start := "SELECT \"books\".\"id\", \"books\".\"title\", \"books\".\"year\" FROM \"books\" WHERE (\"books\".\"title\" ";
    var end := " ESCAPE '!' AND ((\"books\".\"year\" IS NULL) IS NOT TRUE)) ORDER BY \"books\".\"year\" DESC NULLS LAST LIMIT ";
    Expect(SelectStatement(query), start + "LIKE ?1" + end + "?2 OFFSET ?3", start + "ILIKE $1" + end + "$2 OFFSET $3",
           [Value.Text("%50!%%"), Int(5), Int(10)],
           "SELECT \"books\".\"id\", \"books\".\"title\", \"books\".\"year\" FROM \"books\" WHERE (LOWER(\"books\".\"title\") "
           + "LIKE LOWER(?) ESCAPE '!' AND ((\"books\".\"year\" IS NULL) IS NOT TRUE)) ORDER BY \"books\".\"year\" DESC LIMIT ? OFFSET ?");
    var all := "SELECT \"books\".\"id\", \"books\".\"title\", \"books\".\"year\" FROM \"books\"";
    Expect(SelectStatement(From(Books()).Offset(3)), all + " LIMIT -1 OFFSET ?1", all + " OFFSET $1", [Int(3)],
           all + " LIMIT 18446744073709551615 OFFSET ?");
    var last := " ORDER BY \"books\".\"year\" ASC NULLS LAST";
    Expect(SelectStatement(From(Books()).OrderBy(Year.Ascending().EmptyLast())), all + last, all + last, [],
           all + " ORDER BY \"books\".\"year\" IS NULL ASC, \"books\".\"year\" ASC");
    var some := Raw("SELECT ") + Joined([Arg(Int(1)), Arg(Value.Text("?"))], ", ");
    Expect(some, "SELECT ?1, ?2", "SELECT $1, $2", [Int(1), Value.Text("?")]);
  }

  method {:test} Changes() {
    var book := Book(3, "It's", None);
    Expect(InsertOnly(Books(), book), "INSERT INTO \"books\" (\"title\", \"year\") VALUES (?1, ?2)",
           "INSERT INTO \"books\" (\"title\", \"year\") VALUES ($1, $2)", [Value.Text("It's"), Null]);
    Expect(UpdateStatement(Books(), book), "UPDATE \"books\" SET \"title\" = ?1, \"year\" = ?2 WHERE \"books\".\"id\" = ?3",
           "UPDATE \"books\" SET \"title\" = $1, \"year\" = $2 WHERE \"books\".\"id\" = $3", [Value.Text("It's"), Null, Int(3)]);
    Expect(DeleteStatement(Books(), Year.OneOf([Some(1), None])),
           "DELETE FROM \"books\" WHERE (\"books\".\"year\" IN (?1) OR \"books\".\"year\" IS NULL)",
           "DELETE FROM \"books\" WHERE (\"books\".\"year\" IN ($1) OR \"books\".\"year\" IS NULL)", [Int(1)]);
    // A table without a key: no row is "the one with the same key".
    var keyless := Table1("t", Col("t", "x", Ints()).From((x: int) => x), make := x => x);
    Expect(UpdateStatement(keyless, 1), "UPDATE \"t\" SET \"x\" = ?1 WHERE ((1 = 1) IS NOT TRUE)",
           "UPDATE \"t\" SET \"x\" = $1 WHERE ((1 = 1) IS NOT TRUE)", [Int(1)]);
  }

  method {:test} Measures() {
    var byYear := GroupBy(From(Books()).Where(Id.Above(1)), Year, Together(CountRows(), MeanOf(Id)))
      .Having(CountRows().AtLeast(2)).OrderBy(SumOf(Id).Descending()).OrderBy(LargestOf(Title).Ascending()).Limit(10);
    var start := "SELECT \"books\".\"year\", COUNT(*), COALESCE(SUM(\"books\".\"id\"), 0), COUNT(\"books\".\"id\") FROM \"books\" ";
    var order := " ORDER BY COALESCE(SUM(\"books\".\"id\"), 0) DESC, MAX(\"books\".\"title\") ASC";
    Expect(SelectStatement(byYear),
           start + "WHERE \"books\".\"id\" > ?1 GROUP BY \"books\".\"year\" HAVING COUNT(*) >= ?2" + order + " NULLS FIRST LIMIT ?3",
           start + "WHERE \"books\".\"id\" > $1 GROUP BY \"books\".\"year\" HAVING COUNT(*) >= $2" + order + " NULLS FIRST LIMIT $3",
           [Int(1), Int(2), Int(10)],
           start + "WHERE \"books\".\"id\" > ? GROUP BY \"books\".\"year\" HAVING COUNT(*) >= ?" + order + " LIMIT ?");
    expect byYear.read([Int(1999), Int(2), Number(50, -1), Int(2)]) == Success((Some(1999), (2, Some(Mean(5, 2)))));
    expect byYear.read([Null, Int(2), Int(0), Int(0)]) == Success((None, (2, None)));
    expect byYear.read([Null, Int(2), Number(55, -1), Int(2)]).Failure?;
    var means: seq<(Mean, nat, int)> := [(Mean(5, 2), 0, 3), (Mean(-5, 2), 0, -3), (Mean(1, 3), 4, 3333), (Mean(2, 3), 4, 6667),
                                         (Mean(-1, 3), 2, -33), (Mean(0, 7), 3, 0), (Mean(0x7fff_ffff_ffff_ffff * 6, 3), 1, 0xffff_ffff_ffff_fffe * 10)];
    for i := 0 to |means| {
      expect means[i].0.Rounded(means[i].1) == means[i].2, (i, means[i].0.Rounded(means[i].1));
    }
  }

  method {:test} Definitions() {
    var Author := Col("books", "author", Texts()).References(Title, Cascade);
    var Good := Col("books", "good", Bools()).Initially(true);
    var start := "ALTER TABLE \"books\" ADD COLUMN ";
    Expect(AddColumnStatement(Good), start + "\"good\" INTEGER NOT NULL DEFAULT 1 CHECK (\"good\" IN (0, 1))",
           start + "\"good\" BOOLEAN NOT NULL DEFAULT TRUE", [],
           start + "\"good\" BOOLEAN NOT NULL DEFAULT (TRUE) CHECK (\"good\" IN (0, 1))");
    var table := Table3("books",
      Id.From((r: (int, string, string)) => r.0),
      Title.From((r: (int, string, string)) => r.1),
      Author.From((r: (int, string, string)) => r.2),
      make := (id, title, author) => (id, title, author));
    var target := "REFERENCES \"books\" (\"title\") ON DELETE CASCADE";
    Expect(CreateStatement(table),
           "CREATE TABLE \"books\" (\"id\" INTEGER PRIMARY KEY AUTOINCREMENT, \"title\" TEXT NOT NULL UNIQUE, "
           + "\"author\" TEXT NOT NULL " + target + ") STRICT",
           "CREATE TABLE \"books\" (\"id\" BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, \"title\" TEXT NOT NULL UNIQUE, "
           + "\"author\" TEXT NOT NULL " + target + ")", [],
           "CREATE TABLE \"books\" (\"id\" BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY, \"title\" VARCHAR(256) NOT NULL UNIQUE"
           + " CHECK (CHAR_LENGTH(\"title\") <= 255), "
           + "\"author\" VARCHAR(256) NOT NULL, FOREIGN KEY (\"author\") " + target
           + ") ENGINE = InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin");
    var Text_ := Col("books", "text", Texts());
    Expect(IndexStatement("i", "books", [Text_.About(), Id.About()], true),
           "CREATE UNIQUE INDEX \"i\" ON \"books\" (\"text\", \"id\")", "CREATE UNIQUE INDEX \"i\" ON \"books\" (\"text\", \"id\")", [],
           "CREATE UNIQUE INDEX \"i\" ON \"books\" ((SHA2(\"text\", 256)), \"id\")");
    Expect(IndexStatement("i", "books", [Text_.About(), Title.About()]),
           "CREATE INDEX \"i\" ON \"books\" (\"text\", \"title\")", "CREATE INDEX \"i\" ON \"books\" (\"text\", \"title\")", [],
           "CREATE INDEX \"i\" ON \"books\" (\"text\"(255), \"title\")");
    Expect(DropIndexStatement("i", "books"), "DROP INDEX \"i\"", "DROP INDEX \"i\"", [], "DROP INDEX \"i\" ON \"books\"");
  }

  method {:test} PositiveNumbers() {
    expect Positives().write(3) == Int(3) && Positives().read(Int(3)) == Some(3);
    expect Positives().read(Int(0)) == None && Positives().read(Null) == None;
  }

  method {:test} Names() {
    var names := ["a", "", "two words", "\"", "a\"\"b", "x\"; DROP TABLE y; --"];
    var quoted := ["\"a\"", "\"\"", "\"two words\"", "\"\"\"\"", "\"a\"\"\"\"b\"", "\"x\"\"; DROP TABLE y; --\""];
    for i := 0 to |names| {
      expect Quoted(names[i]) == quoted[i], Quoted(names[i]);
      expect QuotedAt(quoted[i] + " more", 1, '"') == Some((names[i], |quoted[i]|)), i;
    }
  }

  method {:test} Literals() {
    var values := [Null, Int(-7), Bool(true), Value.Text("it's"), Value.Text("\\'"), Number(-125, -1), Blob([0, 255])];
    var sqlite := ["NULL", "-7", "1", "'it''s'", "'\\'''", "-125e-1", "X'00ff'"];
    var postgres := ["NULL", "-7", "TRUE", "'it''s'", "'\\'''", "-125e-1", "'\\x00ff'"];
    var mysql := postgres[..3] + ["CONVERT(X'69742773' USING utf8mb4)", "CONVERT(X'5c27' USING utf8mb4)", postgres[5], "X'00ff'"];
    for i := 0 to |values| {
      Expect(LiteralCode(values[i]), sqlite[i], postgres[i], [], mysql[i]);
    }
    var like := ["", "a", "%", "_!", "50% of a_b!"];
    var escaped := ["", "a", "!%", "!_!!", "50!% of a!_b!!"];
    for i := 0 to |like| {
      expect LikeText(like[i]) == escaped[i], LikeText(like[i]);
    }
  }

  // Large texts and lists take a moment, not minutes.
  method {:test} Large() {
    var long := seq(300000, i => if i % 3 == 0 then '%' else 'x');
    expect |LikeText(long)| == 400000 && |Quoted(long)| == 300002;
    var years := seq(300000, i => if i % 3 == 0 then None else Some(i));
    expect |Arguments(DeleteStatement(Books(), Year.OneOf(years)))| == 200000;
  }

  method {:test} UnfinishedMigrations() {
    var migration := Migration("m", [Raw("a"), Raw("b"), Raw("c")]);
    expect StepsLeft(migration, [], MySql) == Success(migration.statements);
    expect StepsLeft(migration, ["a", "b"], MySql) == Success([Raw("c")]);
    var wrong := [["b"], ["a", "x"], ["a", "b", "c", "d"]];
    for i := 0 to |wrong| {
      var r := StepsLeft(migration, wrong[i], MySql);
      expect r.Failure? && r.error.WrongMigrations?, r;
    }
  }

  method {:test} PendingMigrations() {
    var all := [Migration("a", [Raw("x")]), Migration("b", [Raw("y"), Raw("z")]), Migration("c", [])];
    var marks := Marks(all, Sqlite);
    expect marks == [("a", "x"), ("b", "y;\nz"), ("c", "")], marks;
    expect Pending(all, [], Sqlite) == Success(all);
    expect Pending(all, marks[..2], Sqlite) == Success(all[2..]);
    expect Pending(all, marks, Sqlite) == Success([]);
    var wrong := [[("b", "x")], [("a", "x"), ("b", "changed")], marks + [("d", "")]];
    var parts := ["\"b\" where this program has \"a\"", "\"b\" was changed", "does not know"];
    for i := 0 to |wrong| {
      var r := Pending(all, wrong[i], Sqlite);
      expect r.Failure? && r.error.WrongMigrations? && T.Contains(r.error.message, parts[i]), r;
    }
  }
}
