module MongoTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Values = Plus.Json
  import S = Plus.Schema
  import opened Plus.Documents
  import Mongo = Plus.Mongo
  import Clock = Plus.Clock
  import Parallel = Plus.Parallel
  import Env = Plus.Env
  import Text = Plus.Text

  datatype Book = Book(id: string, title: string, year: int, price: int, tags: seq<string>, added: int, note: Option<string>)

  function BookSchema(): S.Schema<Book> {
    S.Object7("Book",
      S.Required("_id", Ids(), from := (b: Book) => b.id),
      S.Required("title", S.Strings(), from := (b: Book) => b.title),
      S.Required("year", S.Ints(), from := (b: Book) => b.year),
      S.Required("price", S.Decimals(2), from := (b: Book) => b.price),
      S.Default("tags", S.ListOf(S.Strings()), [], from := (b: Book) => b.tags),
      S.Required("added", Dates(), from := (b: Book) => b.added),
      S.Optional("note", S.Strings(), from := (b: Book) => b.note),
      make := (id, title, year, price, tags, added, note) => Book(id, title, year, price, tags, added, note))
  }

  const Books := Collection("suite_books", BookSchema())
  const Id := At("_id", Ids())
  const Title := At("title", S.Strings())
  const Year := At("year", S.Ints())
  const Price := At("price", S.Decimals(2))
  const Tags := At("tags", S.ListOf(S.Strings()))
  const Added := At("added", Dates())
  const Note := At("note", S.OptionOf(S.Strings()))

  // PLUS_TEST_MONGO says where a replica set is: "mongodb://127.0.0.1:27017/suite?replicaSet=r". With this name of a database, each run has one of its own, and removes it.
  method {:test} WithAServer()
    decreases *
  {
    var address := Env.Get("PLUS_TEST_MONGO");
    if address.None? { print "SKIPPED: PLUS_TEST_MONGO is not set\n"; return; }
    var name := Mongo.NewId();
    var isOurs := Text.Contains(address.value, "/suite?");
    var db :- expect Mongo.Open(Text.Replace(address.value, "/suite?", "/suite_" + name + "?"));
    var emptied := Mongo.Delete(db, Books, Always);
    expect emptied.Success?, emptied;
    OneByOne(db);
    Finding(db);
    Kinds(db);
    Mistakes(db);
    Transactions(db);
    Together(db);
    Many(db);
    ManyWithOneWrong(db);
    var _ := Mongo.Delete(db, Books, Always);
    if isOurs {
      var gone := db.Command(Object([("dropDatabase", Number(1, 0))]));
      expect gone.Success?, gone;
    }
    db.Close();
    var closed := Mongo.Count(db, Books.All());
    expect closed == Failure(Mongo.Closed), closed;
  }

  method Some_(title: string, year: int, tags: seq<string> := [], note: Option<string> := None) returns (b: Book) {
    var id := Mongo.NewId();
    b := Book(id, title, year, 1250, tags, 1_767_258_300_123, note);
  }

  method OneByOne(db: Mongo.Session)
    decreases *
  {
    var emma := Some_("Emma", 1815, ["love"], Some("\U{1F600} \0 $where"));
    var id := Mongo.Insert(db, Books, emma);
    expect id == Success(IdJson(emma.id)), id;
    var one := Mongo.First(db, Books.Where(Id.Is(emma.id)));
    expect one == Success(Some(emma)), one;
    var n := Mongo.Change(db, Books, [Year.Increase(1), Price.To(-999), Add(Tags, S.Strings(), "old"), AddNew(Tags, S.Strings(), "love"), Note.To(None)], Title.Is("Emma"));
    // Two changes of one field at once are not possible.
    expect n.Failure? && n.error.WrongCommand?, n;
    n := Mongo.Change(db, Books, [Year.Increase(1), Price.To(-999), Add(Tags, S.Strings(), "old"), Note.To(None)], Title.Is("Emma"));
    expect n == Success(1), n;
    n := Mongo.Change(db, Books, [], Title.Is("Emma"));
    expect n == Success(1), n;
    one := Mongo.First(db, Books.All());
    expect one == Success(Some(emma.(year := 1816, price := -999, tags := ["love", "old"], note := None))), one;
    var saved := Mongo.Save(db, Books, emma);
    expect saved.Success?, saved;
    var other := Some_("Persuasion", 1817);
    saved := Mongo.Save(db, Books, other);
    expect saved.Success?, saved;
    var changed := Mongo.ChangeFirst(db, Books.All().OrderBy(Year.Descending()), [Title.To("P")]);
    expect changed == Success(Some(other.(title := "P"))), changed;
    changed := Mongo.ChangeFirst(db, Books.Where(Title.Is("nothing")), [Title.To("P")]);
    expect changed == Success(None), changed;
    var newId := Mongo.NewId();
    var upserted := Mongo.ChangeOrInsert(db, Books, [Year.To(1), Price.Initially(5), Added.Initially(7)], Id.Is(newId).AndAlso(Title.Is("new")));
    expect upserted == Success(Book(newId, "new", 1, 5, [], 7, None)), upserted;
    upserted := Mongo.ChangeOrInsert(db, Books, [Year.To(2), Price.Initially(50)], Id.Is(newId));
    expect upserted == Success(Book(newId, "new", 2, 5, [], 7, None)), upserted;
    n := Mongo.Delete(db, Books, Year.AtLeast(1800));
    expect n == Success(2), n;
    n := Mongo.Delete(db, Books, Always);
    expect n == Success(1), n;
  }

  method Titles(db: Mongo.Session, condition: Condition) returns (titles: seq<string>)
    decreases *
  {
    var found := Mongo.All(db, Books.Where(condition).OrderBy(Title.Ascending()));
    expect found.Success?, found;
    titles := seq(|found.value|, i requires 0 <= i < |found.value| => found.value[i].title);
  }

  method Finding(db: Mongo.Session)
    decreases *
  {
    var a := Some_("a.b", 10, ["x", "y"], Some("n"));
    var b := Some_("AxB", 20, ["y"]);
    var c := Some_("c\\d", 30);
    var all := Mongo.InsertAll(db, Books, [a, b, c]);
    expect all.Success?, all;
    var checks := [
      (Year.Is(10), ["a.b"]), (Year.IsNot(10), ["AxB", "c\\d"]), (Year.Below(20), ["a.b"]), (Year.AtMost(20), ["AxB", "a.b"]), (Year.Above(20), ["c\\d"]),
      (Year.AtLeast(20), ["AxB", "c\\d"]), (Year.OneOf([10, 30, 40]), ["a.b", "c\\d"]), (Year.OneOf([]), []), (Note.IsNull(), ["AxB", "c\\d"]), (Note.Is(Some("n")), ["a.b"]),
      (Has(Tags, S.Strings(), "y"), ["AxB", "a.b"]), (Contains(Title, "A.B"), ["a.b"]), (Contains(Title, ".*"), []), (Contains(Title, "\\"), ["c\\d"]), (StartsWith(Title, "a"), ["a.b"]),
      (StartsWith(Title, "."), []), (Not(Year.Is(10)), ["AxB", "c\\d"]), (Year.Is(10).OrElse(Title.Is("AxB")), ["AxB", "a.b"]), (Price.Is(1250), ["AxB", "a.b", "c\\d"]),
      (Year.Below(20).AndAlso(Has(Tags, S.Strings(), "y")), ["a.b"]), (Added.Below(1_767_258_300_123), []), (Raw(Object([("year", Number(20, 0))])), ["AxB"]), (Contains(Title, ""), ["AxB", "a.b", "c\\d"]),
      (Contains(Title, "\0"), []), (And([]), ["AxB", "a.b", "c\\d"]), (Or([]), []), (Nor([]), ["AxB", "a.b", "c\\d"]), (And([Or([Year.Is(10)]), And([])]), ["a.b"])];
    for i := 0 to |checks| {
      var titles := Titles(db, checks[i].0);
      expect titles == checks[i].1, (Write(checks[i].0.ToJson()), titles);
    }
    var some := Mongo.All(db, Books.All().OrderBy(Year.Descending()).Skip(1).Limit(1));
    expect some == Success([b]), some;
    some := Mongo.All(db, Books.All().Limit(0));
    expect some == Success([]), some;
    var n := Mongo.Count(db, Books.Where(Year.Above(10)));
    expect n == Success(2), n;
    var there := Mongo.Exists(db, Books.Where(Year.Is(30)));
    expect there == Success(true), there;
    there := Mongo.Exists(db, Books.Where(Year.Is(31)));
    expect there == Success(false), there;
    var stage := Object([("$group", Object([("_id", Null), ("n", Object([("$sum", String("$price"))])), ("last", Object([("$max", String("$added"))]))]))]);
    var sums := Mongo.Gathered(db, Books.name, [stage],
      S.Object2("Sum", S.Required("n", S.Decimals(2), from := (x: (int, int)) => x.0), S.Required("last", Dates(), from := (x: (int, int)) => x.1), make := (n, last) => (n, last)));
    expect sums == Success([(3750, 1_767_258_300_123)]), sums;
    var _ := Mongo.Change(db, Books, [TakeOut(Tags, S.Strings(), "y")], Always);
    var titles := Titles(db, Has(Tags, S.Strings(), "y"));
    expect titles == [], titles;
    var _ := Mongo.Delete(db, Books, Always);
  }

  // All kinds of values come back as they went.
  method Kinds(db: Mongo.Session)
    decreases *
  {
    var any := Collection("suite_any", S.Anything());
    var _ := Mongo.Delete(db, any, Always);
    var values := [
      Null, Bool(true), Number(0, 0), Number(-7, 0), Number(2147483648, 0), Number(-9223372036854775808, 0), Number(125, -1), Number(-1, -30), Number(1234567890123456789012345678901234, -10),
      String(""), String("a\0\U{1F600}"), Array([]), Array([Number(1, 0), Null, Array([String("x")])]), Object([]), Object([("a b", Object([("c", Null)])), ("", String("e"))]),
      IdJson("65a1b2c3d4e5f60718293a4b"), DateJson(-1), BlobJson([]), BlobJson([1, 2, 255]), Object([("$numberDouble", String("NaN"))]), Object([("$numberDecimal", String("NaN"))]),
      Object([("$gt", Number(1, 0))]), Object([("price", Number(1, 0))])];
    var id := Mongo.Insert(db, any, Object([("_id", Number(1, 0)), ("v", Array(values))]));
    expect id == Success(Number(1, 0)), id;
    var one := Mongo.First(db, any.All());
    expect one.Success? && one.value.Some? && one.value.value.Object?;
    var back := Get(one.value.value.fields, "v");
    expect back.Some? && back.value.Array? && |back.value.items| == |values|;
    for i := 0 to |values| { expect back.value.items[i] == values[i], (values[i], back.value.items[i]); }
    // The same number, whichever way it is written.
    id := Mongo.Insert(db, any, Object([("n", Number(1200, -2)), ("m", Number(5, 3)), ("d", Object([("$numberDouble", String("0.1"))]))]));
    expect id.Success? && id.value.Object?, id;
    one := Mongo.First(db, any.Where(Raw(Object([("_id", id.value)]))));
    expect one == Success(Some(Object([("_id", id.value), ("n", Number(12, 0)), ("m", Number(5000, 0)), ("d", Number(1, -1))]))), one;
    var bad := [Number(12345678901234567890123456789012345, 0), IdJson("x"), Object([("$date", String("x"))]), Object([("a\0b", Null)]), Number(1, 100000),
      // Among values these would find more than themselves.
      Object([("$regularExpression", Object([("pattern", String("a")), ("options", String(""))]))]), Object([("$minKey", Number(1, 0))]), Object([("$maxKey", Number(1, 0))]),
      Object([("$timestamp", Number(1, 0))]), Object([("$code", String("1"))])];
    for i := 0 to |bad| {
      id := Mongo.Insert(db, any, Object([("v", bad[i])]));
      expect id.Failure? && id.error.OutOfRange?, id;
      var found := Mongo.Count(db, any.Where(At("v", S.Anything()).OneOf([bad[i]])));
      expect found.Failure? && found.error.OutOfRange?, found;
    }
    id := Mongo.Insert(db, any, Object([("v", Deep(200))]));
    expect id.Failure? && id.error.NotAccepted?, id;
    id := Mongo.Insert(db, any, Object([("v", String(seq(17_000_000, _ => 'a')))]));
    expect id.Failure? && id.error.NotAccepted?, id;
    id := Mongo.Insert(db, any, Null);
    expect id.Failure? && id.error.WrongData?, id;
    var _ := Mongo.Delete(db, any, Always);
  }

  function Deep(n: nat): Json { if n == 0 then Null else Array([Deep(n - 1)]) }

  method Mistakes(db: Mongo.Session)
    decreases *
  {
    var a := Some_("a", 1);
    var _ := Mongo.Insert(db, Books, a);
    var id := Mongo.Insert(db, Books, a);
    expect id.Failure? && id.error.Duplicate?, id;
    var more := Some_("b", 2);
    var last := Some_("c", 3);
    var all := Mongo.InsertAll(db, Books, [more, a, last]);
    expect all.Failure? && all.error.Duplicate?, all;
    var n := Mongo.Count(db, Books.All());
    expect n == Success(2), n;
    var made := Mongo.CreateIndex(db, Books, [Title.Ascending(), Year.Descending()], unique := true);
    expect made.Success?, made;
    made := Mongo.CreateIndex(db, Books, [Title.Ascending(), Year.Descending()], unique := true);
    expect made.Success?, made;
    made := Mongo.CreateIndex(db, Books, [Added.Ascending()], seconds := Some(4_000_000_000 / 4));
    expect made.Success?, made;
    var twice := Mongo.Change(db, Books, [Year.To(1), Year.To(2)], Always);
    expect twice.Failure? && twice.error.OutOfRange?, twice;
    var far := Mongo.All(db, Books.All().Skip(3_000_000_000));
    expect far.Failure? && far.error.OutOfRange?, far;
    var saved := Mongo.Save(db, Books, last.(title := "a", year := 1));
    expect saved.Failure? && saved.error.Duplicate?, saved;
    var reply := db.Command(Object([("nothing", Number(1, 0))]));
    expect reply.Failure? && reply.error.WrongCommand?, reply;
    reply := db.Command(Object([("ping", Number(1, 0))]));
    expect reply.Success?, reply;
    var wrong := Mongo.All(db, Books.Where(Raw(Object([("$nothing", Null)]))));
    expect wrong.Failure? && wrong.error.WrongCommand?, wrong;
    // Another program has put something else here.
    var any := Collection(Books.name, S.Anything());
    id := Mongo.Insert(db, any, Object([("title", Number(1, 0))]));
    expect id.Success?, id;
    var books := Mongo.All(db, Books.All());
    expect books.Failure? && books.error.WrongData? && Mongo.Describe(books.error) != "", books;
    var _ := Mongo.Delete(db, Books, Always);
    var nobody := Mongo.Open("mongodb://127.0.0.1:1/x?serverSelectionTimeoutMS=300");
    expect nobody.Failure? && nobody.error.NoConnection?, nobody;
    var addresses := ["", "mongodb://", "mongodb://127.0.0.1:1", "postgres://127.0.0.1/x", "mongodb://me:secret:x@@/x"];
    for i := 0 to |addresses| {
      nobody := Mongo.Open(addresses[i]);
      expect nobody.Failure? && nobody.error.NoConnection?, nobody;
    }
  }

  class Move extends Mongo.Work<int> {
    const fails: bool
    constructor (fails: bool) { this.fails := fails; }
    method Do(session: Mongo.Session) returns (r: Result<int, Mongo.Error>)
      decreases *
    {
      var from := Mongo.ChangeFirst(session, Books.Where(Title.Is("from")), [Year.Increase(-1)]);
      if from.Failure? { return Failure(from.error); }
      if from.value.None? || from.value.value.year < 0 { return Failure(Mongo.Refused("nothing left")); }
      var n :- Mongo.Change(session, Books, [Year.Increase(1)], Title.Is("to"));
      if fails { return Failure(Mongo.Refused("no")); }
      return Success(from.value.value.year);
    }
  }

  method Transactions(db: Mongo.Database)
    decreases *
  {
    var a := Some_("from", 2);
    var b := Some_("to", 0);
    var _ := Mongo.InsertAll(db, Books, [a, b]);
    var move := new Move(false);
    var no := new Move(true);
    var r := Mongo.Transact(db, move);
    expect r == Success(1), r;
    r := Mongo.Transact(db, no);
    expect r == Failure(Mongo.Refused("no")), r;
    r := Mongo.Transact(db, move);
    expect r == Success(0), r;
    r := Mongo.Transact(db, move);
    expect r == Failure(Mongo.Refused("nothing left")), r;
    var one := Mongo.First(db, Books.Where(Title.Is("to")));
    expect one == Success(Some(b.(year := 2))), one;
    // After a call that failed nothing is kept.
    var t :- expect db.Begin();
    var _ := Mongo.Change(t, Books, [Year.To(9)], Title.Is("to"));
    var id := Mongo.Insert(t, Books, a);
    expect id.Failure? && id.error.Duplicate?, id;
    var n := Mongo.Count(t, Books.All());
    expect n.Failure? && n.error.Duplicate?, n;
    var done := t.Finish(true);
    expect done.Failure? && done.error.Duplicate?, done;
    done := t.Finish(true);
    expect done == Failure(Mongo.Closed), done;
    one := Mongo.First(db, Books.Where(Title.Is("to")));
    expect one == Success(Some(b.(year := 2))), one;
    // The others do not see it before, and one of two who change the same is told so.
    t :- expect db.Begin();
    var _ := Mongo.Change(t, Books, [Year.To(7)], Title.Is("to"));
    var u :- expect db.Begin();
    one := Mongo.First(u, Books.Where(Title.Is("to")));
    expect one == Success(Some(b.(year := 2))), one;
    var second := Mongo.Change(u, Books, [Year.To(8)], Title.Is("to"));
    expect second.Failure? && second.error.Conflict?, second;
    var _ := u.Finish(false);
    done := t.Finish(true);
    expect done.Success?, done;
    one := Mongo.First(db, Books.Where(Title.Is("to")));
    expect one == Success(Some(b.(year := 7))), one;
    var _ := Mongo.Delete(db, Books, Always);
  }

  class Add20 extends Parallel.Task<Option<Mongo.Error>> {
    const db: Mongo.Database
    constructor (db: Mongo.Database) { this.db := db; }
    method Do() returns (problem: Option<Mongo.Error>)
      decreases *
    {
      problem := None;
      for i := 0 to 20 {
        var work := new Plus1();
        var r := Mongo.Transact(db, work, 50);
        if r.Failure? { problem := Some(r.error); }
      }
    }
  }

  class Plus1 extends Mongo.Work<()> {
    constructor () {}
    method Do(session: Mongo.Session) returns (r: Result<(), Mongo.Error>)
      decreases *
    {
      var one :- Mongo.First(session, Books.Where(Title.Is("count")));
      if one.None? { return Failure(Mongo.Refused("gone")); }
      var _ :- Mongo.Change(session, Books, [Year.To(one.value.year + 1)], Title.Is("count"));
      return Success(());
    }
  }

  // Several threads that read and write the same document: nothing gets lost.
  method Together(db: Mongo.Database)
    decreases *
  {
    var a := Some_("count", 0);
    var _ := Mongo.Insert(db, Books, a);
    var tasks: seq<Parallel.Task<Option<Mongo.Error>>> := [];
    for i := 0 to 4 { var task := new Add20(db); tasks := tasks + [task]; }
    var problems := Parallel.Run(tasks);
    for i := 0 to |tasks| { expect problems[i] == None, problems[i]; }
    var one := Mongo.First(db, Books.All());
    expect one.Success? && one.value.Some? && one.value.value.year == 80, one;
    var _ := Mongo.Delete(db, Books, Always);
  }

  method Many(db: Mongo.Session)
    decreases *
  {
    var books: seq<Book> := [];
    for i := 0 to 3000
      invariant |books| == i
    {
      var b := Some_("many", i); books := books + [b];
    }
    var all := Mongo.InsertAll(db, Books, books);
    expect all.Success?, all;
    var cursor :- expect Mongo.Read(db, Books.All().OrderBy(Year.Ascending()));
    var i := 0;
    while true
      invariant 0 <= i <= 3000
      decreases *
    {
      var some :- expect cursor.Next(700);
      if some == [] { break; }
      expect i + |some| <= 3000 && some == books[i..i + |some|];
      i := i + |some|;
    }
    expect i == 3000, i;
    cursor :- expect Mongo.Read(db, Books.All());
    var few := cursor.Next(1);
    expect few.Success? && |few.value| == 1, few;
    cursor.Close();
    few := cursor.Next(1);
    expect few == Failure(Mongo.Closed), few;
    var found := Mongo.All(db, Books.All().Limit(2999));
    expect found.Success? && |found.value| == 2999;
  }

  // Those before one that is not accepted are there, and the others are not, also when some are prepared while others are on their way.
  method ManyWithOneWrong(db: Mongo.Session)
    decreases *
  {
    var _ := Mongo.Delete(db, Books, Always);
    for wrong := 0 to 3 {
      var place: nat := 5_000 + 10_000 * wrong;
      var books: seq<Book> := [];
      for i := 0 to 25_001
        invariant |books| == i
      {
        var b := Some_("wrong", i); books := books + [b];
      }
      books := books[place := books[place - 1]];
      var all := Mongo.InsertAll(db, Books, books);
      expect all.Failure? && all.error.Duplicate?, all;
      var found := Mongo.All(db, Books.All().OrderBy(Year.Ascending()));
      expect found == Success(books[..place]), wrong;
      var gone := Mongo.Delete(db, Books, Always);
      expect gone == Success(place), gone;
    }
  }
}
