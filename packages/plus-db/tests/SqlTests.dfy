// The pure parts: what the statements look like, and that tables read back what they write. What a database
// makes of them is tested in plus-sqlite and plus-postgres.
module Plus.SqlTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import opened Db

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
    var end := " ESCAPE '\\' AND ((\"books\".\"year\" IS NULL) IS NOT TRUE)) ORDER BY \"books\".\"year\" DESC NULLS LAST LIMIT ";
    Expect(SelectStatement(query), start + "LIKE ?1" + end + "?2 OFFSET ?3", start + "ILIKE $1" + end + "$2 OFFSET $3",
           [Value.Text("%50\\%%"), Int(5), Int(10)]);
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
      expect NameAt(quoted[i] + " more", 1) == Some((names[i], |quoted[i]|)), i;
    }
  }

  method {:test} PendingMigrations() {
    var all := [Migration("a", []), Migration("b", []), Migration("c", [])];
    expect Pending(all, []) == Success(all);
    expect Pending(all, ["a", "b"]) == Success(all[2..]);
    expect Pending(all, ["b"]).Failure? && Pending(all, ["a", "b", "c", "d"]).Failure?;
  }
}
