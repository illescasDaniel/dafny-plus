// derive: writes the schemas and tables of annotated datatypes.
//   derive FILE...           for Model.dfy, writes Model.derived.dfy next to it
//   derive --check FILE...   writes nothing, and fails when one of them is not up to date
// A file without annotated datatypes is left alone. Exit code 0, or 1 when something is wrong.
module Derive {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Text
  import Source = DeriveSource
  import Code = DeriveCode

  const Ending := ".derived.dfy"

  function Target(file: string): string {
    if Text.EndsWith(file, ".dfy") && |file| >= 4 then file[..|file| - 4] + Ending else file + Ending
  }

  function Describe(error: Files.Error): string {
    error.path + ": " +
    match error
    case NotFound(_) => "there is no such file"
    case PermissionDenied(_) => "permission denied"
    case IsADirectory(_) => "this is a folder"
    case InvalidText(_) => "not a text in UTF-8"
    case Other(_, message) => message
    case _ => "cannot be used"
  }

  // None when there is nothing to write.
  method CodeFor(file: string) returns (r: Result<Option<string>, string>) {
    var text := Files.ReadText(file);
    if text.Failure? { return Failure(Describe(text.error)); }
    var found := Source.Read(text.value);
    var code := match found
      case Failure(error) => Failure(error)
      case Success(all) => if |all| == 0 then Success("") else Code.FileCode(Path.FileName(file), all);
    match code {
      case Failure(error) => return Failure(file + "(" + Format.Nat(error.line) + "): " + error.message);
      case Success(text) => return Success(if text == "" then None else Some(text));
    }
  }

  // What was done, if anything.
  method Update(file: string, check: bool) returns (r: Result<string, string>) {
    var code :- CodeFor(file);
    var target := Target(file);
    var there := Files.Exists(target);
    if code.None? {
      return if there then Failure(target + ": " + file + " has no annotated datatypes any more, delete this file") else Success("");
    }
    if there {
      var before := Files.ReadText(target);
      if before == Success(code.value) { return Success(""); }
    }
    if check { return Failure(target + " is not up to date: run scripts/derive.sh " + file); }
    var written := Files.WriteText(target, code.value);
    return match written
      case Success(_) => Success(target)
      case Failure(error) => Failure(Describe(error));
  }

  method Main() {
    var arguments := Env.Args();
    var check := |arguments| > 0 && arguments[0] == "--check";
    var files := if check then arguments[1..] else arguments;
    if |files| == 0 {
      var _ := Console.WriteError("usage: derive [--check] FILE.dfy ...\n");
      Env.Exit(2);
    }
    var failed := false;
    for i := 0 to |files| {
      if !Text.EndsWith(files[i], Ending) {
        var done := Update(files[i], check);
        if done.Failure? {
          failed := true;
          var _ := Console.WriteErrorLine(done.error);
        } else if done.value != "" {
          var _ := Console.WriteLine(done.value);
        }
      }
    }
    if failed { Env.Exit(1); }
  }
}
