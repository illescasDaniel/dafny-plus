// Plus.Env: the process environment — variables, arguments, working directory, exit.
// Thin externs (EnvExterns.cs).
module Plus.Env {
  import opened Std.Wrappers
  import opened Std.BoundedInts

  datatype Error =
    // The working directory no longer exists.
    | NotFound
    | PermissionDenied
    // Any other failure reported by the operating system.
    | Unavailable(message: string)

  // The value of an environment variable; None when it is not set.
  method {:extern "Plus.EnvExterns", "Get"} Get(name: string) returns (value: Option<string>)

  // All environment variables.
  method {:extern "Plus.EnvExterns", "All"} All() returns (variables: map<string, string>)

  // The command-line arguments, without the program name.
  method {:extern "Plus.EnvExterns", "Args"} Args() returns (arguments: seq<string>)

  // Flushes standard output and ends the process with this exit code. Never returns, which is
  // what `ensures false` states: code after a call is unreachable.
  method {:extern "Plus.EnvExterns", "Exit"} {:axiom} Exit(code: uint8)
    ensures false

  // The absolute path of the working directory.
  method {:extern "Plus.EnvExterns", "CurrentDirectory"} CurrentDirectory() returns (r: Result<string, Error>)

  // The absolute path of the folder with the program, for files that come with it. "" if there is none.
  method {:extern "Plus.EnvExterns", "ProgramFolder"} ProgramFolder() returns (folder: string)
}
