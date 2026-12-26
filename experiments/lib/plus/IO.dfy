module Plus.IO {
  import opened Std.Wrappers
  // Reads one line from standard input; None at end of input.
  method {:extern "Plus.IOExterns", "ReadLine"} ReadLine() returns (line: Option<string>)
}
module Plus.Text {
  function Shout(s: string): string { s + "!" }
}
