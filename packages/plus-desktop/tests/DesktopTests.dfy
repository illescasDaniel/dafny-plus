module DesktopTests {
  import opened Std.Wrappers
  import opened Plus.Desktop
  import opened Plus.Http.Message
  import Rules = Plus.DesktopRules
  import Plus.Json
  import Plus.Schema
  import Plus.Text
  import Plus.TypeScript

  function Nobody(question: Question): Returned { IsNothing }

  // Asks where, and writes there: what a program with an editor does.
  function Save(text: string): Task<string> {
    ChooseNewFile("notes.txt").Then((path: Option<string>) =>
    if path.None? then Done("not saved") else WriteText(path.value, text).As("saved as " + path.value))
  }

  // It never reads or deletes a file, whatever the user and the system answer.
  lemma SaveOnlyWrites(text: string)
    ensures AsksOnly(Save(text), (q: Question) => q.AskChoice? || q.AskToWrite?)
  {
    var rule := (q: Question) => q.AskChoice? || q.AskToWrite?;
    var then_ := (path: Option<string>) => if path.None? then Done("not saved") else WriteText(path.value, text).As("saved as " + path.value);
    forall path: Option<string> ensures AsksOnly(then_(path), rule) {
      if path.Some? {
        AsksOnce(WriteText(path.value, text), rule);
        AsksMap(WriteText(path.value, text), (_: ()) => "saved as " + path.value, rule);
      }
    }
    assert AsksOnly(ChooseNewFile("notes.txt"), rule);
    AsksThen(ChooseNewFile("notes.txt"), then_, rule);
  }

  method {:test} TasksGoOn() {
    var p := Play(Save("Milk"), (q: Question) => if q.AskChoice? then IsPaths(["/a.txt"]) else IsNothing);
    expect p.end == Success("saved as /a.txt"), p.end;
    expect |p.asked| == 2 && p.asked[1].AskToWrite? && p.asked[1].path == "/a.txt" && |p.asked[1].bytes| == 4;
    p := Play(Save("Milk"), (q: Question) => IsPaths([]));
    expect p.end == Success("not saved") && |p.asked| == 1;
    p := Play(Save("Milk"), (q: Question) => if q.AskChoice? then IsPaths(["/a.txt"]) else Failed("the disk is full"));
    expect p.end == Failure("the disk is full");
    // A reply that answers something else ends the task, and does not halt the program.
    p := Play(Save("Milk"), Nobody);
    expect p.end.Failure? && |p.asked| == 1;
  }

  method {:test} TasksAreValues() {
    var p := Play(ForEach<nat, int>([3, 1, 2], (n: nat) => if n == 0 then Stop("none") else Now().As(n * 2)), (q: Question) => IsTime(7));
    expect p.end == Success([6, 2, 4]) && |p.asked| == 3, p.end;
    p := Play(ForEach<nat, int>([3, 0, 2], (n: nat) => if n == 0 then Stop("none") else Now().As(n * 2)), (q: Question) => IsTime(7));
    expect p.end == Failure("none") && |p.asked| == 1;
    var both := Play(Done(1).And(Done("a")), Nobody);
    expect both.end == Success("a");
    var tried := Play(Stop<int>("no").Try(), Nobody);
    expect tried.end == Success(Failure("no"));
    var other := Play(Stop<int>("no").Else((why: string) => Done(|why|)), Nobody);
    expect other.end == Success(2);
  }

  const Counter := Cell("counter", Nats(), 5)

  method {:test} CellsAreShared() {
    var p := Play(Counter.Change((n: nat) => n + 1), (q: Question) => IsKept(None));
    expect p.end == Success(6) && p.asked == [AskMemory("counter"), AskToKeep("counter", None, "6")];
    // Somebody else was faster: it is done again, with what is there now.
    p := Play(Counter.Change((n: nat) => n + 1),
                         (q: Question) => if q.AskMemory? then IsKept(Some("7")) else if q.AskToKeep? && q.seen == Some("7") then IsKept(Some("9")) else IsKept(None));
    expect p.end == Success(10) && p.asked[|p.asked| - 1] == AskToKeep("counter", Some("9"), "10");
  }

  function Half(n: nat): Task<nat> { Done<nat>(n / 2) }

  method {:test} CallsCheckWhatTheyGet() {
    var half := Call("half", Schema.NatsBetween(0, 10), Nats(), Half);
    var p := Play(half.answer("8"), Nobody);
    expect p.end == Success("4");
    for i := 0 to 4 {
      p := Play(half.answer(["11", "\"8\"", "", "{"][i]), Nobody);
      expect p.end.Failure? && p.asked == [], i;
    }
    var hello := Call("hello", Nothing(), Strings(), (_: ()) => Done("hello"));
    p := Play(hello.answer("null"), Nobody);
    expect p.end == Success("\"hello\""), p.end;
    expect Named([half, hello], "hello").Some? && Named([half, hello], "other").None?;
  }

  method {:test} MenusAreFlat() {
    var items := [Submenu("File", [Item("Open", Done(()), key := "Ctrl+O"), Submenu("More", [Line]), Item("Close", Close())]), Command(Rules.Quit)];
    var entries := Entries(Flatten(items));
    expect seq(|entries|, i requires 0 <= i < |entries| => (entries[i].depth, entries[i].title))
        == [(0, "File"), (1, "Open"), (1, "More"), (2, ""), (1, "Close"), (0, "")];
    expect entries[1].key == Rules.Key(true, false, false, "O") && entries[5].kind == Rules.IsCommand(Rules.Quit);
    expect Rules.WrongKeys(Entries(Flatten([Item("a", Done(()), key := "K"), Item("b", Done(()), key := "F5")]))) == ["K"];
  }

  method {:test} ReadsKeys() {
    var fine := [("Ctrl+s", Rules.Key(true, false, false, "S")), ("Ctrl+Shift+S", Rules.Key(true, true, false, "S")), ("F11", Rules.Key(false, false, false, "F11")),
                 ("Ctrl++", Rules.Key(true, false, false, "+")), ("Alt+Enter", Rules.Key(false, false, true, "Enter")), ("", Rules.NoKey)];
    for i := 0 to |fine| { expect Rules.ReadKey(fine[i].0) == fine[i].1, fine[i].0; }
    var wrong := ["S", "Shift+S", "Delete", "Ctrl+", "Ctrl", "Cmd+S", "Ctrl+F13", "Ctrl+\U{e9}", "+", "++", " "];
    for i := 0 to |wrong| { expect Rules.ReadKey(wrong[i]).WrongKey?, wrong[i]; }
  }

  method {:test} FindsCalls() {
    var from := (verb: Method, path: string, headers: Headers) => Request(verb, path, "", headers, []);
    var json := [("Content-Type", "application/json")];
    expect Rules.CallOf(from(POST, "/dafny/greet", json)) == Some("greet");
    expect Rules.CallOf(from(GET, "/dafny/greet", json)).None? && Rules.CallOf(from(POST, "/greet", json)).None?;
    expect Rules.CallOf(from(POST, "/dafny/greet", [("Content-Type", "text/plain")])).None?;   // what a <form> of another site could send
  }

  function Of(name: string): Rules.Signature { Rules.Signature(name, Schema.AnyShape, Schema.IntShape(None, None)) }

  method {:test} NamesOfCalls() {
    expect Rules.WrongNames([Of("a"), Of("bC_1")]) == [];
    var wrong := ["", "1a", "a b", "then", "delete", "a.b", "\U{e9}"];
    for i := 0 to |wrong| { expect Rules.WrongNames([Of("a"), Of(wrong[i])]) == [wrong[i]], wrong[i]; }
    expect Rules.WrongNames([Of("a"), Of("b"), Of("a")]) == ["a"];
  }

  method {:test} WritesTypes() {
    var color := Schema.ChoiceShape(["red", "dark \"blue\""]);
    var pen := Schema.ObjectShape("Pen", [Schema.Property("color", color, true, "Not */ yellow\nat all"), Schema.Property("in case", Schema.OptionShape(Schema.StringShape(0, None, "")), false, "")]);
    var shape := Schema.UnionShape("Thing", "kind", [Schema.CaseShape("pen", "", [Schema.Property("pen", pen, true, "")]), Schema.CaseShape("none", "", [])]);
    var written := Rules.TypesOf([Rules.Signature("draw", Schema.ListShape(shape, None), Schema.AnyShape), Rules.Signature("pens", Schema.AnyShape, Schema.ListShape(Schema.OptionShape(pen), None))]);
    var wanted := [
      "export type Thing = {\n  kind: \"pen\";\n  pen: Pen;\n} | {\n  kind: \"none\";\n};\n",
      "export type Pen = {\n  /** Not * / yellow at all */\n  color: \"red\" | \"dark \\\"blue\\\"\";\n  \"in case\"?: string | null;\n};\n",
      "export const draw = (input: Thing[]): Promise<void> =>\n  window.dafny.draw(input) as Promise<never>;\n",
      "export const pens = (): Promise<(Pen | null)[]> =>\n  window.dafny.pens() as Promise<never>;\n"];
    for i := 0 to |wanted| { expect Text.Contains(written, wanted[i]), wanted[i]; }
    expect Text.Contains(TypeScript.TypeOf(Schema.ListShape(color, None)), "(\"red\"");
  }
}
