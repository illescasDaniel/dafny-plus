// One schema as texts: Plus.Plain, Plus.Rows and Plus.Commands. And datatypes with several constructors in Plus.Schema.
module PlusCoreTests.FlatTests {
  import opened Std.Wrappers
  import opened Plus.Schema
  import Plus.Commands
  import Plus.Csv
  import Plus.Format
  import Plus.Json
  import Plus.Plain
  import Plus.Rows
  import Plus.Text

  datatype Level = Low | High
  datatype Task = Task(id: nat, title: string, level: Level, due: Option<int>, price: int, done: bool)

  function Levels(): Schema<Level> { Choice([("low", Low), ("high", High)]) }

  function Tasks(): Schema<Task> {
    Object6("Task",
      Required("id", Nats(), from := (t: Task) => t.id),
      Required("title", StringsBetween(1, 20), from := (t: Task) => t.title, description := "What to do"),
      Default("level", Levels(), Low, from := (t: Task) => t.level),
      Optional("dueBefore", Times(), from := (t: Task) => t.due, description := "In UTC"),
      Default("price", Decimals(2), 0, from := (t: Task) => t.price),
      Default("done", Bools(), false, from := (t: Task) => t.done),
      make := (id, title, level, due, price, done) => Task(id, title, level, due, price, done))
  }

  const Milk := Task(1, "Milk, \"fresh\"", High, Some(1769936700000), 250, true)
  const Bread := Task(2, "Bread", Low, None, 0, false)

  // ---------------------------------------------------------------- texts

  method {:test} OneValue() {
    expect Plain.Read(Ints(), "-12") == Success(-12) && Plain.Write(Ints(), -12) == "-12";
    expect Plain.Read(Ints(), "1.5").Failure? && Plain.Read(Ints(), "").Failure?;
    expect Plain.Read(Ints(), seq(400, _ => '1')) == Failure(NotOfKind(Json.IntegerKind));
    var written := ["007", "-07.5", "0", "-0", "00.25", "1e2"];
    var meant := [700, -750, 0, 0, 25, 10000];
    for i := 0 to |written| { expect Plain.Read(Decimals(2), written[i]) == Success(meant[i]), written[i]; }
    var wrong := ["", " 1", "1 ", "-", "00.", "1.005", "--1", "0x1", "\t1"];
    for i := 0 to |wrong| { expect Plain.Read(Decimals(2), wrong[i]).Failure?, wrong[i]; }
    expect Plain.Read(Decimals(2), "2.5") == Success(250) && Plain.Write(Decimals(2), 250) == "2.50";
    expect Plain.Read(Bools(), "true") == Success(true) && Plain.Read(Bools(), "yes") == Failure(NotOfKind(Json.BoolKind));
    expect Plain.Read(Times(), "2026-02-01") == Plain.Read(Times(), "2026-02-01T00:00:00Z") && Plain.Read(Times(), "2026-02-01").Success?;
    expect Plain.Read(Times(), "2026-02-31").Failure? && Plain.Read(Times(), "0123456789").Failure?;
    expect Plain.Read(Levels(), "none") == Failure(NotOneOf(["low", "high"]));
    expect Plain.Read(Strings(), "2026-02-01") == Success("2026-02-01");
  }

  method {:test} Pairs() {
    expect Plain.Pairs(Tasks(), Milk)
      == [("id", "1"), ("title", "Milk, \"fresh\""), ("level", "high"), ("dueBefore", "2026-02-01T09:05:00Z"), ("price", "2.50"), ("done", "true")];
    expect Plain.Pairs(Tasks(), Bread) == [("id", "2"), ("title", "Bread"), ("level", "low"), ("price", "0.00"), ("done", "false")];
    var lists := Object1("Lists", Required("tags", ListOf(Strings()), from := (tags: seq<string>) => tags), make := tags => tags);
    expect Plain.Pairs(lists, ["a", "b"]) == [("tags", "a"), ("tags", "b")];
  }

  // ---------------------------------------------------------------- rows

  method {:test} WritingRows() {
    var text := Rows.Write(Tasks(), [Milk, Bread]);
    expect text == "id,title,level,dueBefore,price,done\n1,\"Milk, \"\"fresh\"\"\",high,2026-02-01T09:05:00Z,2.50,true\n2,Bread,low,,0.00,false\n", text;
    expect text == Rows.Header(Tasks()) + Rows.WriteRows(Tasks(), [Milk]) + Rows.WriteRows(Tasks(), [Bread]);
    expect Rows.Read(Tasks(), text) == Success([Milk, Bread]);
    expect Rows.Read(Tasks(), Rows.Write(Tasks(), [Milk, Bread], ';'), ';') == Success([Milk, Bread]);
    expect Rows.IsKept(Tasks().shape.properties, Tasks().write(Milk)) && Rows.IsKept(Tasks().shape.properties, Tasks().write(Bread));
  }

  method {:test} ReadingRows() {
    // Another order, other columns, no line break at the end, empty lines and fields, a mark at the start.
    expect Rows.Read(Tasks(), "\U{FEFF}title,who,id,level\r\nBread,Ana,2,\r\n\r\nBread,,2") == Success([Bread, Bread]);
    expect Rows.Read(Tasks(), "id,title\n") == Success([]);
    expect Rows.Read(Tasks(), "") == Failure(Rows.Empty);
    expect Rows.Read(Tasks(), "id,name\n1,x\n") == Failure(Rows.NoColumn("title"));
    expect Rows.Read(Tasks(), "id,title\n\"1") == Failure(Rows.NotCsv(Csv.UnterminatedQuote(9)));
    Refuses("id,title\n1,x\n2,\n", "row 3: title must have at least 1 character");
    Refuses("id,title,level\none,x,none\n", "row 2: id must be a whole number; level must be one of: low, high");
    Refuses("title,id\nx\n", "row 2: id is missing");
    Refuses("title,id,title\nx,1,y\n", "there are several columns title");
    Refuses("id,title\n1,x,y\n", "row 2 has more cells than there are columns");
    expect Rows.Read(Tasks(), "id,title\n2,Bread,,\n") == Success([Bread]);
    // With one column an empty line may be an empty text. When it cannot be, it says nothing here as well.
    var one := Object1("One", Required("a", StringsBetween(1, 9), from := (a: string) => a), make := a => a);
    expect Rows.Read(one, "a\nx\n\ny\n\n") == Success(["x", "y"]);
    var some := Object1("One", Required("a", Strings(), from := (a: string) => a), make := a => a);
    expect Rows.Read(some, "a\nx\n\ny\n") == Success(["x", "", "y"]);
  }

  method Refuses(text: string, message: string) {
    var read := Rows.Read(Tasks(), text);
    expect read.Failure? && Rows.Describe(read.error) == message, read;
  }

  method {:test} ManyRows() {
    var all := seq(20_000, i requires 0 <= i < 20_000 => Bread.(id := i));
    expect Rows.Read(Tasks(), Rows.Write(Tasks(), all)) == Success(all);
  }

  // ---------------------------------------------------------------- several constructors

  datatype Event = Ready | Added(task: Task) | Moved(id: nat, to: Option<nat>, tags: seq<string>) | Watch(quiet: bool, only: Option<bool>)

  const EventCases: seq<Case<Event>> := [
    CaseOf("ready", NoFields(), (_: ()) => Ready, (x: Event) => if x.Ready? then Some(()) else None, "nothing yet"),
    CaseOf("added", One("task", Tasks(), None, ""), (task: Task) => Added(task), (x: Event) => if x.Added? then Some(x.task) else None),
    CaseOf("moved", Both(One("id", Nats(), None, ""), Both(One("to", OptionOf(Nats()), Some(None), "Where to"), One("tags", ListOf(Strings()), Some([]), ""))),
           (a: (nat, (Option<nat>, seq<string>))) => Moved(a.0, a.1.0, a.1.1),
           (x: Event) => if x.Moved? then Some((x.id, (x.to, x.tags))) else None, "a long explanation"),
    CaseOf("watch", Both(One("quiet", Bools(), Some(false), ""), One("only", OptionOf(Bools()), Some(None), "")),
           (a: (bool, Option<bool>)) => Watch(a.0, a.1), (x: Event) => if x.Watch? then Some((x.quiet, x.only)) else None)]

  function Events(): Schema<Event> { Union("Event", "type", EventCases) }

  method {:test} Unions() {
    expect ToText(Events(), Ready) == "{\"type\":\"ready\"}";
    expect ToText(Events(), Moved(1, None, ["a"])) == "{\"type\":\"moved\",\"id\":1,\"to\":null,\"tags\":[\"a\"]}";
    var all := [Ready, Added(Milk), Moved(1, Some(2), []), Watch(true, Some(false))];
    for i := 0 to |all| { expect OfText(Events(), ToText(Events(), all[i])) == Success(all[i]); }
    expect OfText(Events(), "{\"id\":7,\"type\":\"moved\"}") == Success(Moved(7, None, []));
    Wrong("{}", "type is missing");
    Wrong("[]", "the value must be an object");
    Wrong("{\"type\":3}", "type must be a string");
    Wrong("{\"type\":\"gone\"}", "type must be one of: ready, added, moved, watch");
    Wrong("{\"type\":\"moved\",\"id\":-1,\"tags\":[1]}", "id must be at least 0; tags[0] must be a string");
  }

  method Wrong(text: string, message: string) {
    var read := OfText(Events(), text);
    expect read.Failure?;
    expect DescribeReadError(read.error) == message, DescribeReadError(read.error);
  }

  method {:test} DocumentsUnions() {
    expect Json.Write(Document(Events().shape, "#/")) == "{\"$ref\":\"#/Event\"}";
    var all := Definitions(ListShape(Events().shape, None), "#/");
    expect |all| == 2 && all[0].0 == "Event" && all[1].0 == "Task";
    var text := Json.Write(all[0].1);
    expect Text.StartsWith(text, "{\"oneOf\":[{\"type\":\"object\",\"properties\":{\"type\":{\"type\":\"string\",\"enum\":[\"ready\"]}},\"required\":[\"type\"],\"description\":\"nothing yet\"},"), text;
    expect Text.Contains(text, "\"task\":{\"$ref\":\"#/Task\"}},\"required\":[\"type\",\"task\"]}"), text;
  }

  // ---------------------------------------------------------------- commands

  method {:test} ReadsCommands() {
    Reads(["ready"], Ready);
    Reads(["added", "2", "Bread"], Added(Bread));
    Reads(["added", "--level", "high", "1", "--price=2.5", "Milk, \"fresh\"", "--due-before", "2026-02-01T09:05:00Z", "--done"], Added(Milk));
    Reads(["added", "2", "--level=low", "--", "--x"], Added(Bread.(title := "--x")));
    Reads(["moved", "1", "--tags", "a", "--tags", "--b", "--to", "3"], Moved(1, Some(3), ["a", "--b"]));
    Reads(["watch", "--only", "no", "--quiet"], Watch(true, Some(false)));
    Reads(["watch"], Watch(false, None));
  }

  method Reads(arguments: seq<string>, event: Event) {
    var read := Commands.Read(Events(), arguments);
    expect read == Success(event), read;
  }

  method Misses(arguments: seq<string>, message: string) {
    var read := Commands.Read(Events(), arguments);
    expect read.Failure?, arguments;
    expect Commands.Describe(read.error) == message, Commands.Describe(read.error);
  }

  method {:test} RefusesCommands() {
    Misses([], "say what to do: ready, added, moved, watch");
    Explains([["--help"], ["help"], ["-h"], ["help", "gone"], ["--help", "x", "y"]], None);
    Explains([["watch", "--help"], ["help", "watch"], ["watch", "--only", "no", "--help"]], Some("watch"));
    Misses(["watch", "--", "--help"], "nothing takes the argument --help");
    Misses(["go"], "there is no command go, only: ready, added, moved, watch");
    Misses(["ready", "x"], "nothing takes the argument x");
    Misses(["added", "2"], "title is missing");
    Misses(["added", "two", "", "--due-before", "soon"], "id must be a whole number; title must have at least 1 character; due-before must be a time such as 2026-01-31T09:05:00Z");
    Misses(["watch", "--loud"], "there is no option --loud");
    Misses(["watch", "--only"], "--only needs a value");
    Misses(["watch", "--only", "no", "--only=yes"], "--only is there twice");
    Misses(["watch", "--only", "perhaps"], "only must be true or false");
    Misses(["moved", "1", "--id", "2"], "there is no option --id");
    Misses(["watch", "--only", "--quiet"], "--only needs a value");
  }

  method Explains(all: seq<seq<string>>, command: Option<string>) {
    for i := 0 to |all| {
      expect Commands.Read(Events(), all[i]) == Failure(Commands.Help(command)), all[i];
    }
  }

  datatype Named2 = AddUser(userID: nat) | Stop

  method {:test} NamesOfCommands() {
    var schema := Union("Named2", "type", [
      CaseOf("addUser", One("userID", Nats(), None, ""), (id: nat) => AddUser(id), (x: Named2) => if x.AddUser? then Some(x.userID) else None),
      JustName("stop", Stop, (x: Named2) => x.Stop?)]);
    expect Commands.Read(schema, ["add-user", "7"]) == Success(AddUser(7));
    expect Commands.Read(schema, ["addUser", "7"]) == Success(AddUser(7));
    var usage := Commands.Usage("x", schema, Some("add-user"));
    expect usage == "usage: x add-user USER-ID\n", usage;
    var names := ["dueBefore", "userID", "HTTPServer", "x"];
    var options := ["due-before", "user-id", "http-server", "x"];
    for i := 0 to |names| { expect Commands.OptionName(names[i]) == options[i], names[i]; }
  }

  datatype Count = Count(files: seq<string>, words: bool)

  method {:test} ProgramsWithoutCommands() {
    var counts := Object2("Count", Required("files", ListOf(Strings()), from := (c: Count) => c.files),
      Default("words", Bools(), false, from := (c: Count) => c.words, description := "Only words"), make := (files, words) => Count(files, words));
    expect Commands.Read(counts, ["a", "--words", "b"]) == Success(Count(["a", "b"], true));
    expect Commands.Read(counts, []) == Success(Count([], false));
    expect Commands.Read(counts, ["--help"]) == Failure(Commands.Help(None));
    expect Commands.Usage("wc", counts) == "usage: wc FILES ... [--words]\n      --words                       Only words\n", Commands.Usage("wc", counts);
  }

  datatype Copy = Copy(files: seq<string>, target: string)

  // A list leaves one argument for each field after it.
  method {:test} ListsBeforeOtherFields() {
    var copy := Object2("Copy", Required("files", ListOf(Strings()), from := (c: Copy) => c.files), Required("target", Strings(), from := (c: Copy) => c.target),
      make := (files, target) => Copy(files, target));
    expect Commands.Read(copy, ["a", "b", "c"]) == Success(Copy(["a", "b"], "c"));
    expect Commands.Read(copy, ["c"]) == Success(Copy([], "c"));
    var none := Commands.Read(copy, []);
    expect none.Failure? && Commands.Describe(none.error) == "target is missing", none;
  }

  datatype Named = Named(size: Option<nat>, name: string)

  method Unusable<T>(schema: Schema<T>, reason: string)
    requires schema.shape.ObjectShape? || schema.shape.UnionShape?
  {
    var read := Commands.Read(schema, ["a", "b"]);
    expect read == Failure(Commands.Unusable(reason)), reason;
  }

  method {:test} RefusesDatatypesThatCannotBeGiven() {
    var inner := Object2("Named", Optional("size", Nats(), from := (n: Named) => n.size), Required("name", Strings(), from := (n: Named) => n.name),
      make := (size, name) => Named(size, name));
    Unusable(Object2("Move", Required("from", inner, from := (m: (Named, Named)) => m.0), Required("to", inner, from := (m: (Named, Named)) => m.1),
      make := (a, b) => (a, b)), "two fields are the option --size");
    var lists := Object2("Lists", Required("a", ListOf(Strings()), from := (x: (seq<string>, seq<string>)) => x.0),
      Required("b", ListOf(Strings()), from := (x: (seq<string>, seq<string>)) => x.1), make := (a, b) => (a, b));
    Unusable(lists, "nobody can say where the list a ends and the list b starts");
    Unusable(Union("C", "type", [CaseOf("both", One("lists", lists, None, ""), (c: (seq<string>, seq<string>)) => c, (c: (seq<string>, seq<string>)) => Some(c))]),
      "both: nobody can say where the list a ends and the list b starts");
  }

  method {:test} AskingForHelp() {
    var asks := [["added", "1", "-h"], ["added", "--wrong", "--help"], ["added", "--level", "--help"], ["added", "-h", "--", "x"], ["added", "a", "b", "c", "d", "-h"]];
    for i := 0 to |asks| { expect Commands.Read(Events(), asks[i]) == Failure(Commands.Help(Some("added"))), asks[i]; }
    expect Commands.Read(Events(), ["-h"]) == Commands.Read(Events(), ["--help"]) == Failure(Commands.Help(None));
    var words := Object1("Words", Required("words", ListOf(Strings()), from := (words: seq<string>) => words), make := words => words);
    expect Commands.Read(words, ["a", "--", "-h"]) == Success(["a", "-h"]) && Commands.Read(words, ["a", "-h"]) == Failure(Commands.Help(None));
    // Nothing in an argument reaches the terminal as it is.
    expect Commands.Describe(Commands.TooMany("\U{1b}[31m\U{202e}a\n")) == "nothing takes the argument ?[31m?a?";
    expect |Commands.Describe(Commands.UnknownOption(seq(100_000, _ => 'x')))| < 200;
  }

  // What was written as nothing is read as nothing.
  method {:test} NoneAsText() {
    expect Plain.Write(OptionOf(Ints()), None) == "" && Plain.Read(OptionOf(Ints()), "") == Success(None);
    expect Plain.Read(OptionOf(Times()), "") == Success(None) && Plain.Read(OptionOf(Strings()), "") == Success(Some(""));
    expect Plain.Read(Ints(), "").Failure?;
  }

  method {:test} LongUsage() {
    var many := seq(12, i requires 0 <= i => Property("option" + Format.Nat(i), IntShape(None, None), false, "", None));
    var text := Commands.FieldsText("usage: many", "what it does", many);
    var lines := Text.Split(text, '\n');
    expect |lines| == 5 && forall line <- lines :: |line| <= 100, text;
  }

  method {:test} ManyArguments() {
    var counts := Object1("Files", Required("files", ListOf(Strings()), from := (files: seq<string>) => files), make := files => files);
    var read := Commands.Read(counts, seq(60000, _ => "a"));
    expect read.Success? && |read.value| == 60000;
  }

  method {:test} ExplainsCommands() {
    var usage := Commands.Usage("events", Events());
    expect usage == "usage: events COMMAND ...\n"
      + "  ready                             nothing yet\n"
      + "  added ID TITLE [--level low|high] [--due-before TIME] [--price NUMBER] [--done]\n"
      + "      TITLE                         What to do\n"
      + "      --due-before                  In UTC\n"
      + "  moved ID [--to NUMBER] [--tags TEXT] ...\n"
      + "                                    a long explanation\n"
      + "      --to                          Where to\n"
      + "  watch [--quiet] [--only true|false]\n", usage;
  }
}
