# Plus.Process

Running other programs. Externs in `ProcessExterns.cs`.

```dafny
import Plus.Process

var r := Process.Run("git", ["log", "-1", "--format=%s"], Process.Defaults);
if r.Success? && r.value.Succeeded() {
  var text := r.value.StdoutText();              // Result<string, Utf8.Error>
}

var options := Process.Defaults.(
  input := Utf8.Encode("some text"),             // standard input
  workingDirectory := Some("/srv/data"),
  environment := map["LANG" := "C"],             // added to the current environment
  timeoutMilliseconds := Some(5_000));
```

- **No shell.** Arguments arrive exactly as given, so user input in an argument cannot become another command. It
  can still look like an option (`-x`): put `--` before it where the program supports that.
- A command with a `/` is a path; any other is looked up in `PATH`, never in the working directory.
- An exit code other than 0 is a normal `Output`. A program ended by signal *N* has exit code 128 + *N*.
- `Run` returns when the program has ended **and** its output is closed. A background program that it left behind
  can hold the output open.
- After the timeout the program and those it started are killed. One whose parent had already ended is
  not found and keeps running.
- Input and output are held in memory, and there is no limit to the output. There is no streaming.

`datatype Error = NotFound(path) | PermissionDenied(path) | Timeout | InvalidArgument | Other(message)`.

Tested on Linux only. On Windows the lookup of the command is left to .NET.
