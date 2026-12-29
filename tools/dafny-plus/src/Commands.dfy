// dafny-plus verify, test and build: they find the files of a project and of its packages, and run Dafny and .NET on them.
module ToolCommands {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened ToolProject
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Hash
  import Plus.Hex
  import Plus.Path
  import Plus.Process
  import Plus.Random
  import Plus.Sort
  import Plus.Text
  import Plus.Utf8
  import Derive
  import Folders = ToolFolders
  import Literals = ToolLiterals
  import Runtime = ToolRuntime

  // Why a command stops. The program that it ran has said it when `message` is "".
  datatype Stop = Stop(message: string, code: uint8 := 1)

  type Done = Result<(), Stop>

  method Say(text: string) { var _ := Console.WriteErrorLine(text); }

  method Variable(name: string) returns (value: string) {
    var found := Env.Get(name);
    return found.GetOr("");
  }

  method Read(path: string) returns (r: Result<string, Stop>) {
    var text := Files.ReadText(path);
    return text.MapFailure((e: Files.Error) => Stop(Folders.Describe(e)));
  }

  method Write(path: string, text: string) returns (r: Done) {
    var written := Files.WriteText(path, text);
    return written.MapFailure((e: Files.Error) => Stop(Folders.Describe(e)));
  }

  method Create(folder: string) returns (r: Done) {
    var made := Files.CreateDirectory(folder);
    return made.MapFailure((e: Files.Error) => Stop(Folders.Describe(e)));
  }

  // ---------------------------------------------------------------- other programs

  function Missing(program: string): string {
    match program
    case "dotnet" => ": install the .NET SDK, https://dotnet.microsoft.com/download"
    case "lem" => ": lemmata.toml names packages of the Lemmata registry, and lem fetches them, https://github.com/hath995/lemmata-releases"
    case _ => ": install Dafny, or name it in the variable LEM_DAFNY"
  }

  method Start(program: string, arguments: seq<string>, options: Process.Options) returns (r: Result<Process.Output, Stop>) {
    var output := Process.Run(program, arguments, options);
    return match output
      case Success(output) => Success(output)
      case Failure(error) => Failure(Stop(Process.Describe(error) + if error.NotFound? then Missing(program) else "", 127));
  }

  // Runs a program, shows what it wrote, and stops when it failed.
  method Run(program: string, arguments: seq<string>, options: Process.Options := Process.Defaults) returns (r: Done) {
    var output :- Start(program, arguments, options);
    var out, err := output.StdoutText(), output.StderrText();
    if out.Success? { var _ := Console.Write(WithoutNoise(out.value)); } else { var _ := Console.WriteBytes(output.stdout); }
    var _ := Console.Flush();
    if err.Success? { var _ := Console.WriteError(WithoutNoise(err.value)); } else { Say("(what it said is not a text in UTF-8)"); }
    return if output.Succeeded() then Success(()) else Failure(Stop("", if 0 < output.exitCode < 256 then output.exitCode as uint8 else 1));
  }

  // The first line that a program answers, or "" when it failed.
  method Ask(program: string, arguments: seq<string>, options: Process.Options := Process.Defaults) returns (line: string) {
    var output := Process.Run(program, arguments, options);
    if output.Failure? || !output.value.Succeeded() { return ""; }
    var text := output.value.StdoutText();
    var lines := if text.Success? then Text.Lines(text.value) else [];
    return if |lines| == 0 then "" else lines[0];
  }

  method DafnyProgram() returns (program: string) {
    program := Variable("DAFNY");
    if program == "" { program := Variable("LEM_DAFNY"); }
    if program == "" { program := "dafny"; }
  }

  // ---------------------------------------------------------------- the files of a project

  // `mine` are the Dafny files in src/, `theirs` those of the packages, `externs` the C# files of both. All paths are absolute.
  datatype Sources = Sources(folder: string, name: string, options: seq<string>, mine: seq<string>, theirs: seq<string>, externs: seq<string>)

  method Here() returns (r: Result<string, Stop>) {
    var here := Env.CurrentDirectory();
    return here.MapFailure((e: Env.Error) => Stop("the working directory cannot be used"));
  }

  method Find(folders: seq<string>, ending: string) returns (files: seq<string>)
    decreases *
  {
    var there := [];
    for i := 0 to |folders| {
      var exists_ := Files.IsDirectory(folders[i]);
      if exists_ { there := there + [folders[i]]; }
    }
    files := Folders.Within(there, [ending]);
    files := Sort.Distinct(Sort.Sorted(files, Sort.Texts()));
  }

  // The path without links, as "../plus-core" in a lemmata.toml starts from there. (In every POSIX system `pwd` is a program too.)
  method Real(folder: string) returns (path: string) {
    var isFolder := Files.IsDirectory(folder);
    if !isFolder { return folder; }
    path := Ask("pwd", ["-P"], Process.Defaults.(workingDirectory := Some(folder)));
    return if Path.IsAbsolute(path) then path else folder;
  }

  method Open(path: string) returns (r: Result<Sources, Stop>)
    decreases *
  {
    var here :- Here();
    var folder := Absolute(here, path);
    folder := Real(folder);
    var toml := Path.Join(folder, "lemmata.toml");
    var there := Files.Exists(toml);
    if !there { return Failure(Stop("there is no lemmata.toml in " + folder, 2)); }
    var text :- Read(toml);
    var read := ReadManifest(text);
    if read.Failure? { return Failure(Stop(toml + ", " + read.error)); }
    var manifest := read.value;
    if !IsProgramName(manifest.name) { return Failure(Stop(toml + ": this name of a package cannot be the name of a program: " + manifest.name)); }

    var packages := [];
    for i := 0 to |manifest.folders| {
      var package := Absolute(folder, manifest.folders[i]);
      var exists_ := Files.IsDirectory(package);
      if !exists_ { return Failure(Stop(toml + ": there is no folder " + package)); }
      packages := packages + [Path.Join(package, "src")];
    }
    if manifest.restored {
      Say("== lem restore");
      var inside := Process.Defaults.(workingDirectory := Some(folder));
      var locked := Files.Exists(Path.Join(folder, "lemmata.lock"));
      if !locked { var _ :- Run("lem", ["lock"], inside); }
      var _ :- Run("lem", ["restore", "--source"], inside);
      var names := Files.List(Path.Join(folder, "deps"));
      if names.Success? {
        for i := 0 to |names.value| { packages := packages + [Path.JoinAll([folder, "deps", names.value[i], "src"])]; }
      }
    }
    var src := Path.Join(folder, "src");
    var mine := Find([src], ".dfy");
    if |mine| == 0 { return Failure(Stop("there are no .dfy files in " + src)); }
    var theirs := Find(packages, ".dfy");
    var code := Find([src] + packages, ".cs");
    var dafny := mine + theirs;
    // `lem test` and `lem run` leave X.cs next to X.dfy.
    var externs := Sort.Where(code, (file: string) => |file| >= 3 && !(file[..|file| - 3] + ".dfy" in dafny));
    return Success(Sources(folder, manifest.name, WithDefaults(manifest.options, ["--standard-libraries"]), mine, theirs, externs));
  }

  // The files that were asked for, or those of `folder` when there were none.
  method Asked(paths: seq<string>, folder: string) returns (r: Result<seq<string>, Stop>)
    decreases *
  {
    if |paths| == 0 {
      var files := Find([folder], ".dfy");
      return if |files| == 0 then Failure(Stop("there are no .dfy files in " + folder)) else Success(files);
    }
    var here :- Here();
    var files := [];
    for i := 0 to |paths| {
      var file := Absolute(here, paths[i]);
      var there := Files.Exists(file);
      var isFolder := Files.IsDirectory(file);
      if !there || isFolder || !Text.EndsWith(file, ".dfy") { return Failure(Stop(paths[i] + ": there is no such .dfy file", 2)); }
      files := files + [file];
    }
    return Success(Sort.Distinct(files));
  }

  // ---------------------------------------------------------------- verify

  function Libraries(files: seq<string>): seq<string> {
    if |files| == 0 then [] else ["--library", files[0]] + Libraries(files[1..])
  }

  method Verify(arguments: Arguments) returns (r: Done)
    decreases *
  {
    var project :- Open(".");
    // Dafny does not see that a derived file is older than its datatypes.
    var ok := Derive.Run(["src"], true);
    if !ok { return Failure(Stop("")); }
    var files :- Asked(arguments.paths, Path.Join(project.folder, "src"));
    var others := Sort.Where(project.theirs + project.mine, (file: string) => !(file in files));
    var dafny := DafnyProgram();
    r := Run(dafny, ["verify"]
      + WithDefaults(arguments.dafny, project.options + ["--allow-warnings", "--cores:2", "--verification-time-limit:60"])
      + Libraries(others) + files);
  }

  // ---------------------------------------------------------------- test

  method Test(arguments: Arguments) returns (r: Done)
    decreases *
  {
    var project :- Open(".");
    var tests :- Asked(arguments.paths, Path.Join(project.folder, "tests"));
    var temporary := Variable("TMPDIR");
    var id := Random.Uuid();
    var here :- Here();
    var work := Absolute(here, Path.Join(if temporary == "" then "/tmp" else temporary, "dafny-plus-" + id));
    var _ :- Create(work);
    // How the project that Dafny makes finds the packages of .NET that lem projects name there.
    var props := Path.Join(project.folder, "Directory.Build.props");
    var there := Files.Exists(props);
    var dafny := DafnyProgram();
    r := Run(dafny, ["test"]
      + WithDefaults(arguments.dafny, project.options + ["--no-verify", "--allow-warnings", "--cores:2", "--output:" + Path.Join(work, "tests")])
      + Sort.Distinct(project.theirs + project.mine + tests) + project.externs,
      if there then Process.Defaults.(environment := map["DirectoryBuildPropsPath" := props]) else Process.Defaults);
    Folders.Remove(work);
  }

  // ---------------------------------------------------------------- build

  // The folder of dafny-plus in the cache of this user.
  method Cache() returns (r: Result<string, Stop>) {
    var cache := Variable("XDG_CACHE_HOME");
    var home := Variable("HOME");
    if cache == "" && home == "" { return Failure(Stop("neither HOME nor XDG_CACHE_HOME is set")); }
    return Success(Path.Join(if cache == "" then Path.Join(home, ".cache") else cache, "dafny-plus"));
  }

  // A folder for `folder` in there.
  method Cached(folder: string) returns (r: Result<string, Stop>) {
    var cache :- Cache();
    var id := Hex.OfBytes(Hash.Sha256(Utf8.Encode(folder)));
    return Success(Path.JoinAll([cache, "native", if |id| > 16 then id[..16] else id]));
  }

  // The files of a project, or those that are named: the first one gives the program its name.
  method Sorted(paths: seq<string>) returns (r: Result<Sources, Stop>)
    decreases *
  {
    var single := if |paths| == 1 then paths[0] else ".";
    var isFolder := Files.IsDirectory(single);
    if |paths| <= 1 && isFolder {
      r := Open(single);
      return;
    }
    var here :- Here();
    var mine, externs := [], [];
    for i := 0 to |paths| {
      var file := Absolute(here, paths[i]);
      var there := Files.Exists(file);
      if there && Text.EndsWith(file, ".dfy") { mine := mine + [file]; }
      else if there && Text.EndsWith(file, ".cs") { externs := externs + [file]; }
      else { return Failure(Stop(paths[i] + ": there is no such .dfy or .cs file, or it is one of several folders", 2)); }
    }
    if |mine| == 0 { return Failure(Stop("there is no .dfy file", 2)); }
    var name := Path.Stem(mine[0]);
    if !IsProgramName(name) { return Failure(Stop(name + " cannot be the name of a program", 2)); }
    return Success(Sources(Path.Parent(mine[0]).GetOr("/"), name, [], Sort.Distinct(mine), [], Sort.Distinct(externs)));
  }

  method Build(arguments: Arguments) returns (r: Done)
    decreases *
  {
    var project :- Sorted(arguments.paths);
    var isProject := |arguments.paths| == 0 || !Text.EndsWith(arguments.paths[0], ".dfy");
    var here :- Here();
    var out := if arguments.out != "" then Absolute(here, arguments.out)
               else Path.Join(if isProject then project.folder else here, "bin");

    var work := Path.Join(project.folder, ".dafny-native");
    if !isProject { work := Path.Join(work, project.name); }
    // .NET and its native build fail in a folder with a space, a quote or a bracket in its path: "Platform linker not found".
    if !IsEasyPath(work) { work :- Cached(work); }
    var generated, temporary := Path.Join(work, "gen"), Path.Join(work, "tmp");
    Folders.Remove(generated);
    var _ :- Create(generated);
    var _ :- Create(temporary);
    var _ :- Create(out);
    // On the disk of the project: /tmp can be small. No properties of the project either: those are for `lem test` and `lem run`.
    var environment := Process.Defaults.(environment := map["TMPDIR" := temporary, "DirectoryBuildPropsPath" := ""]);
    // NuGet keeps its locks in the temporary folder. Two builds that unpack the same package at the same time must see
    // each other's, or one of them fails.
    var scratch := Variable("NUGET_SCRATCH");
    var cache := Cache();
    if scratch == "" && cache.Success? {
      environment := environment.(environment := environment.environment["NUGET_SCRATCH" := Path.Join(cache.value, "nuget")]);
    }

    Say("== dafny translate");
    var dafny := DafnyProgram();
    var _ :- Run(dafny, ["translate", "cs"]
      + WithDefaults(arguments.dafny, project.options + ["--include-runtime", "--output:" + Path.Join(generated, project.name)])
      + Sort.Distinct(project.mine + project.theirs), environment);
    var program := Path.Join(generated, project.name + ".cs");
    var translated :- Read(program);
    var code := Literals.WithoutTests(translated);
    if !arguments.isPlain {
      var folder := Env.ProgramFolder();
      var sequences := Files.ReadText(Path.Join(folder, "Sequences.cs"));
      var faster := None;
      if sequences.Success? { faster := Runtime.WithSequences(code, sequences.value); }
      if faster.Some? {
        code := Literals.WithParts(faster.value);
      } else {
        Say("note: " + (if sequences.Success? then "this is not the C# of Dafny 4.11" else "Sequences.cs is not next to dafny-plus")
            + ", so the program gets the sequences of Dafny, which are slower");
      }
      code := Literals.WithConstants(code);
      code := Literals.WithHalts(code);
      code := Literals.WithTexts(code);
      code := Literals.WithShorts(code);
    }
    var _ :- Write(program, code);

    var web, packages, libraries := false, [], [];
    var hasMain := Text.Contains(code, "\nclass __CallToMain {");
    for i := 0 to |project.externs| {
      var code :- Read(project.externs[i]);
      hasMain := hasMain || Text.Contains(code, " Main(");
      web := web || Text.Contains(code, "Microsoft.AspNetCore.");
      packages := packages + PackagesIn(code);
      libraries := libraries + LibrariesIn(code);
    }
    if !hasMain { return Failure(Stop("there is no `method Main()`, where a program begins")); }
    var linked := [];
    var compiler := Variable("CC");
    var words := Text.Words(if compiler == "" then "cc" else compiler);
    for i := 0 to |libraries| {
      var library := libraries[i];
      var archive := "";
      if |words| > 0 { archive := Ask(words[0], words[1..] + ["-print-file-name=" + library.archive]); }
      var there := Files.Exists(archive);
      if there && Path.IsAbsolute(archive) {
        linked := linked + [library.(archive := archive)];
      } else {
        Say("note: no " + library.archive + " on this machine: lib" + library.name + ".so goes next to the executable, which needs it");
      }
    }

    var version :- Start("dotnet", ["--version"], Process.Defaults);
    var major := Text.Split(version.StdoutText().GetOr(""), '.')[0];
    if major == "" { return Failure(Stop("dotnet --version does not say a version: is the .NET SDK installed?")); }
    var file := Path.Join(work, project.name + ".csproj");
    var _ :- Write(file, ProjectFile(project.name, major, project.externs, web, Latest(packages), linked));
    // .NET takes the nearest file with these names, which would be one of the user.
    var _ :- Write(Path.Join(work, "Directory.Build.props"), "<Project />\n");
    var _ :- Write(Path.Join(work, "Directory.Build.targets"), "<Project />\n");

    Say("== dotnet publish (Native AOT)");
    var _ :- Run("dotnet", ["publish", file, "-c", "Release", "-o", Escaped(out), "--nologo", "-v", "quiet"]
      + (if arguments.runtime == "" then [] else ["-r", arguments.runtime]), environment);
    for i := 0 to |linked| {   // part of the executable, so not needed
      var _ := Files.Delete(Path.Join(out, "lib" + linked[i].name + ".so"));
    }
    var _ := Console.WriteLine(Path.Join(out, project.name));
    return Success(());
  }
}
