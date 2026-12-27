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
  function SplitBook(b: Book): (int, string, Option<int>) { (b.id, b.title, b.year) }
  function Books(): Table<Book> { Table3("books", Id, Title, Year, MakeBook, SplitBook) }

  // Whatever the book, the table gives it back.
  lemma BooksAreCorrect()
    ensures CorrectFields(Books().fields)
  {
    SimpleTypesAreCorrect();
    NullableIsCorrect(Ints());
    Table3IsCorrect("books", Id, Title, Year, MakeBook, SplitBook);
  }

  method Expect(statement: Statement, sqlite: string, postgres: string, arguments: seq<Value>) {
    var lite, big := ToText(statement, Sqlite), ToText(statement, Postgres);
    expect lite == sqlite, lite;
    expect big == postgres, big;
    expect Arguments(statement) == arguments, Arguments(statement);
  }

  method {:test} Selects() {
    var query := From(Books()).Where(Title.Contains("50%")).Where(Year.IsNot(None)).OrderBy(Year.Descending())
      .Limit(5).Offset(10);
    var start := "SELECT \"books\".\"id\", \"books\".\"title\", \"books\".\"year\" FROM \"books\" WHERE (\"books\".\"title\" ";
    var end := " ESCAPE '!' AND ((\"books\".\"year\" IS NULL) IS NOT TRUE)) ORDER BY \"books\".\"year\" DESC NULLS LAST LIMIT ";
    Expect(SelectStatement(query), start + "LIKE ?1" + end + "?2 OFFSET ?3", start + "ILIKE $1" + end + "$2 OFFSET $3",
           [Value.Text("%50!%%"), Int(5), Int(10)]);
    var all := "SELECT \"books\".\"id\", \"books\".\"title\", \"books\".\"year\" FROM \"books\"";
    Expect(SelectStatement(From(Books()).Offset(3)), all + " LIMIT -1 OFFSET ?1", all + " OFFSET $1", [Int(3)]);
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
    var keyless := Table1("t", Col("t", "x", Ints()), (x: int) => x, (x: int) => x);
    Expect(UpdateStatement(keyless, 1), "UPDATE \"t\" SET \"x\" = ?1 WHERE ((1 = 1) IS NOT TRUE)",
           "UPDATE \"t\" SET \"x\" = $1 WHERE ((1 = 1) IS NOT TRUE)", [Int(1)]);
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
    for i := 0 to |values| {
      Expect(LiteralCode(values[i]), sqlite[i], postgres[i], []);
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
