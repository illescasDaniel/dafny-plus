// The program without its page, and without a window. The page is in PageTests.dfy.
module JarsTests {
  import opened Std.Wrappers
  import opened JarsModel
  import opened JarsModelDerived
  import opened JarsCallsDerived
  import Calls = JarsCalls
  import Desktop = Plus.Desktop
  import Rows = Plus.Rows
  import S = Plus.Schema
  import Utf8 = Plus.Utf8

  const Bread := Entry(1, "1970-01-01", Food, 1250, "Bread")
  const Train := Entry(2, "1970-01-01", Travel, 2000, "Train")
  const Some_ := Book([Bread, Train], Fresh.fills)

  // A computer with this file, and a user who chooses table.csv. The program has read its book, or not.
  function Computer(text: Option<string>, memory: Option<Book>, table: string): Desktop.Question -> Desktop.Returned {
    (question: Desktop.Question) =>
      match question
      case AskMemory(_) => Desktop.IsKept(Some(S.ToText(S.OptionOf(BookSchema()), memory)))
      case AskToKeep(_, _, _) => Desktop.IsKept(None)
      case AskFolder(_) => Desktop.IsText("/own")
      case AskWhetherThere(path) => Desktop.IsPaths(if text.Some? then [path] else [])
      case AskToRead(path) => Desktop.IsBytes(Utf8.Encode(if path == "/table.csv" then table else text.GetOr("")))
      case AskChoice(_, _, _, _, _) => Desktop.IsPaths(["/table.csv"])
      case _ => Desktop.IsNothing
  }

  method {:test} LeavesABrokenFileAlone() {
    var played := Desktop.Play(Calls.Add(NewEntry("2026-12-30", Fun, 500, "Cinema")), Computer(Some("{\"entries\":"), None, ""));
    expect played.end.Failure?;
    expect !exists question <- played.asked :: question.AskToWrite?;
  }

  method {:test} WritesATable() {
    var played := Desktop.Play(Calls.Export(), Computer(None, Some(Some_), ""));
    expect played.end.Success?, played.end.error;
    var table := "id,day,jar,cents,what\n1,1970-01-01,food,1250,Bread\n2,1970-01-01,travel,2000,Train\n";
    expect Desktop.AskToWrite("/table.csv", Utf8.Encode(table)) in played.asked, Rows.Write(EntrySchema(), Some_.entries);
    var again := Desktop.Play(Calls.Import(), Computer(None, Some(Some_), "id,day,jar,cents,what\n1,1970-01-01,food,much,Bread\n"));
    expect again.end.Failure? && !exists question <- again.asked :: question.AskToWrite?;
  }

  method {:test} ReadsAmounts() {
    expect Cents("12") == Some(1200) && Cents("12.5") == Some(1250) && Cents("12,50") == Some(1250) && Cents("0.01") == Some(1);
    expect Cents("") == None && Cents("0") == None && Cents("-3") == None && Cents("1.234") == None && Cents("a") == None && Cents("99999999999") == None;
  }
}
