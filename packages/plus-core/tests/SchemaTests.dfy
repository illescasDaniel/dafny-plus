module SchemaTests {
  import opened Std.Wrappers
  import Plus.Json
  import Plus.Text
  import Plus.Utf8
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
    var price := S.Document(S.Decimals(2).shape, "#/");
    expect Json.Write(price) == "{\"type\":\"number\",\"description\":\"at most 2 decimals\"}", price;
    var described := S.DocumentProperty(S.Property("price", S.Decimals(1).shape, false, "In euros", Some(Json.Number(5, 0))), "#/");
    expect Json.Write(described.1) == "{\"type\":\"number\",\"description\":\"In euros (at most 1 decimal)\",\"default\":5}", described;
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

  // OfBytes is proved to be Decode and then OfText, errors included. Here the compiled code is asked: objects in the order
  // of their schema, which are read in one pass, and all others.
  method SameFromBytes<T(==)>(schema: S.Schema<T>, text: string) {
    var bytes := Utf8.Encode(text);
    var fast, slow := S.OfBytes(schema, bytes), S.OfBytesByText(schema, bytes);
    expect fast == slow, text;
  }

  method {:test} FromBytes() {
    var note := Note(7, "Leche año", High, ["shop", "food"], Some(-3));
    var bytes := Utf8.Encode(S.ToText(NoteSchema(), note));
    expect S.OfBytes(NoteSchema(), bytes) == Success(Note(7, "Leche año", High, ["shop", "food"], Some(-3)));
    expect S.OfBytes(NoteSchema(), [0x7B, 0xFF]) == Failure(S.NotText(Utf8.InvalidSequence(1)));
    expect S.OfBytes(NoteSchema(), Utf8.Encode("{")) == Failure(S.NotValue(S.NotJson(Json.UnexpectedEnd)));
    expect S.DescribeBytesError(S.NotText(Utf8.InvalidSequence(1))) == "this is not text in UTF-8";
    var wrong := S.OfBytes(NoteSchema(), Utf8.Encode("{\"id\":1,\"title\":\"\"}"));
    expect wrong == Failure(S.NotValue(S.Invalid([S.Problem([Json.Key("title")], S.Fault.TooShort(1))])));
    expect S.DescribeBytesError(wrong.error) == S.DescribeReadError(wrong.error.reason);
    var notes := [
      // in the order of the schema, with and without the fields that can be missing
      "{\"id\":7,\"title\":\"Milk\",\"level\":\"high\",\"tags\":[\"shop\",\"food\"],\"due\":-3}", "{\"id\":7,\"title\":\"Milk\"}",
      "{\"id\":7,\"title\":\"ñandú\",\"due\":null}", "{\"id\":7,\"title\":\"Milk\",\"tags\":[],\"due\":12}",
      " { \"id\" : 7 , \"title\" : \"Milk\" ,\n\t\"level\" : \"low\" , \"tags\" : [ \"a\" , \"b\" ] , \"due\" : 5 } ",
      "{\"id\":7.0,\"title\":\"a\\u00f1\\n\",\"due\":1e1}", "{\"id\":70e-1,\"title\":\"Milk\",\"due\":-0}",
      "{\"id\":12345678901234567890123,\"title\":\"Milk\",\"due\":-12345678901234567890123}",
      // in another order, with other fields, with a field twice (the first one counts), with a name written with an escape
      "{\"title\":\"x\",\"unknown\":[1],\"id\":1.0}", "{\"due\":4,\"tags\":[\"a\"],\"level\":\"high\",\"title\":\"Milk\",\"id\":7}",
      "{\"id\":7,\"title\":\"Milk\",\"more\":{\"id\":[1,{\"a\":null}]}}", "{\"more\":1,\"id\":7,\"title\":\"Milk\"}",
      "{\"id\":7,\"more\":\"}\",\"title\":\"Milk\"}", "{\"id\":7,\"title\":\"Milk\",\"id\":8}", "{\"id\":7,\"id\":\"x\",\"title\":\"Milk\"}",
      "{\"id\":7,\"title\":\"Milk\",\"title\":5}", "{\"id\":7,\"title\":\"Milk\",\"due\":1,\"level\":\"high\"}",
      "{\"\\u0069d\":7,\"title\":\"Milk\"}", "{\"id\":7,\"t\\u0069tle\":\"Milk\"}", "{\"id\":7,\"title\":\"Milk\",\"\":1,\"ñ\":2}",
      // fields that the schema does not know: first, between the others, last, and with a name that is an escaped spelling of a known one
      "{\"a\":1,\"id\":7,\"b\":[{\"id\":8}],\"title\":\"Milk\",\"c\":null,\"ñ\":\"}\",\"due\":3,\"d\":{}}",
      "{ \"a\" : 1 , \"id\" : 7 , \"b\" : 2 , \"title\" : \"Milk\" , \"c\" : 3 }", "{\"a\":1,\"b\":2}", "{\"a\":1,\"a\":2,\"id\":7,\"title\":\"Milk\"}",
      "{\"id\":7,\"a\":1,\"title\":\"Milk\",\"a\":2,\"level\":\"high\",\"id\":9}", "{\"id\":7,\"a\":1,\"t\\u0069tle\":\"x\",\"title\":\"Milk\"}",
      "{\"id\":7,\"a\":tru,\"title\":\"Milk\"}", "{\"id\":7,\"a\":1,,\"title\":\"Milk\"}", "{\"id\":7,\"a\" 1,\"title\":\"Milk\"}", "{\"id\":7,\"a\":1 \"title\":\"Milk\"}",
      "{\"id\":7,\"title\":\"Milk\",\"a\":1", "{\"id\":7,\"title\":\"Milk\",\"a\":[[[[1]]]],\"b\":\"\\ud83d\"}", "{\"id\":7,\"a\\\"b\":1,\"title\":\"Milk\"}",
      // wrong values: every problem, with its place
      "{\"id\":-1,\"level\":\"medium\",\"tags\":[\"a\",2,null],\"due\":\"now\"}", "{\"id\":1,\"title\":\"12345678901\",\"tags\":[\"\",\"\",\"\",\"\"]}",
      "{\"id\":1.5,\"title\":\"Milk\"}", "{\"id\":\"7\",\"title\":\"Milk\"}", "{\"id\":7,\"title\":null}", "{\"id\":7,\"title\":\"Milk\",\"level\":null}",
      "{\"id\":7,\"title\":\"Milk\",\"tags\":null}", "{\"id\":7,\"title\":\"Milk\",\"tags\":{}}", "{\"id\":7,\"title\":\"Milk\",\"due\":1.5}",
      "{}", "[]", "null", "7", "\"x\"", "{\"id\":7}", "{\"title\":\"Milk\"}",
      // not JSON: the error and its place are those of the text
      "", "{\"id\":7,\"title\":\"Milk\"", "{\"id\":7,\"title\":\"Milk\",}", "{\"id\":7,\"title\":\"Milk\"} x", "{\"id\":7 \"title\":\"Milk\"}",
      "{\"id\":07,\"title\":\"Milk\"}", "{\"id\":7,\"title\":\"Mi\\xlk\"}", "{\"id\":7,\"title\":\"Milk\",\"tags\":[\"a\",]}",
      "{\"id\":7,\"title\":\"ñ\",\"due\":tru}", "{\"id\":7,\"title\":\"Milk\",\"more\":[1,}", "{\"id\":7,\"title\":\"Milk\",\"due\":1e}",
      "{\"id\":7,\"title\":\"Milk\",\"due\":1e99999999999999999999}", "{\"id\":7,,\"title\":\"Milk\"}", "{,\"id\":7,\"title\":\"Milk\"}"];
    for i := 0 to |notes| { SameFromBytes(NoteSchema(), notes[i]); }

    // lists of objects, and lists in lists
    var many := S.ListOf(NoteSchema());
    SameFromBytes(many, "[" + Text.Join(notes[..8], ",") + "]");
    SameFromBytes(many, " [ " + Text.Join(notes[..20], " , ") + " ] ");
    SameFromBytes(many, "[" + Text.Join(notes[..40], ",") + "]");
    SameFromBytes(many, "[" + notes[0] + "," + notes[0] + ",]");
    var grid := S.ListOf(S.ListOf(S.IntsBetween(-5, 5), Some(3)), Some(2));
    var grids := ["[]", "[[]]", "[[1,2,3],[-5,5]]", "[[1,2,3,4]]", "[[1],[2],[3]]", "[[1,6],[\"a\"]]", "[[1,2],[3,]]", "[[1,2]", "[1]", " [ [ 1 , 2 ] , [ ] ] "];
    for i := 0 to |grids| { SameFromBytes(grid, grids[i]); }

    // simple values
    var numbers := ["0", "-0", "7", "-7", "12.5", "12.50", "12.505", "0.001", "1e2", "1.5e1", "125e-1", "-99999999999999999999", "1e400",
                    "999999999999999999", "9223372036854775807", "9223372036854775808", "18446744073709551615", "18446744073709551616",
                    "0.10", "5.", "\"5\"", "null", "true", " 5 ", "5 5", "-", ""];
    for i := 0 to |numbers| {
      SameFromBytes(S.Ints(), numbers[i]); SameFromBytes(S.Nats(), numbers[i]); SameFromBytes(S.Decimals(2), numbers[i]);
      SameFromBytes(S.Decimals(0), numbers[i]); SameFromBytes(S.Positives(9), numbers[i]); SameFromBytes(S.Ids(), numbers[i]);
      SameFromBytes(S.IntsBetween(-7, 7), numbers[i]); SameFromBytes(S.OptionOf(S.Ints()), numbers[i]); SameFromBytes(Evens(), numbers[i]);
    }
    var texts := ["\"\"", "\"low\"", "\"high\"", "\"ñ€😀\"", "\"a\\\"b\\\\\"", "\"\\ud83d\\ude00\"", "\"12345678901\"", "\"2024-02-29T10:00:00Z\"",
                  "\"2024-02-30T10:00:00Z\"", "null", "5", "\"abc", "\"a\\qb\"", " \"x\" ", "\"x\" y"];
    var even := S.Where(S.Strings(), (text: string) => |text| % 2 == 0, "must have an even length");
    var tag := S.As(S.Strings(), text => Tag(text), (tag: Tag) => if tag.NoTag? then "" else tag.text);
    for i := 0 to |texts| {
      SameFromBytes(S.Strings(), texts[i]); SameFromBytes(Title(), texts[i]); SameFromBytes(Levels(), texts[i]);
      SameFromBytes(S.Times(), texts[i]); SameFromBytes(S.OptionOf(S.Strings()), texts[i]); SameFromBytes(even, texts[i]);
      SameFromBytes(tag, texts[i]); SameFromBytes(S.Bools(), texts[i]); SameFromBytes(S.Anything(), texts[i]);
    }

    // missing, null and there
    var change := S.Object2("Change",
      S.Editable("due", S.Ints(), from := (c: (S.Edit<int>, nat)) => c.0),
      S.Default("size", S.Nats(), 3, from := (c: (S.Edit<int>, nat)) => c.1),
      make := (due, size) => (due, size));
    var changes := ["{\"size\":3}", "{\"due\":null,\"size\":3}", "{\"due\":5,\"size\":4}", "{}", "{\"due\":\"x\"}", "{\"due\":null}", "{\"due\":5}",
                    "{\"size\":3,\"due\":5}", "{\"due\":nul}", "{\"due\": null , \"size\": 1}", "{\"due\":5,\"due\":null}", "{\"due\":5.5,\"size\":-1}",
                    "{\"x\":tru,\"due\":5}", "{\"x\":[1,}", "{\"x\":1,\"due\":5,\"y\":{\"due\":1},\"size\":2,\"z\":[]}", "{\"x\" 1,\"size\":2}", "{\"x\":1,\"size\":2,\"due\":3}"];
    for i := 0 to |changes| { SameFromBytes(change, changes[i]); }
    expect S.OfBytes(change, Utf8.Encode("{\"due\":null,\"size\":3}")) == Success((S.Clear, 3));
    expect S.OfBytes(change, Utf8.Encode("{\"size\":4}")) == Success((S.Keep, 4));

    // parts of a list, with null at the end
    var parts := S.Parts("Notes", NoteSchema());
    SameFromBytes(parts, "{\"items\":[" + notes[0] + "," + notes[1] + "],\"next\":\"5b325d\"}");
    SameFromBytes(parts, "{\"items\":[],\"next\":null}");
    SameFromBytes(parts, "{\"next\":null,\"items\":[" + notes[0] + "]}");
    SameFromBytes(parts, "{\"items\":[" + notes[20] + "," + notes[0] + "]}");
  }

  // Deeper than JSON can be, and long.
  method {:test} FromManyBytes() {
    var text := "1";
    for i := 0 to 20 { text := "[" + text + "]"; }
    var lists := S.ListOf(S.ListOf(S.ListOf(S.Anything())));
    SameFromBytes(lists, text);
    for i := 0 to 600 { text := "[" + text + "]"; }
    SameFromBytes(lists, text);
    var notes := seq(5000, (i: nat) => Note(i, "año " + [(i % 26 + 97) as char], if i % 3 == 0 then High else Low, if i % 5 == 0 then ["a", "ñ"] else [],
                                     if i % 2 == 0 then Some(-(i as int)) else None));
    var many := S.ListOf(NoteSchema());
    var bytes := Utf8.Encode(S.ToText(many, notes));
    expect S.OfBytes(many, bytes) == Success(notes);
  }
}
