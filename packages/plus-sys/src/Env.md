# Plus.Env

The process environment. Externs in `EnvExterns.cs`.

```dafny
import Plus.Env

var home := Env.Get("HOME");            // Option<string>
var all := Env.All();                   // map<string, string>
var args := Env.Args();                 // seq<string>, without the program name
var cwd := Env.CurrentDirectory();      // Result<string, Env.Error>
var here := Env.ProgramFolder();        // of the executable, for files that come with it
var places := Env.PlacesOf("notes");    // Option<Env.Places>: `data` and `cache`, folders of this user for the program
var system := Env.RunsOn();             // Env.Linux, MacOS, Windows or Other
Env.Exit(2);                            // never returns
```

- `Exit(code: uint8)` flushes standard output and error, then ends the process. Its contract is
  `ensures false` (`{:axiom}` on the extern): the verifier treats the code after a call as
  unreachable. This is the only trusted contract of the module.
- `PlacesOf(program)` is where each system wants the files of a program: `~/.local/share/notes` and `~/.cache/notes`, or what `$XDG_DATA_HOME` and
  `$XDG_CACHE_HOME` say, on Linux; `~/Library/Application Support/notes` and `~/Library/Caches/notes` on macOS; `%LOCALAPPDATA%\notes` and `Cache` in it on
  Windows. It makes no folders. `PlacesFor` is the same as a function, for tests.
- `Args()` reads the process command line; it does not depend on how `Main` is declared.
- `datatype Error = NotFound | PermissionDenied | Unavailable(message: string)` (only
  `CurrentDirectory` can fail).

Tested by `tests/SysTests.dfy`; `Args` and `Exit` by the programs in `examples/`.
