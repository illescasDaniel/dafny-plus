# Plus.Env

The process environment. Externs in `EnvExterns.cs`.

```dafny
import Plus.Env

var home := Env.Get("HOME");            // Option<string>
var all := Env.All();                   // map<string, string>
var args := Env.Args();                 // seq<string>, without the program name
var cwd := Env.CurrentDirectory();      // Result<string, Env.Error>
var here := Env.ProgramFolder();        // of the executable, for files that come with it
Env.Exit(2);                            // never returns
```

- `Exit(code: uint8)` flushes standard output and error, then ends the process. Its contract is
  `ensures false` (`{:axiom}` on the extern): the verifier treats the code after a call as
  unreachable. This is the only trusted contract of the module.
- `Args()` reads the process command line; it does not depend on how `Main` is declared.
- `datatype Error = NotFound | PermissionDenied | Unavailable(message: string)` (only
  `CurrentDirectory` can fail).

Tested by `tests/SysTests.dfy`; `Args` and `Exit` by the programs in `examples/`.
