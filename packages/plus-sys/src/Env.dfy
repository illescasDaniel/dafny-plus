// Plus.Env: the process environment — variables, arguments, working directory, exit.
// Thin externs (EnvExterns.cs).
module Plus.Env {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Path
  import Text

  datatype Error =
    // The working directory no longer exists.
    | NotFound
    | PermissionDenied
    // Any other failure reported by the operating system.
    | Unavailable(message: string)

  // Other: an old or rare one, such as FreeBSD.
  datatype Platform = Linux | MacOS | Windows | Other

  // The system that the program runs on.
  method {:extern "Plus.EnvExterns", "RunsOn"} RunsOn() returns (platform: Platform)

  // Where a program keeps what belongs to one user: `data` has to stay, and the system or the user may delete `cache` at any time.
  datatype Places = Places(data: string, cache: string)

  // The folders of this program, such as "notes", for the user who runs it. Nobody makes them here. None: nobody knows where the home of the user is.
  method PlacesOf(program: string) returns (places: Option<Places>)
    requires Path.IsName(program)
  {
    var platform := RunsOn();
    var variables := All();
    return PlacesFor(platform, variables, program);
  }

  // $XDG_DATA_HOME and $XDG_CACHE_HOME count where they are usual, when they are whole paths, as the XDG Base Directory Specification has it.
  function PlacesFor(platform: Platform, variables: map<string, string>, program: string): Option<Places>
    requires Path.IsName(program)
  {
    var whole := (name: string) => if name in variables && Path.IsAbsolute(variables[name]) then Some(variables[name]) else None;
    var inHome := (folder: string) => match whole("HOME") case Some(home) => Some(Path.JoinAll([home, folder])) case None => None;
    match platform
    case Windows =>
      var local :- if "LOCALAPPDATA" in variables && variables["LOCALAPPDATA"] != "" then Some(Text.Replace(variables["LOCALAPPDATA"], "\\", "/")) else None;
      Some(Places(Path.JoinAll([local, program]), Path.JoinAll([local, program, "Cache"])))
    case MacOS =>
      var library :- inHome("Library");
      Some(Places(Path.JoinAll([library, "Application Support", program]), Path.JoinAll([library, "Caches", program])))
    case _ =>
      var data :- if whole("XDG_DATA_HOME").Some? then whole("XDG_DATA_HOME") else inHome(".local/share");
      var cache :- if whole("XDG_CACHE_HOME").Some? then whole("XDG_CACHE_HOME") else inHome(".cache");
      Some(Places(Path.JoinAll([data, program]), Path.JoinAll([cache, program])))
  }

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
