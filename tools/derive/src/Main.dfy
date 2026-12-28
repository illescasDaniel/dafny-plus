// derive: writes the schemas and tables of annotated datatypes.
//   derive FILE|FOLDER...           for Model.dfy, writes Model.derived.dfy next to it
//   derive --check FILE|FOLDER...   writes nothing, and fails when one of them is not up to date
// A file without annotated datatypes is left alone. Exit code 0; 1 when something is wrong; 2 for wrong arguments.
module Derive {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Sort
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
    if check { return Failure(target + " is not up to date: run derive on " + file); }
    var written := Files.WriteText(target, code.value);
    return match written
      case Success(_) => Success(target)
      case Failure(error) => Failure(Describe(error));
  }

  // Folders that hold no sources of the project.
  const Left := ["bin", "obj", "deps"]

  // The .dfy files of these files and folders.
  method Sources(paths: seq<string>) returns (files: seq<string>)
    decreases *
  {
    files := [];
    var todo := paths;
    while |todo| > 0
      decreases *
    {
      var path := todo[0];
      todo := todo[1..];
      var folder := Files.IsDirectory(path);
      if !folder {
        files := files + [path];
      } else {
        var names := Files.List(path);
        if names.Success? {
          for i := 0 to |names.value| {
            var name := names.value[i];
            var inside := Path.Join(path, name);
            var deeper := Files.IsDirectory(inside);
            if deeper && !(name in Left) && !Text.StartsWith(name, ".") { todo := todo + [inside]; }
            if !deeper && Text.EndsWith(name, ".dfy") { files := files + [inside]; }
          }
        } else {
          files := files + [path];   // reading it says what is wrong
        }
      }
    }
  }

  // A derived file is made again with the file that it comes from. When that is gone, so should this be.
  method CheckOrphan(derived: string) returns (r: Result<string, string>)
    requires Text.EndsWith(derived, Ending) && |derived| >= |Ending|
  {
    var source := derived[..|derived| - |Ending|] + ".dfy";
    var there := Files.Exists(source);
    return if there then Success("") else Failure(derived + ": there is no " + source + " any more, delete this file");
  }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    var options := Sort.Where(arguments, (a: string) => Text.StartsWith(a, "-"));
    var paths := Sort.Where(arguments, (a: string) => !Text.StartsWith(a, "-"));
    var check := options == ["--check"];
    if |paths| == 0 || (options != [] && !check) {
      var _ := Console.WriteError("usage: derive [--check] FILE.dfy|FOLDER ...\n");
      Env.Exit(2);
    }
    var files := Sources(paths);
    var failed := false;
    for i := 0 to |files| {
      var done;
      if Text.EndsWith(files[i], Ending) && |files[i]| >= |Ending| {
        done := CheckOrphan(files[i]);
      } else {
        done := Update(files[i], check);
      }
      if done.Failure? {
        failed := true;
        var _ := Console.WriteErrorLine(done.error);
      } else if done.value != "" {
        var _ := Console.WriteLine(done.value);
      }
    }
    if failed { Env.Exit(1); }
  }
}
