// Plus.Console: standard input, output and error.
// Thin externs (ConsoleExterns.cs). No exception crosses into Dafny: failures come back as values.
module Plus.Console {
  import opened Std.Wrappers
  import opened Std.BoundedInts

  datatype Error =
    // The stream was closed by this program.
    | Closed
    // The operating system reported a failure (broken pipe, full disk, ...).
    | IoError(message: string)

  // ---------------------------------------------------------------- input
  // All Read* methods share one buffer, so they can be mixed. Text is decoded as UTF-8;
  // ill-formed bytes become U+FFFD (use ReadBytes/ReadAllBytes with Plus.Utf8.Decode to be strict).

  // Reads one line, without its "\n" or "\r\n". Success(None) at end of input.
  method {:extern "Plus.ConsoleExterns", "ReadLine"} {:axiom} ReadLine() returns (r: Result<Option<string>, Error>)
    ensures r.Success? && r.value.Some? ==> '\n' !in r.value.value

  // Reads everything up to end of input.
  method {:extern "Plus.ConsoleExterns", "ReadAll"} ReadAll() returns (r: Result<string, Error>)

  // Reads between 1 and `maxCount` bytes, as many as are available without waiting for more.
  // An empty result means end of input (or `maxCount == 0`).
  method {:extern "Plus.ConsoleExterns", "ReadBytes"} {:axiom} ReadBytes(maxCount: nat) returns (r: Result<seq<uint8>, Error>)
    ensures r.Success? ==> |r.value| <= maxCount

  // Reads all bytes up to end of input.
  method {:extern "Plus.ConsoleExterns", "ReadAllBytes"} ReadAllBytes() returns (r: Result<seq<uint8>, Error>)

  // ---------------------------------------------------------------- output
  // Standard output is buffered when it is a file or a pipe and written through at once when it is
  // a terminal. The buffer is flushed by Flush, before any read from standard input, before
  // WriteError, and when the program ends. `print` goes through the same buffer, so the order of
  // `print` and Write calls is kept.

  // Writes text to standard output, encoded as UTF-8.
  method {:extern "Plus.ConsoleExterns", "Write"} Write(text: string) returns (r: Result<(), Error>)

  // Write, followed by "\n".
  method {:extern "Plus.ConsoleExterns", "WriteLine"} WriteLine(text: string) returns (r: Result<(), Error>)

  // Writes raw bytes to standard output.
  method {:extern "Plus.ConsoleExterns", "WriteBytes"} WriteBytes(bytes: seq<uint8>) returns (r: Result<(), Error>)

  // Writes text to standard error, unbuffered.
  method {:extern "Plus.ConsoleExterns", "WriteError"} WriteError(text: string) returns (r: Result<(), Error>)

  // WriteError, followed by "\n".
  method WriteErrorLine(text: string) returns (r: Result<(), Error>) {
    r := WriteError(text + "\n");
  }

  // Pushes buffered output to the operating system.
  method {:extern "Plus.ConsoleExterns", "Flush"} Flush() returns (r: Result<(), Error>)
}
