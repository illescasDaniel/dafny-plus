// What README.md shows.
module PlusMongoReadme {
  import opened Std.Wrappers
  import opened Plus.Documents
  import Plus.Env
  import Plus.Json
  import Plus.Mongo
  import S = Plus.Schema
  import Plus.Text

  datatype Book = Book(title: string, year: int)
  function BookSchema(): S.Schema<Book> {
    S.Object2("Book", S.Required("title", S.Strings(), from := (b: Book) => b.title), S.Required("year", S.Ints(), from := (b: Book) => b.year), make := (title, year) => Book(title, year))
  }

  const Books := Collection("readme_books", BookSchema())
  const Title := At("title", S.Strings())
  const Year := At("year", S.Ints())

  method Shelf(db: Mongo.Database, title: string) returns (r: Result<seq<Book>, Mongo.Error>)
    decreases *
  {
    var _ :- Mongo.Insert(db, Books, Book(title, 1815));
    var _ :- Mongo.Change(db, Books, [Year.To(1816)], Title.Is(title));
    r := Mongo.All(db, Books.Where(Year.Below(1900)).OrderBy(Title.Ascending()).Limit(10));
  }

  method {:test} IsAsShown()
    decreases *
  {
    var server := Env.Get("PLUS_TEST_MONGO");
    if server.None? { print "SKIPPED: PLUS_TEST_MONGO is not set\n"; return; }
    var name := Mongo.NewId();
    var db :- expect Mongo.Open(Text.Replace(server.value, "/suite?", "/readme_" + name + "?"));    // one of its own
    var _ := Mongo.Delete(db, Books, Always);
    var r := Shelf(db, "{\"$gt\": \"\"}");
    expect r == Success([Book("{\"$gt\": \"\"}", 1816)]), r;
    var _ := Mongo.Delete(db, Books, Always);
    if Text.Contains(server.value, "/suite?") { var _ := db.Command(Json.Object([("dropDatabase", Json.Number(1, 0))])); }
    db.Close();
  }
}
