module ListTests {
  import opened ListCalls
  import opened ListModel
  import opened Plus.Desktop
  import opened Std.Wrappers

  method {:test} AddsAndToggles() {
    var notes := Toggled(Added(Added([], "milk"), "bread"), 1);
    expect notes == [Note(1, "milk", true), Note(2, "bread", false)];
    expect AsText(notes) == "[x] milk\n[ ] bread\n";
  }

  // Play answers what a task asks the system for. So a test needs no window and no files.
  method {:test} Exports() {
    var played := Play(ExportNotes(), (question: Question) =>
      if question.AskChoice? then IsPaths(["/a.txt"]) else if question.AskMemory? then IsKept(None) else IsNothing);
    expect played.end == Success(Some("/a.txt"));
    expect |played.asked| == 3 && played.asked[2] == AskToWrite("/a.txt", []);
    var closed := Play(ExportNotes(), (question: Question) => IsPaths([]));
    expect closed.end == Success(None) && |closed.asked| == 1;
    var nothing := Play(Add(""), (question: Question) => IsNothing);
    expect nothing.end == Failure("Write something first.") && nothing.asked == [];
  }
}
