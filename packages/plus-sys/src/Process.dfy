// Plus.Process: running other programs. Thin externs (ProcessExterns.cs). There is no shell in between:
// arguments reach the program exactly as given, so spaces, quotes and '*' need no escaping.
module Plus.Process {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Utf8

  datatype Error =
    // There is no such program, or no such working directory.
    | NotFound(path: string)
    // The program or the working directory may not be used.
    | PermissionDenied(path: string)
    // The program took longer than `timeoutMilliseconds`; it was killed, and the programs it started too.
    | Timeout
    // A command, argument, path or variable that no program can receive (empty name, NUL character).
    | InvalidArgument
    // Any other failure reported by the operating system.
    | Other(message: string)

  // What a program left behind. An exit code other than 0 is not an Error: what it means is up to the program.
  datatype Output = Output(exitCode: int, stdout: seq<uint8>, stderr: seq<uint8>)
  {
    predicate Succeeded() {
      exitCode == 0
    }

    function StdoutText(): Result<string, Utf8.Error> {
      Utf8.Decode(stdout)
    }

    function StderrText(): Result<string, Utf8.Error> {
      Utf8.Decode(stderr)
    }
  }

  datatype Options = Options(
    // Bytes for the program's standard input, which is closed after them.
    input: seq<uint8>,
    // None: the working directory of this program.
    workingDirectory: Option<string>,
    // Added to the environment of this program, or replacing part of it.
    environment: map<string, string>,
    // None: wait for as long as it takes.
    timeoutMilliseconds: Option<nat>)

  const Defaults := Options([], None, map[], None)

  // Runs a program until it ends and returns its output, which is held in memory.
  //   Run("git", ["log", "-1"], Defaults)
  // A command with a '/' is a path, relative to the working directory of this program; any other command is
  // looked up in PATH. A program ended by signal N has exit code 128 + N.
  method {:extern "Plus.ProcessExterns", "Run"} Run(command: string, arguments: seq<string>, options: Options)
    returns (r: Result<Output, Error>)
}
