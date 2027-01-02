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
  without := ["API_KEY"],                        // variables of this program that the other one does not get
  timeoutMilliseconds := Some(5_000),
  mostOutput := Some(1_000_000));                // bytes of its output and its errors together
```

- **No shell.** Arguments arrive exactly as given, so user input in an argument cannot become another command. It
  can still look like an option (`-x`): put `--` before it where the program supports that.
- A command with a `/` is a path, relative to the working directory of the caller (not to
  `options.workingDirectory`). Any other is looked up in `PATH`, never in the working directory; a `PATH` in
  `options.environment` is the one used.
- Signals are as usual in the program that runs: `yes | head -1` in a shell ends, although .NET ignores SIGPIPE for itself.
- An exit code other than 0 is a normal `Output`. A program ended by signal *N* has exit code 128 + *N*.
- `Run` returns when the program has ended **and** its output is closed. A program that it left running in the
  background can hold the output open: `sh -c "server & echo started"` keeps `Run` waiting. With a timeout it
  stops waiting at the limit and returns what was written until then, as a normal `Output`; the background
  program keeps running.
- `Timeout` means that the program itself did not end in time. It and those it started are killed, and its output
  is lost. One whose parent had already ended is not found and keeps running.
- `TooMuchOutput(limit)` means that it wrote more than `mostOutput`. It is killed at that moment, with those that the timeout finds too, so never much more than the limit is in memory. Without `mostOutput`
  there is no limit: set it for a program that reads what strangers wrote.
- Input and output are held in memory.
- A program gets all variables of this one, but for those in `without`. Name there what it does not need, such as keys and passwords. A variable in `environment` is set, whatever `without` says.

For a program that has to end when something else happens, such as in a handler that goes on while its window is closed:

```dafny
// closing: Shared.Variable<bool>, which another thread sets to true
var r := Process.RunUntil("tar", ["-xf", archive], options, closing);   // what Run gives, or Failure(Stopped)
```

It is `Run`, with the same options and errors, and looks at the variable every 20 ms. When that is true, it ends the program and those that it started, as `Stop` below. A program that has ended by itself before, with all of its output there, gives
that output and not `Stopped`. When the variable is true from the beginning, the program is not started.

For a program that may not be needed any more before it is done, such as a search while somebody types:

```dafny
var work := Process.Launch("rg", ["--json", text]);      // as Run, and goes on meanwhile; NotFound is known at once
if work.Success? {
  // … another thread can call work.value.Stop()
  var early := work.value.WaitFor(200);          // None: not there after 200 ms, and the program goes on
  var r := work.value.Wait();                    // what Run gives, or Failure(Stopped)
}
```

`Stop` ends the program and those that it started; one whose parent has ended before is not found, as at the timeout. One that this program may not end, as with `sudo`, goes on, and the result is `Stopped` after about a second all the same.
`Wait` and `WaitFor` can be called by several threads, and again: the result stays. `WaitFor(0)` says whether it is there. A program that is still running goes on when this one ends.

For a program that the user talks to, or one that goes on while this one does something else:

```dafny
var server := Process.Begin("npm", ["run", "dev"], Process.Defaults.(workingDirectory := Some("web")));
if server.Success? {
  // …
  server.value.Stop();                           // and those that it started
}
```

It has the terminal of this program: nothing is redirected, and `input`, the timeout and `mostOutput` are not used. `Wait()` gives its exit
code, `HasEnded()` says whether there is one. It does not end with this program by itself.

For a program that answers, line by line:

```dafny
var it := Process.Talk("node", ["helper.mjs"]);
if it.Success? {
  var _ := it.value.Say("{\"what\": \"look\"}");  // false when it does not listen any more
  var line := it.value.Hear(5_000);             // Success(Some(line)), Success(None) at the end, or Failure(Timeout)
  it.value.Stop();                              // ends its input; after 5 s, also the program, if it still runs, and those that it started
}
```

Lines are UTF-8. What it writes as an error goes to the errors of this program. `options` are as above, without `input`, the timeout and `mostOutput`. A line of any length is held in memory, so talk only to programs that you chose.

`datatype Error = NotFound(path) | PermissionDenied(path) | Timeout | TooMuchOutput(limit) | Stopped | InvalidArgument | Other(message)`, as text with
`Process.Describe`.

Tested on Linux only. On Windows the lookup of the command is left to .NET.
