// dafny-plus derive: writes the schemas and tables of annotated datatypes. A file without annotated datatypes is left alone.
module Derive {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Text
  import Folders = ToolFolders
  import Source = DeriveSource
  import Code = DeriveCode

  const Ending := ".derived.dfy"

  function Target(file: string): string {
    if Text.EndsWith(file, ".dfy") && |file| >= 4 then file[..|file| - 4] + Ending else file + Ending
  }

  // None when there is nothing to write.
  method CodeFor(file: string) returns (r: Result<Option<string>, string>) {
    var text := Files.ReadText(file);
    if text.Failure? { return Failure(Folders.Describe(text.error)); }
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
    if check { return Failure(target + " is not up to date: run dafny-plus derive " + file); }
    var written := Files.WriteText(target, code.value);
    return match written
      case Success(_) => Success(target)
      case Failure(error) => Failure(Folders.Describe(error));
  }

  // A derived file is made again with the file that it comes from. When that is gone, so should this be.
  method CheckOrphan(derived: string) returns (r: Result<string, string>)
    requires Text.EndsWith(derived, Ending) && |derived| >= |Ending|
  {
    var source := derived[..|derived| - |Ending|] + ".dfy";
    var there := Files.Exists(source);
    return if there then Success("") else Failure(derived + ": there is no " + source + " any more, delete this file");
  }

  // Whether everything is as it should be, after writing what was not, or with `check` without writing.
  method Run(paths: seq<string>, check: bool) returns (ok: bool)
    decreases *
  {
    var files := Folders.Within(paths, [".dfy"]);
    ok := true;
    for i := 0 to |files| {
      var done;
      if Text.EndsWith(files[i], Ending) && |files[i]| >= |Ending| {
        done := CheckOrphan(files[i]);
      } else {
        done := Update(files[i], check);
      }
      if done.Failure? {
        ok := false;
        var _ := Console.WriteErrorLine(done.error);
      } else if done.value != "" {
        var _ := Console.WriteLine(done.value);
      }
    }
  }
}
