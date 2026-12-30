// dafny-plus derive: writes the schemas and tables of annotated datatypes, and the test methods of scenarios. Other files are left alone.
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
  import Scenarios = DeriveScenarios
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
        if all.Failure? { return Failure(At(files[j], all.error)); }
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

  function At(file: string, error: Source.Error): string { file + "(" + Format.Nat(error.line) + "): " + error.message }

  // The methods with {:site} in the folder of this file and in those inside of it. When there are none, those of the folder around it, and so on, up to
  // the project.
  method SitesNear(file: string) returns (r: Result<seq<Source.Declaration>, string>)
    decreases *
  {
    var here := Env.CurrentDirectory();
    var project := ProjectOf(file);
    var folder := Path.Parent(file).GetOr(".");
    if folder == "" { folder := "."; }
    if here.Failure? || project.None? { r := SitesIn(folder); return; }
    folder := Project.Absolute(here.value, folder);
    while true
      decreases *
    {
      var found :- SitesIn(folder);
      var up := Path.Parent(folder).GetOr("");
      if found != [] || folder == project.value || up == project.value || up in ["", "/", folder] { return Success(found); }
      folder := up;
    }
  }

  method SitesIn(folder: string) returns (r: Result<seq<Source.Declaration>, string>)
    decreases *
  {
    var found := [];
    var files := Folders.Within([folder], [".dfy"]);
    for i := 0 to |files| {
      var text := Files.ReadText(files[i]);
      if text.Failure? { return Failure(Folders.Describe(text.error)); }
      if !Text.Contains(text.value, "{:site}") { continue; }
      var all := Source.Read(text.value);
      if all.Failure? { return Failure(At(files[i], all.error)); }
      found := found + Code.Chosen(all.value, Scenarios.IsSite);
    }
    return Success(found);
  }

  // The derived file, and the one for a page. None when there is nothing to write.
  method CodeFor(file: string) returns (r: Result<(Option<string>, Option<string>), string>)
    decreases *
  {
    var text := Files.ReadText(file);
    if text.Failure? { return Failure(Folders.Describe(text.error)); }
    var read := Source.Read(text.value);
    if read.Failure? { return Failure(At(file, read.error)); }
    if read.value == [] { return Success((None, None)); }
    var tests := "";
    if exists d <- read.value :: Scenarios.IsScenario(d) {
      var sites :- SitesNear(file);
      var made := Scenarios.FileCode(read.value, sites);
      if made.Failure? { return Failure(At(file, made.error)); }
      tests := made.value;
    }
    var found := Code.Chosen(read.value, (d: Source.Declaration) => !Scenarios.IsForTests(d));
    var others :- Others(file, Code.Wanted(found));
    var isForPage := HasView(file);
    var program := if found == [] then Success("") else Code.FileCode(Path.FileName(file), found, others);
    if program.Failure? { return Failure(At(file, program.error)); }
    var forPage := if isForPage then Code.PageCode(Path.FileName(file), found, others) else Success("");
    if forPage.Failure? { return Failure(At(file, forPage.error)); }
    match (if tests == "" then program.value
           else (if program.value == "" then Code.Line("// Written by derive, from the scenarios in " + Path.FileName(file) + ". Change those, and run it again.") else program.value + "\n") + tests,
           forPage.value) {
      case (program, page) => return Success((if program == "" then None else Some(program), if page == "" then None else Some(page)));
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
    var program :- Bring(file, Target(file), code.0, "annotated datatypes and no scenarios", check);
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
