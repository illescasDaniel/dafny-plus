module SchemaTests {
  import opened Std.Wrappers
  import Plus.Json
  import Plus.Text
  import S = Plus.Schema

  datatype Tag = Tag(text: string) | NoTag
  datatype Level = Low | High
  datatype Note = Note(id: nat, title: string, level: Level, tags: seq<string>, due: Option<int>)

  function Levels(): S.Schema<Level> { S.Choice([("low", Low), ("high", High)]) }

  function Title(): S.Schema<string> { S.StringsBetween(1, 10) }

  function NoteSchema(): S.Schema<Note> {
    S.Object5("Note",
      S.Required("id", S.Nats(), from := (n: Note) => n.id),
      S.Required("title", Title(), from := (n: Note) => n.title, description := "Shown in lists"),
      S.Default("level", Levels(), Low, from := (n: Note) => n.level),
      S.Default("tags", S.ListOf(S.Strings(), Some(3)), [], from := (n: Note) => n.tags),
      S.Optional("due", S.Ints(), from := (n: Note) => n.due),
      make := (id, title, level, tags, due) => Note(id, title, level, tags, due))
  }

  // What is written is read back, and what is read follows the rules.
  lemma NoteSchemaIsCorrect()
    ensures S.Correct(NoteSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.BetweenIsCorrect(0, 0, 1, 10);
    S.ChoiceIsCorrect([("low", Low), ("high", High)]);
    S.ListOfIsCorrect(S.Strings(), Some(3));
    S.OptionOfIsCorrect(S.Ints());
    S.OneIsCorrect("id", S.Nats(), None, "");
    S.OneIsCorrect("title", Title(), None, "Shown in lists");
    LowIsALevel();
    S.OneIsCorrect("level", Levels(), Some(Low), "");
    S.OneIsCorrect("tags", S.ListOf(S.Strings(), Some(3)), Some([]), "");
    S.OneIsCorrect("due", S.OptionOf(S.Ints()), Some(None), "");
    S.Object5IsCorrect("Note",
      S.Required("id", S.Nats(), from := (n: Note) => n.id),
      S.Required("title", Title(), from := (n: Note) => n.title, description := "Shown in lists"),
      S.Default("level", Levels(), Low, from := (n: Note) => n.level),
      S.Default("tags", S.ListOf(S.Strings(), Some(3)), [], from := (n: Note) => n.tags),
      S.Optional("due", S.Ints(), from := (n: Note) => n.due),
      make := (id, title, level, tags, due) => Note(id, title, level, tags, due));
  }

  lemma LowIsALevel()
    ensures Levels().holds(Low)
  {
    assert ("low", Low) in [("low", Low), ("high", High)];
  }

  method {:test} ReadAndWrite() {
    var note := Note(7, "Milk", High, ["shop", "food"], Some(-3));
    var text := S.ToText(NoteSchema(), note);
    expect text == "{\"id\":7,\"title\":\"Milk\",\"level\":\"high\",\"tags\":[\"shop\",\"food\"],\"due\":-3}", text;
    expect S.OfText(NoteSchema(), text) == Success(note);
    var short := S.OfText(NoteSchema(), "{\"title\":\"x\",\"unknown\":[1],\"id\":1.0}");
    expect short == Success(Note(1, "x", Low, [], None));
    expect S.OfText(NoteSchema(), "{") == Failure(S.NotJson(Json.UnexpectedEnd));
  }

  // All problems are reported, each with its place.
  method {:test} EveryProblem() {
    var r := S.OfText(NoteSchema(), "{\"id\":-1,\"level\":\"medium\",\"tags\":[\"a\",2,null],\"due\":\"now\"}");
    expect r.Failure? && r.error.Invalid?;
    var problems := r.error.problems;
    var expected := [
      ("/id", "id must be at least 0"), ("/title", "title is missing"),
      ("/level", "level must be one of: low, high"), ("/tags/1", "tags[1] must be a string"),
      ("/tags/2", "tags[2] must be a string"), ("/due", "due must be a whole number")];
    expect |problems| == |expected|, problems;
    for i := 0 to |problems| {
      expect i < |expected|;
      expect (S.Pointer(problems[i].path), S.DescribeProblem(problems[i])) == expected[i], problems[i];
    }
    var tooMany := S.OfText(NoteSchema(), "{\"id\":1,\"title\":\"12345678901\",\"tags\":[\"\",\"\",\"\",\"\"]}");
    expect tooMany == Failure(S.Invalid([
      S.Problem([Json.Key("title")], S.Fault.TooLong(10)), S.Problem([Json.Key("tags")], S.Fault.TooLong(3))]));
    expect S.Pointer([Json.Key("a/b~c"), Json.Index(12)]) == "/a~1b~0c/12";
  }

  method {:test} Rules() {
    var even := S.Where(S.Ints(), (n: int) => n % 2 == 0, "must be even");
    expect S.OfText(even, "4") == Success(4);
    expect S.OfText(even, "5") == Failure(S.Invalid([S.Problem([], S.Rejected("must be even"))]));
    expect S.OfText(S.IntsBetween(1, 9), "10") == Failure(S.Invalid([S.Problem([], S.TooLarge(9))]));
    expect S.OfText(S.Decimals(2), "12.5") == Success(1250);
    expect S.OfText(S.Decimals(2), "0.001").Failure?;
    // No multipleOf: 0.01 is no exact number for most programs that check it, and they would refuse 1.13.
    expect !Text.Contains(Json.Write(S.Document(S.Decimals(2).shape, "#/")), "multipleOf");
    var tag := S.As(S.Strings(), text => Tag(text), (tag: Tag) => if tag.NoTag? then "" else tag.text);
    expect S.OfText(tag, "\"abc\"") == Success(Tag("abc")) && S.ToText(tag, Tag("x")) == "\"x\"";
  }

  // Types that keep what was checked.
  type Even = n: int | n % 2 == 0

  function ToEven(n: int): Option<Even> { if n % 2 == 0 then Some(n) else None }

  function Evens(): S.Schema<Even> { S.Refined(S.IntsBetween(0, 10), ToEven, (n: Even) => n, "must be even") }

  lemma EvensIsCorrect()
    ensures S.Correct(Evens())
  {
    S.BetweenIsCorrect(0, 10, 0, 0);
    S.RefinedIsCorrect(S.IntsBetween(0, 10), ToEven, (n: Even) => n, "must be even");
  }

  method {:test} NarrowTypes() {
    expect S.OfText(Evens(), "4") == Success(4) && S.ToText(Evens(), 4) == "4";
    expect S.OfText(Evens(), "5") == Failure(S.Invalid([S.Problem([], S.Rejected("must be even"))]));
    expect S.OfText(Evens(), "12") == Failure(S.Invalid([S.Problem([], S.TooLarge(10))]));
    expect S.OfText(S.Positives(9), "1") == Success(1) && S.OfText(S.Positives(9), "9") == Success(9);
    expect S.OfText(S.Positives(9), "0") == Failure(S.Invalid([S.Problem([], S.TooSmall(1))]));
    expect S.OfText(S.Positives(9), "10") == Failure(S.Invalid([S.Problem([], S.TooLarge(9))]));
    expect S.OfText(S.Positives(9), "-1").Failure? && S.OfText(S.Positives(9), "1.5").Failure?;
    expect S.OfText(S.NatsBetween(2, 3), "1") == Failure(S.Invalid([S.Problem([], S.TooSmall(2))]));
    expect S.OfText(S.Ids(), "9223372036854775807") == Success(0x7fff_ffff_ffff_ffff);
    expect S.OfText(S.Ids(), "9223372036854775808").Failure?;
  }

  method {:test} Times() {
    S.TimesIsCorrect();
    var texts := [("\"2026-01-31T09:05:00Z\"", 1769850300000), ("\"1969-12-31T23:59:59.999Z\"", -1)];
    for i := 0 to |texts| {
      expect S.OfText(S.Times(), texts[i].0) == Success(texts[i].1), i;
      expect S.ToText(S.Times(), texts[i].1) == texts[i].0, i;
    }
    expect S.OfText(S.Times(), "\"2026-01-31T11:05:00+02:00\"") == Success(1769850300000);
    var wrong := ["\"2026-02-30T09:05:00Z\"", "\"soon\"", "5", "\"9999-12-31T23:59:59-01:00\""];
    for i := 0 to |wrong| {
      expect S.OfText(S.Times(), wrong[i]).Failure?, i;
    }
  }

  method {:test} JsonSchema() {
    var shape := S.ListOf(NoteSchema()).shape;
    var link := Json.Write(S.Document(shape, "#/"));
    expect link == "{\"type\":\"array\",\"items\":{\"$ref\":\"#/Note\"}}", link;
    var definitions := S.Definitions(shape, "#/");
    expect |definitions| == 1 && definitions[0].0 == "Note";
    var note := Json.Write(definitions[0].1);
    expect note == "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"integer\",\"minimum\":0}," +
      "\"title\":{\"type\":\"string\",\"minLength\":1,\"maxLength\":10,\"description\":\"Shown in lists\"}," +
      "\"level\":{\"type\":\"string\",\"enum\":[\"low\",\"high\"],\"default\":\"low\"}," +
      "\"tags\":{\"type\":\"array\",\"items\":{\"type\":\"string\"},\"maxItems\":3,\"default\":[]}," +
      "\"due\":{\"anyOf\":[{\"type\":\"integer\"},{\"type\":\"null\"}]}},\"required\":[\"id\",\"title\"]}", note;
  }

  // Missing, null and there: three different things.
  method {:test} Edits() {
    var change := S.Object2("Change",
      S.Editable("due", S.Ints(), from := (c: (S.Edit<int>, nat)) => c.0),
      S.Default("size", S.Nats(), 3, from := (c: (S.Edit<int>, nat)) => c.1),
      make := (due, size) => (due, size));
    var cases: seq<(string, (S.Edit<int>, nat))> := [
      ("{\"size\":3}", (S.Keep, 3)), ("{\"due\":null,\"size\":3}", (S.Clear, 3)), ("{\"due\":5,\"size\":4}", (S.SetTo(5), 4))];
    for i := 0 to |cases| {
      var (text, value) := cases[i];
      expect S.OfText(change, text) == Success(value), text;
      expect S.ToText(change, value) == text, text;
    }
    expect S.OfText(change, "{}") == Success((S.Keep, 3));
    expect S.OfText(change, "{\"due\":\"x\"}").Failure?;
    var document := Json.Write(Json.Json.Object(S.Definitions(change.shape, "#/")));
    expect Text.Contains(document, "\"size\":{\"type\":\"integer\",\"minimum\":0,\"default\":3}"), document;
  }

  lemma PartsIsCorrect()
    ensures S.Correct(S.Parts("NotePart", NoteSchema()))
  {
    NoteSchemaIsCorrect();
    S.SimpleSchemasAreCorrect();
    S.ListOfIsCorrect(NoteSchema(), None);
    S.OptionOfIsCorrect(S.Strings());
    S.OneIsCorrect("items", S.ListOf(NoteSchema()), None, "");
    S.OneIsCorrect("next", S.OptionOf(S.Strings()), Some(None), "For `after` of the next request; null at the end");
    S.Object2IsCorrect("NotePart",
      S.Required("items", S.ListOf(NoteSchema()), from := (p: S.Part<Note>) => p.items),
      S.Optional("next", S.Strings(), from := (p: S.Part<Note>) => p.next, description := "For `after` of the next request; null at the end"),
      (items, next) => S.Part(items, next));
  }

  // The last part says so with null.
  method {:test} PartsOfAList() {
    var numbers := S.Parts("Numbers", S.Ints());
    var cases := [("{\"items\":[1,2],\"next\":\"5b325d\"}", S.Part([1, 2], Some("5b325d"))), ("{\"items\":[],\"next\":null}", S.Part([], None))];
    for i := 0 to |cases| {
      var (text, part) := cases[i];
      expect S.ToText(numbers, part) == text && S.OfText(numbers, text) == Success(part), text;
    }
  }
}
