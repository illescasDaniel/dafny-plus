// dafny-plus derive: writes the schemas and tables of annotated datatypes. A file without annotated datatypes is left alone.
module Derive {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Text
  import Folders = ToolFolders
  import Source = DeriveSource
  import Code = DeriveCode
  import Project = ToolProject

  const Ending := ".derived.dfy"
  // Of Calls.dfy, in a project with a page in Dafny: what the page needs to call the functions there.
  const PageEnding := ".page.derived.dfy"

  function Target(file: string, ending: string := Ending): string {
    if Text.EndsWith(file, ".dfy") && |file| >= 4 then file[..|file| - 4] + ending else file + ending
  }

  // The folder of the project that has this file: the nearest one with a lemmata.toml.
  method ProjectOf(file: string) returns (folder: Option<string>) {
    var here := Env.CurrentDirectory();
    if here.Failure? { return None; }
    var names := Path.Components(Project.Absolute(here.value, file));
    for i := |names| downto 0 {
      var up := "/" + Text.Join(names[..i], "/");
      var there := Files.Exists(Path.Join(up, "lemmata.toml"));
      if there { return Some(up); }
    }
    return None;
  }

  // Where the datatypes of a project are: its own src, and those of its packages.
  method Sources(folder: string) returns (r: Result<seq<string>, string>) {
    var toml := Files.ReadText(Path.Join(folder, "lemmata.toml"));
    if toml.Failure? { return Failure(Folders.Describe(toml.error)); }
    var manifest := Project.ReadManifest(toml.value);
    if manifest.Failure? { return Failure(Path.Join(folder, "lemmata.toml") + ", " + manifest.error); }
    var folders := manifest.value.folders;
    var all := [Path.Join(folder, "src")] + seq(|folders|, i requires 0 <= i < |folders| => Path.Join(Project.Absolute(folder, folders[i]), "src"));
    var restored := Files.List(Path.Join(folder, "deps"));
    if restored.Success? {
      all := all + seq(|restored.value|, i requires 0 <= i < |restored.value| => Path.JoinAll([folder, "deps", restored.value[i], "src"]));
    }
    return Success(all);
  }

  // The datatypes with these names in the other files of the project and in its packages.
  method Others(file: string, names: seq<string>) returns (r: Result<seq<Source.Declaration>, string>)
    decreases *
  {
    var project := ProjectOf(file);
    if |names| == 0 || project.None? { return Success([]); }
    var folders :- Sources(project.value);
    var found := [];
    for i := 0 to |folders| {
      var there := Files.IsDirectory(folders[i]);
      var files := [];
      if there { files := Folders.Within([folders[i]], [".dfy"]); }
      for j := 0 to |files| {
        var text := Files.ReadText(files[j]);
        if text.Failure? { return Failure(Folders.Describe(text.error)); }
        if Text.EndsWith(files[j], Ending) || !(exists name <- names :: Text.Contains(text.value, name)) { continue; }
        var all := Source.Read(text.value);
        if all.Failure? { return Failure(files[j] + "(" + Format.Nat(all.error.line) + "): " + all.error.message); }
        found := found + all.value;
      }
    }
    return Success(found);
  }

  // Whether the project of this file has a page in Dafny.
  method HasView(file: string) returns (r: bool) {
    var project := ProjectOf(file);
    if project.None? { return false; }
    var toml := Files.ReadText(Path.Join(project.value, "lemmata.toml"));
    if toml.Failure? { return false; }
    var manifest := Project.ReadManifest(toml.value);
    return manifest.Success? && manifest.value.view.name != "";
  }

  // The derived file, and the one for a page. None when there is nothing to write.
  method CodeFor(file: string) returns (r: Result<(Option<string>, Option<string>), string>)
    decreases *
  {
    var text := Files.ReadText(file);
    if text.Failure? { return Failure(Folders.Describe(text.error)); }
    var found := Source.Read(text.value);
    var others := [];
    if found.Success? { others :- Others(file, Code.Wanted(found.value)); }
    if found == Success([]) { return Success((None, None)); }
    var isForPage := HasView(file);
    var code := match found
      case Failure(error) => Failure(error)
      case Success(all) =>
        var program :- Code.FileCode(Path.FileName(file), all, others);
        var page :- if isForPage then Code.PageCode(Path.FileName(file), all, others) else Success("");
        Success((program, page));
    match code {
      case Failure(error) => return Failure(file + "(" + Format.Nat(error.line) + "): " + error.message);
      case Success((program, page)) => return Success((if program == "" then None else Some(program), if page == "" then None else Some(page)));
    }
  }

  // What was done, if anything.
  method Update(file: string, check: bool) returns (r: Result<string, string>)
    decreases *
  {
    var code :- CodeFor(file);
    if code.0.Some? && Text.EndsWith(file, ".page.dfy") {
      return Failure(file + ": what derive writes for it would have the name of a file for a page, " + Target(file) + ": give it a name without .page");
    }
    var program :- Bring(file, Target(file), code.0, "annotated datatypes", check);
    var page :- Bring(file, Target(file, PageEnding), code.1, "functions with {:call} for a page in Dafny", check);
    return Success(program + (if program != "" && page != "" then "\n" else "") + page);
  }

  // One file as it should be.
  method Bring(file: string, target: string, code: Option<string>, what: string, check: bool) returns (r: Result<string, string>) {
    var there := Files.Exists(target);
    if code.None? {
      return if there then Failure(target + ": " + file + " has no " + what + " any more, delete this file") else Success("");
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
    var source := (if Text.EndsWith(derived, PageEnding) && |derived| >= |PageEnding| then derived[..|derived| - |PageEnding|] else derived[..|derived| - |Ending|]) + ".dfy";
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
