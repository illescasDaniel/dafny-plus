// Plus.TestReport: what the tests of Plus.Test and Plus.PageTest print. The methods that derive writes use it as well.
module Plus.TestReport {
  import opened Std.Wrappers
  import Console
  import Format
  import Json
  import Text

  // What happened, and what is wrong.
  datatype Wrong = Wrong(log: seq<string>, problems: seq<string>)

  // One scenario: well, with what there is to know about it all the same, or not. `isAll`: also when there is nothing to say.
  method Tell(name: string, done: Result<seq<string>, Wrong>, isAll: bool) {
    match done {
      case Success(notes) =>
        if isAll { var _ := Console.WriteLine("  ok      " + Clean(name)); }
        for i := 0 to |notes| { var _ := Console.WriteLine("  note    " + Clean(notes[i])); }
      case Failure(wrong) =>
        var lines := ["  FAILED  " + Clean(name)] + Mapped(wrong.log, (line: string) => "            " + Clean(line))
          + Mapped(wrong.problems, (line: string) => "          ! " + Clean(line));
        var _ := Console.WriteLine(Text.Join(lines, "\n"));
    }
  }

  // One scenario of a method of its own, or one case of it with these values.
  method TellOne(title: string, done: Result<seq<string>, Wrong>, values: string) {
    if values == "" && (done.Failure? || done.value != []) { Begin(); }
    Tell(title + (if values == "" then "" else "   " + values), done, values != "");
  }

  // Behind the name of the method, which `dafny test` prints without an end of the line.
  method Begin() { var _ := Console.WriteLine(""); }

  // Texts from somewhere else cannot write lines of their own, nor move the cursor.
  function Clean(line: string): string { seq(|line|, i requires 0 <= i < |line| => if line[i] < ' ' || '\U{7f}' <= line[i] <= '\U{9f}' then ' ' else line[i]) }

  function Mapped<A, B>(all: seq<A>, f: A -> B): seq<B> { seq(|all|, i requires 0 <= i < |all| => f(all[i])) }

  function Shortly(text: string): string {
    var line := if |text| > 0 && text[|text| - 1] == '\n' then text[..|text| - 1] else text;
    if |line| <= 500 then line else line[..500] + "..."
  }

  // A case of a list that is made somewhere else, so that its values are not in the file: "3: \"milk\", 201".
  function Case(i: nat, values: seq<string>): string { Format.Nat(i + 1) + ": " + Text.Join(values, ", ") }

  function OfText(text: string): string { Shortly(Json.WriteString(text)) }
  function OfInt(n: int): string { Format.Int(n) }
  function OfBool(b: bool): string { if b then "true" else "false" }

  function Summary(failed: nat, all: nat): string { Format.Nat(failed) + " of " + Format.Nat(all) + " cases failed, see above" }
}
