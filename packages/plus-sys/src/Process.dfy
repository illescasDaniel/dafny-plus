// Plus.Process: running other programs. Thin externs (ProcessExterns.cs). There is no shell in between:
// arguments reach the program exactly as given, so spaces, quotes and '*' need no escaping.
module Plus.Process {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Shared
  import Utf8

  datatype Error =
    // There is no such program, or no such working directory.
    | NotFound(path: string)
    // The program or the working directory may not be used.
    | PermissionDenied(path: string)
    // The program took longer than `timeoutMilliseconds`; it was killed, and the programs it started too.
    // Its output is lost.
    | Timeout
    // It wrote more than `mostOutput`; it was killed, and the programs it started too.
    | TooMuchOutput(limit: nat)
    // Work.Stop ended it, or the variable of RunUntil.
    | Stopped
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
    // None: wait for as long as it takes. For a program that leaves others running, set a limit.
    timeoutMilliseconds: Option<nat>,
    // How many bytes stdout and stderr can have together. None: as many as there are. Set it for a program that reads what strangers wrote.
    mostOutput: Option<nat> := None,
    // Variables of this program that the other one does not get, such as those with secrets. What `environment` says comes after that.
    without: seq<string> := [])

  const Defaults := Options([], None, map[], None)

  // Runs a program until it ends and returns its output, which is held in memory.
  //   Run("git", ["log", "-1"], Defaults)
  // A command with a '/' is a path, relative to the working directory of this program and not to
  // options.workingDirectory; any other command is looked up in PATH, the one in options.environment if it
  // has one. A program ended by signal N has exit code 128 + N.
  // When the program ends but others that it started keep its output open, Run waits for them too. At the
  // timeout it stops waiting, leaves them running and returns what was written until then.
  method {:extern "Plus.ProcessExterns", "Run"} Run(command: string, arguments: seq<string>, options: Options)
    returns (r: Result<Output, Error>)

  // As Run, until `stop` holds true: then it ends the program, and those that it started, as Work.Stop does, and the result is Stopped.
  // It looks every 20 milliseconds. When `stop` is true before, the program is not started.
  method {:extern "Plus.ProcessExterns", "RunUntil"} RunUntil(command: string, arguments: seq<string>, options: Options, stop: Shared.Variable<bool>)
    returns (r: Result<Output, Error>)

  // As Run, and goes on meanwhile: for programs that are stopped when nobody needs the result any more, as in a search while somebody types.
  // That the program is not there is known at once.
  method {:extern "Plus.ProcessExterns", "Launch"} Launch(command: string, arguments: seq<string>, options: Options := Defaults)
    returns (r: Result<Work, Error>)

  class {:extern "Work"} Work {
    // Waits for the result, which is that of Run; or Stopped. It can be asked for again, and by several threads.
    method {:extern "Wait"} Wait() returns (r: Result<Output, Error>)

    // None: it was not there after this time, and the program goes on.
    method {:extern "WaitFor"} WaitFor(milliseconds: nat) returns (r: Option<Result<Output, Error>>)

    // Ends the program, and those that it started; but one whose parent has ended before is not found, and goes on. From any thread, also while others wait.
    // One that this program may not end, as with sudo, goes on, and the result is there after about a second all the same.
    // When there is a result already, nothing happens.
    method {:extern "Stop"} Stop()
  }

  // Starts a program and goes on. It has the input, the output and the errors of this program, so the user can talk to it;
  // `options` as for Run, without its input, its time and its limit.
  method {:extern "Plus.ProcessExterns", "Begin"} Begin(command: string, arguments: seq<string>, options: Options := Defaults)
    returns (r: Result<Running, Error>)

  class {:extern "Running"} Running {
    // Waits for its end, and says its exit code.
    method {:extern "Wait"} Wait() returns (exitCode: int)

    // Whether it has ended.
    method {:extern "HasEnded"} HasEnded() returns (hasEnded: bool)

    // Ends it, and the programs that it started. Doing it twice, or after its end, is not an error.
    method {:extern "Stop"} Stop()
  }

  // Starts a program to talk to, in lines of UTF-8: it reads them from its input and writes to its output. Its errors go where those of this program go.
  // `options` as for Run, without its input, its time and its limit.
  method {:extern "Plus.ProcessExterns", "Talk"} Talk(command: string, arguments: seq<string>, options: Options := Defaults)
    returns (r: Result<Talking, Error>)

  class {:extern "Talking"} Talking {
    // One line, without its end; a line break inside of it would be a second one. False when the program does not listen any more.
    method {:extern "Say"} Say(line: string) returns (isHeard: bool)

    // Its next line. None when there will be no more, and Timeout when it says nothing for so long: then ask again, or stop it.
    method {:extern "Hear"} Hear(milliseconds: nat) returns (r: Result<Option<string>, Error>)

    // Ends its input, gives it 5 seconds to end by itself, and then ends it and the programs that it started. What it left running when it ended by itself
    // goes on. Doing it twice is not an error.
    method {:extern "Stop"} Stop()
  }

  function Describe(error: Error): string {
    match error
    case NotFound(path) => path + " was not found"
    case PermissionDenied(path) => "no permission to use " + path
    case Timeout => "the program took too long"
    case TooMuchOutput(_) => "the program wrote too much"
    case Stopped => "the program was stopped"
    case InvalidArgument => "a command, argument, path or variable that no program can receive"
    case Other(message) => message
  }
}
