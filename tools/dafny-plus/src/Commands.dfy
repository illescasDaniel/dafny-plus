// dafny-plus verify, test and build: they find the files of a project and of its packages, and run Dafny and .NET on them.
module ToolCommands {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened ToolProject
  import Plus.Clock
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Hash
  import Plus.Hex
  import Plus.Parse
  import Plus.Path
  import Plus.Process
  import Plus.Random
  import Plus.Sort
  import Plus.Text
  import Plus.Utf8
  import Derive
  import Archives = ToolArchives
  import Folders = ToolFolders
  import Hints = ToolHints
  import Installers = ToolInstallers
  import Literals = ToolLiterals
  import Machine = ToolMachine
  import Needed = ToolNeeded
  import Runtime = ToolRuntime
  import Script = ToolScript
  import Seeds = ToolSeeds
  import Standard = ToolStandard
  import Tables = ToolTables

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
    var said;
    r, said := Heard(program, arguments, options);
  }

  // And what it said. `files`: those of Dafny in which a name can be that it did not find.
  method Heard(program: string, arguments: seq<string>, options: Process.Options := Process.Defaults, files: seq<string> := []) returns (r: Done, said: string) {
    var started := Start(program, arguments, options);
    if started.Failure? { return Failure(started.error), ""; }
    var output := started.value;
    said := Show(output, files);
    r := if output.Succeeded() then Success(()) else Failure(Stop("", if 0 < output.exitCode < 256 then output.exitCode as uint8 else 1));
  }

  // Shows what a program wrote, and says it again.
  method Show(output: Process.Output, files: seq<string>) returns (said: string) {
    var out, err := output.StdoutText(), output.StderrText();
    said := WithoutNoise(Utf8.DecodeAll(output.stdout)) + WithoutNoise(Utf8.DecodeAll(output.stderr));
    if out.Success? { var _ := Console.Write(WithoutNoise(out.value)); } else { var _ := Console.WriteBytes(output.stdout); }
    var _ := Console.Flush();
    if err.Success? { var _ := Console.WriteError(WithoutNoise(err.value)); } else { Say("(what it said is not a text in UTF-8)"); }
    var hints := Hints.Hints(said, files);
    for i := 0 to |hints| { Say(hints[i]); }
  }

  // Heard, for Dafny. When it proves something, it waits for its turn first.
  method HeardDafny(arguments: seq<string>, options: Process.Options, files: seq<string>, proves: bool) returns (r: Done, said: string)
    decreases *
  {
    var turn := Success(None);
    if proves { turn := TurnToProve(); }
    if turn.Failure? { return Failure(turn.error), ""; }
    var dafny := DafnyProgram();
    r, said := Heard(dafny, arguments, options, files);
    if turn.value.Some? { turn.value.value.Release(); }
  }

  // The first line that a program answers, or "" when it failed.
  method Ask(program: string, arguments: seq<string>, options: Process.Options := Process.Defaults) returns (line: string) {
    var output := Process.Run(program, arguments, options);
    if output.Failure? || !output.value.Succeeded() { return ""; }
    var text := output.value.StdoutText();
    var lines := if text.Success? then Text.Lines(text.value) else [];
    return if |lines| == 0 then "" else lines[0];
  }

  // Dafny is a .NET program that runs for a few seconds. Without what .NET does to make programs faster that run for long, it needs a third
  // less time.
  method DafnyRuns(options: Process.Options := Process.Defaults) returns (r: Process.Options) {
    var chosen := Env.Get("DOTNET_TieredPGO");
    return if chosen.Some? then options else options.(environment := options.environment["DOTNET_TieredPGO" := "0"]);
  }

  // The options and files that give a command of Dafny its standard library: only what these programs use of it, in the file `to`, or all of
  // it when that cannot be told. Reading all of it takes longer than most commands do.
  method Library(files: seq<string>, options: seq<string>, to: string) returns (all: seq<string>, file: Option<string>)
    decreases *
  {
    var wanted := WithoutLibrary(options);
    if !("--standard-libraries" in options) || "--standard-libraries:false" in options { return options, None; }
    var program := DafnyProgram();
    if !Path.IsAbsolute(program) { program := Ask("sh", ["-c", "command -v \"$1\"", "sh", program]); }
    program := Machine.Resolved(program);
    var library := Machine.Entry(Path.Join(Path.Parent(program).GetOr("/"), "DafnyStandardLibraries.doo"), "program");
    if library.None? { return options, None; }
    var texts := [];
    for i := 0 to |files| {
      var text := Files.ReadText(files[i]);
      if text.Failure? { return options, None; }   // Dafny says it better
      texts := texts + [text.value];
    }
    var some := Standard.For(library.value, texts);
    if some.None? { return options, None; }
    var written := Files.WriteText(to, some.value);
    if written.Failure? { return options, None; }
    return wanted, Some(to);
  }

  // A new folder for files that are only for this command, without a comma in its path: see WithoutCommas.
  method Temporary() returns (r: Result<string, Stop>) {
    var temporary := Variable("TMPDIR");
    var id := Random.Uuid();
    var here :- Here();
    var folder := Absolute(here, Path.Join(if temporary == "" || ',' in temporary then "/tmp" else temporary, "dafny-plus-" + id));
    var _ :- Create(folder);
    return Success(folder);
  }

  method DafnyProgram() returns (program: string) {
    program := Variable("DAFNY");
    if program == "" { program := Variable("LEM_DAFNY"); }
    if program == "" { program := "dafny"; }
  }

  // ---------------------------------------------------------------- the files of a project

  // `mine` are the Dafny files in src/, `theirs` those of the packages, `others` those of them that `build` proves too, `externs` the C# files of all. `trusted` are the names
  // of the packages that it takes as proved: those of dafny-plus, and those of the registry, which checks the proofs of each itself. All paths are absolute.
  // `manifest` is what lemmata.toml says, if there is one.
  datatype Sources = Sources(folder: string, name: string, options: seq<string>, mine: seq<string>, theirs: seq<string>, externs: seq<string>,
                             manifest: Manifest := Manifest(), scripts: seq<string> := [], others: seq<string> := [],
                             trusted: seq<string> := [])
  {
    // The name that embedded files have in the program.
    const embedded := if manifest.view.name != "" then "page" else manifest.embedded
  }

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

  method Restore(folder: string) returns (r: Done) {
    var inside := Process.Defaults.(workingDirectory := Some(folder));
    var locked := Files.Exists(Path.Join(folder, "lemmata.lock"));
    if !locked { var _ :- Run("lem", ["lock"], inside); }
    r := Run("lem", ["restore", "--source"], inside);
  }

  // Waits until fewer than `most` commands hold a file `name` in this folder, and holds one. None: nobody can say whose turn it is, for instance where nothing can be written.
  method Turn(root: string, name: string, most: nat, others: string) returns (turn: Option<Files.Held>)
    requires most > 0
    decreases *
  {
    var _ := Files.CreateDirectory(root);
    var hasWaited := false;
    while true
      decreases *
    {
      for i := 0 to most {
        var held := Files.Hold(Path.Join(root, name + (if i == 0 then "" else "-" + Format.Nat(i)) + ".lock"));
        if held.Failure? { return None; }
        if held.value.Some? { return held.value; }
      }
      if !hasWaited { Say("waiting for " + others); }
      hasWaited := true;
      Clock.Sleep(200);
    }
  }

  // At most DAFNY_PLUS_PROOFS commands of this user prove at the same time: each takes two cores, and some take GB of memory. None: there is no limit.
  method TurnToProve() returns (r: Result<Option<Files.Held>, Stop>)
    decreases *
  {
    var text := Variable("DAFNY_PLUS_PROOFS");
    if text == "" { return Success(None); }
    var most := Parse.Nat(text).GetOr(0);
    if most == 0 { return Failure(Stop("DAFNY_PLUS_PROOFS has to be a number from 1 on, such as 2", 2)); }
    var cache :- Cache();
    var turn := Turn(cache, "proofs", most, "other commands that prove: DAFNY_PLUS_PROOFS is " + text);
    return Success(turn);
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

    var packages, unknown, trusted := [], [], [];
    for i := 0 to |manifest.folders| {
      var package := Absolute(folder, manifest.folders[i]);
      var exists_ := Files.IsDirectory(package);
      if !exists_ { return Failure(Stop(toml + ": there is no folder " + package)); }
      packages := packages + [Path.Join(package, "src")];
      if Path.FileName(package) in Released { trusted := trusted + [Path.FileName(package)]; } else { unknown := unknown + [Path.Join(package, "src")]; }
    }
    if manifest.restored {
      Say("== lem restore");
      var turn := Turn(Path.Join(folder, ".dafny-native"), "restore", 1, "another command that fetches the packages");
      var restored := Restore(folder);
      if turn.Some? { turn.value.Release(); }
      var _ :- restored;
      var names := Files.List(Path.Join(folder, "deps"));
      if names.Success? {
        for i := 0 to |names.value| {
          var package := Path.JoinAll([folder, "deps", names.value[i], "src"]);
          packages := packages + [package];
          trusted := trusted + [names.value[i]];
        }
      }
    }
    var src := Path.Join(folder, "src");
    var mine := Find([src], ".dfy");
    if |mine| == 0 { return Failure(Stop("there are no .dfy files in " + src)); }
    var theirs := Find(packages, ".dfy");
    var others := Find(unknown, ".dfy");
    var code := Find([src] + packages, ".cs");
    var dafny := mine + theirs;
    // `lem test` and `lem run` leave X.cs next to X.dfy.
    var externs := Sort.Where(code, (file: string) => |file| >= 3 && !(file[..|file| - 3] + ".dfy" in dafny));
    var scripts := [];
    if manifest.view.name != "" {
      scripts := Find([src] + packages, ".js");
    }
    return Success(Sources(folder, manifest.name, WithDefaults(manifest.options, ["--standard-libraries"]), mine, theirs, externs, manifest, scripts, others, trusted));
  }

  // With the files that derive writes for these.
  method WithDerived(files: seq<string>) returns (all: seq<string>) {
    all := files;
    for i := 0 to |files| {
      var target := Derive.Target(files[i]);
      var there := Files.Exists(target);
      if there && target !in all { all := all + [target]; }
    }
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

  // The same files, for --library: Dafny takes a comma in a path for the end of it, so those with one are copied to `folder`.
  method WithoutCommas(files: seq<string>, folder: string) returns (r: Result<seq<string>, Stop>)
    ensures r.Success? ==> |r.value| == |files|
  {
    var all := [];
    for i := 0 to |files|
      invariant |all| == i
    {
      var file := files[i];
      if ',' in file {
        var place := Path.Join(folder, "library-" + Format.Nat(i));
        var _ :- Create(place);
        var copy := Path.Join(place, Text.Replace(Path.FileName(file), ",", "-"));
        var _ :- Copy(file, copy);
        file := copy;
      }
      all := all + [file];
    }
    return Success(all);
  }

  method Verify(arguments: Arguments) returns (r: Done)
    decreases *
  {
    if arguments.users && arguments.paths == [] { return Failure(Stop("--users needs the names of files: it proves those that need them too", 2)); }
    var project :- Open(".");
    // Dafny does not see that a derived file is older than its datatypes.
    // Nor that a scenario has no method yet, which `lem test` would leave out without a word.
    var hasTests := Files.IsDirectory(Path.Join(project.folder, "tests"));
    var ok := Derive.Run(["src"] + (if hasTests then ["tests"] else []), true);
    if !ok { return Failure(Stop("")); }
    var files :- Asked(arguments.paths, Path.Join(project.folder, "src"));
    var tests := Find([Path.Join(project.folder, "tests")], ".dfy");
    var users := [];
    if |arguments.paths| > 0 { users :- UsersOf(files, Sort.Where(project.mine + tests, (file: string) => !(file in files))); }
    if arguments.users { files := files + users; }
    var work :- Temporary();
    if arguments.seeds > 0 { r := Measure(project, files, work, arguments, tests); } else { r := Prove(project, files, work, arguments.dafny, tests); }
    Folders.Remove(work);
    if r.Success? { NoteTables(project, files); }
    if r.Success? && users != [] && !arguments.users && arguments.seeds == 0 { Say(NotProved(|files|, users)); }
  }

  // Says which functions make a long list again at each call. Not of tests, and not of a page: its script makes such a list once. With --plain a const is no better.
  method NoteTables(project: Sources, files: seq<string>) {
    if IsOnlyPage(project.manifest) { return; }
    for i := 0 to |files| {
      if files[i] !in project.mine || Text.EndsWith(files[i], ".derived.dfy") { continue; }
      var text := Files.ReadText(files[i]);
      var remarks := Tables.Made(files[i], text.GetOr(""));
      for k := 0 to |remarks| { Say(Tables.Note(remarks[k])); }
    }
  }

  // Those of `others` that need these files: see Needed.dfy.
  method UsersOf(files: seq<string>, others: seq<string>) returns (r: Result<seq<string>, Stop>) {
    var asked :- UnitsOf(files);
    var units :- UnitsOf(others);
    var users := Needed.Users(asked, units);
    return Success(seq(|users|, i requires 0 <= i < |users| => users[i].file));
  }

  // Those of `others` that these files need: see Needed.dfy.
  method NeededBy(files: seq<string>, others: seq<string>) returns (r: Result<seq<string>, Stop>) {
    var asked :- UnitsOf(files);
    var units :- UnitsOf(others);
    var needed := Needed.Needed(asked, units);
    return Success(seq(|needed|, i requires 0 <= i < |needed| => needed[i].file));
  }

  method UnitsOf(files: seq<string>) returns (r: Result<seq<Needed.Unit>, Stop>) {
    var units := [];
    for i := 0 to |files| {
      var text :- Read(files[i]);
      var unit := Needed.UnitOf(files[i], text);
      units := units + [unit];
    }
    return Success(units);
  }

  // Proves these files. What they use from the packages and from other files is taken as proved.
  method Prove(project: Sources, files: seq<string>, work: string, given: seq<string>, tests: seq<string> := []) returns (r: Done)
    decreases *
  {
    var all :- ToProve(project, files, work, tests);
    var environment := DafnyRuns();
    var said;
    r, said := HeardDafny(["verify"] + ToVerify(given, all.0) + all.1, environment, project.theirs + project.mine + tests, true);
  }

  // The options of the project, and these files with those that they need.
  method ToProve(project: Sources, files: seq<string>, work: string, tests: seq<string>) returns (r: Result<(seq<string>, seq<string>), Stop>)
    decreases *
  {
    var others :- NeededBy(files, Sort.Where(project.theirs + project.mine + tests, (file: string) => !(file in files)));
    var options, library := Library(files + others, project.options, Path.Join(work, "Std.dfy"));
    var libraries :- WithoutCommas(others, work);
    return Success((options, Libraries(libraries + (if library.Some? then [library.value] else [])) + files));
  }

  // Proves these files `seeds` times, and says what fails at least once. Code 1: something does. 2: it could not prove, for instance because a type is wrong.
  method Measure(project: Sources, files: seq<string>, work: string, arguments: Arguments, tests: seq<string>) returns (r: Done)
    decreases *
  {
    var all :- ToProve(project, files, work, tests);
    var options := ToMeasure(arguments.dafny, all.0);
    var table := Path.Join(work, "proofs.csv");
    var dafny := DafnyProgram();
    var environment := DafnyRuns();
    var turn :- TurnToProve();
    Say("== dafny measure-complexity, " + Format.Nat(arguments.seeds) + " times");
    var ended := Start(dafny, ["measure-complexity", "--mutations:" + Format.Nat(arguments.seeds), "--log-format:csv;LogFileName=" + table] + options + all.1, environment);
    if turn.Some? { turn.value.Release(); }
    var output :- ended;
    var csv := Files.ReadText(table);
    // 4: a proof has failed.
    if output.exitCode !in [0, 4] || csv.Failure? {
      var _ := Show(output, project.theirs + project.mine + tests);
      return Failure(Stop("", 2));
    }
    var tries := Seeds.Read(csv.value);
    var proofs := Seeds.Proofs(tries);
    var _ := Console.WriteLine(Text.Join(Seeds.Report(proofs, TimeLimit(options)), "\n"));
    return if exists proof <- proofs :: proof.failed > 0 then Failure(Stop("")) else Success(());
  }

  // ---------------------------------------------------------------- test

  method Test(arguments: Arguments) returns (r: Done)
    decreases *
  {
    var project :- Open(".");
    var tests :- Asked(arguments.paths, Path.Join(project.folder, "tests"));
    // The methods for the scenarios are brought up to date, and tried with the files that they come from.
    var derived := Derive.Run(tests, false);
    if !derived { return Failure(Stop("")); }
    tests := WithDerived(tests);
    if |arguments.paths| > 0 {
      var all := Find([Path.Join(project.folder, "tests")], ".dfy");
      var others :- NeededBy(tests, Sort.Where(all, (file: string) => !(file in tests)));
      tests := tests + others;
    }
    var work :- Temporary();
    // How the project that Dafny makes finds packages of .NET: those that the project names for lem, or else those of the externs.
    var props := Path.Join(project.folder, "Directory.Build.props");
    var there := Files.Exists(props);
    if !there {
      var content := PropsFor(project.externs);
      if content.Failure? { Folders.Remove(work); return Failure(content.error); }
      props := Path.Join(work, "Directory.Build.props");
      var written := Write(props, content.value);
      if written.Failure? { Folders.Remove(work); return written; }
    }
    var dafny := DafnyProgram();
    var files := Sort.Distinct(project.theirs + project.mine + tests);
    var options, library := Library(files, project.options, Path.Join(work, "Std.dfy"));
    var variables: map<string, string> := map["DirectoryBuildPropsPath" := props];
    // Without a browser when nobody asks for one, whatever is said around this.
    variables := variables["PLUS_BROWSER" := arguments.browser]["PLUS_PAGE" := ""];
    if arguments.browser != "" && project.manifest.view.name != "" {
      var made, said := MakeView(project, work, Path.Join(work, "page"), Arguments(isQuick := true), false);
      if made.Failure? { Folders.Remove(work); return made; }
      variables := variables["PLUS_PAGE" := Path.JoinAll([work, "page", "index.html"])];
    }
    var environment := DafnyRuns(Process.Defaults.(environment := variables));
    var heard;
    r, heard := Heard(dafny, ["test"]
      + ToTest(arguments.dafny, options, Path.Join(work, "tests"))
      + files + (if library.Some? then [library.value] else []) + project.externs, environment, files);
    Folders.Remove(work);
    if r.Success? && !Text.Contains(heard, "PASSED") {
      r := Failure(Stop("no test has run" + if exists option <- arguments.dafny :: Text.StartsWith(option, "--methods-to-test") then ": --methods-to-test takes a part of Module.Method, as a regular expression" else ""));
    }
  }

  method PropsFor(externs: seq<string>) returns (r: Result<string, Stop>) {
    var web, packages := false, [];
    for i := 0 to |externs| {
      var code :- Read(externs[i]);
      web := web || Text.Contains(code, "Microsoft.AspNetCore.");
      packages := packages + PackagesIn(code);
    }
    return Success(PropsFile(web, Latest(packages)));
  }

  // ---------------------------------------------------------------- pages that Node makes, with React, TypeScript, Vite and others

  // The program that manages the packages of a page: the one that wrote the lock file that is there.
  method Manager(from: string) returns (name: string) {
    var others := [("bun.lock", "bun"), ("bun.lockb", "bun"), ("pnpm-lock.yaml", "pnpm"), ("yarn.lock", "yarn")];
    for i := 0 to |others| {
      var there := Files.Exists(Path.Join(from, others[i].0));
      if there { return others[i].1; }
    }
    return "npm";
  }

  // The packages of the page, once.
  method Packages(from: string, manager: string) returns (r: Done) {
    var known := Files.Exists(Path.Join(from, "package.json"));
    if !known { return Failure(Stop("[embed] from: there is no package.json in " + from)); }
    var there := Files.Exists(Path.Join(from, "node_modules"));
    if there { return Success(()); }
    Say("== " + manager + " install");
    r := Run(manager, ["install"], Process.Defaults.(workingDirectory := Some(from)));
  }

  // `work` is where a page in Dafny goes, before it becomes part of the program.
  method MakePage(project: Sources, work: string, arguments: Arguments) returns (r: Done)
    decreases *
  {
    if project.manifest.view.name != "" {
      // What is proved for the program is proved for its page.
      var said;
      r, said := MakeView(project, work, Path.Join(work, "page"), arguments, true);
      return;
    }
    if project.manifest.page.from == "" { return Success(()); }
    var from := Path.Join(project.folder, project.manifest.page.from);
    var manager := Manager(from);
    var _ :- Packages(from, manager);
    Say("== " + manager + " run build");
    r := Run(manager, ["run", "build"], Process.Defaults.(workingDirectory := Some(from)));
  }

  // Writes the types of the functions of the program for the page. Were they there already?
  method WriteTypes(project: Sources, program: seq<string>) returns (r: Result<bool, Stop>)
    requires |program| > 0
  {
    var types := Path.Join(project.folder, project.manifest.page.types);
    var before := Files.ReadText(types);
    var next := types + ".new";
    // The program writes them instead of opening its window: see Desktop.md.
    var _ :- Run(program[0], program[1..], Process.Defaults.(environment := map["PLUS_DESKTOP_TYPES" := next], timeoutMilliseconds := Some(60_000)));
    var after := Files.ReadText(next);
    if after.Failure? { return Failure(Stop("the program did not write its types, as one with Desktop.Start does")); }
    if before == after {
      var _ := Files.Delete(next);
      return Success(true);
    }
    var moved := Files.Move(next, types);
    return if moved.Failure? then Failure(Stop(Folders.Describe(moved.error))) else Success(false);
  }

  // The page was made with the types that were there: they have to be those of this program.
  method CheckTypes(project: Sources, program: string) returns (r: Done) {
    if project.manifest.page.types == "" { return Success(()); }
    var same :- WriteTypes(project, [program]);
    return if same then Success(())
      else Failure(Stop(project.manifest.page.types + " was not up to date, and the page was made with it. It is now: build again"));
  }

  // ---------------------------------------------------------------- pages in Dafny

  // The page of [page], in the folder `to`: index.html, and what goes next to it. `said` is what went wrong.
  method MakeView(project: Sources, work: string, to: string, arguments: Arguments, isProved: bool) returns (r: Done, said: string)
    decreases *
  {
    var page := MakeScript(project, work, arguments, isProved || arguments.isQuick || IsWithoutProofs(arguments.dafny + project.options));
    if page.Failure? { return Failure(Stop(page.error.0.message, page.error.0.code)), page.error.1; }
    r := WriteView(project, page.value, to);
    said := if r.Failure? then r.error.message else "";
  }

  method WriteView(project: Sources, script: string, to: string) returns (r: Done)
    decreases *
  {
    var view := project.manifest.view;
    var _ :- Create(to);
    if view.files != "" {
      var _ :- CopyFolder(Path.Join(project.folder, view.files), to);
      var hasIndex := Files.Exists(Path.JoinAll([project.folder, view.files, "index.html"]));
      if hasIndex {
        r := Write(Path.Join(to, "app.js"), script);
        return;
      }
    }
    r := Write(Path.Join(to, "index.html"), IndexHtml(view, project.name, script));
  }

  method MakeScript(project: Sources, work: string, arguments: Arguments, isProved: bool) returns (r: Result<string, (Stop, string)>)
    decreases *
  {
    var folder := Path.Join(work, "view");
    var made := Create(folder);
    if made.Failure? { return Failure((made.error, made.error.message)); }
    var files, texts := Sort.Distinct(project.mine + project.theirs), [];
    for i := 0 to |files|
      invariant |texts| == i
    {
      var text := Read(files[i]);
      if text.Failure? { return Failure((text.error, text.error.message)); }
      texts := texts + [text.value];
    }
    var name := project.manifest.view.name;
    var needed := Standard.FilesFor(files, texts, ModuleOf(name));
    var pages := Standard.FilesFor(files, texts, "Plus.UiPage");
    if needed.None? || pages.None? {
      var problem := if needed.None? then "lemmata.toml: there is no module " + ModuleOf(name) + " for the view " + name
                     else "a page needs the package plus-ui in lemmata.toml";
      return Failure((Stop(problem), problem));
    }
    var start := Path.Join(folder, PageModule + ".dfy");
    var written := Write(start, PageStart(name));
    if written.Failure? { return Failure((written.error, written.error.message)); }
    var sources := Sort.Distinct(needed.value + pages.value);
    var options, library := project.options, None;
    if isProved { options, library := Library(sources, project.options, Path.Join(folder, "Std.dfy")); }
    Say("== dafny translate js");
    var environment := DafnyRuns();
    var done, said := HeardDafny(["translate", "js"]
      + WithDefaults(arguments.dafny, options + (if isProved then ["--no-verify"] else []) + ["--include-runtime:false", "--output:" + Path.Join(folder, "page")])
      + sources + (if library.Some? then [library.value] else []) + [start], environment, files, !isProved);
    if done.Failure? { return Failure((done.error, said)); }
    var translated := Read(Path.Join(folder, "page.js"));
    if translated.Failure? { return Failure((translated.error, translated.error.message)); }
    var before, after, own := "", "", "";
    for i := 0 to |project.scripts| {
      var text := Read(project.scripts[i]);
      if text.Failure? { return Failure((text.error, text.error.message)); }
      if Path.FileName(project.scripts[i]) == "UiRuntime.js" { before := text.value; }
      else if Text.EndsWith(project.scripts[i], "Externs.js") { after := after + text.value + "\n"; }
      // `dafny run` leaves X.js next to X.dfy.
      else if !Text.StartsWith(text.value, "// Dafny program ") { own := own + Script.AsItIs(text.value); }
    }
    if before == "" { return Failure((Stop("the package plus-ui has no UiRuntime.js"), "the package plus-ui has no UiRuntime.js")); }
    var script := Script.Make(translated.value, before, after, PageModule + "$Show", arguments.isPlain);
    if script.Success? && own != "" { return Success("globalThis.scripts ??= {};\n" + own + script.value); }
    return script.MapFailure((problem: string) => (Stop(problem), problem));
  }

  // Shows a page in Dafny as it is written: each change is there about four seconds later. With its program, when the project has one.
  method DevView(project: Sources, arguments: Arguments) returns (r: Done)
    decreases *
  {
    var root := Path.Join(project.folder, ".dafny-native");
    var _ :- Create(root);
    var place :- Reserve(root);
    Sweep(root, Path.Join(project.folder, "bin"), project.name, place);
    var work := Path.Join(root, place.id);
    r := ShowView(project, work, arguments);
    Folders.Remove(work);
    var _ := Files.Delete(Path.Join(root, place.id + ".lock"));
    place.lock.Release();
  }

  method ShowView(project: Sources, work: string, arguments: Arguments) returns (r: Done)
    decreases *
  {
    var out := Path.Join(work, "page");
    var _ :- Create(out);
    var served := Machine.Serve(out, 5173);
    if served.None? { return Failure(Stop("no port from 5173 on is free")); }
    var site := served.value;
    var address := site.Address();
    var program: Option<Process.Running> := None;
    var stamp := "";
    while true
      decreases *
    {
      // Files can be new.
      var mine := Find([Path.Join(project.folder, "src")], ".dfy");
      var now := Machine.Stamp(mine + project.theirs + project.scripts);
      if now != stamp && mine != [] {
        stamp := now;
        var done, said := MakeView(project.(mine := mine), work, out, arguments.(isQuick := true), true);
        if done.Failure? && done.error.message != "" { Say("error: " + done.error.message); }
        site.Tell(if done.Success? then "" else said);
        if done.Success? { Say("== " + address); }
        if program.None? && done.Success? && !IsOnlyPage(project.manifest) {
          // The page comes from here, so it is not needed inside of the program.
          var plain := project.(manifest := project.manifest.(view := View(), embedded := ""));
          var built := BuildIn(Path.Join(work, "code"), Path.Join(work, "program"), plain, arguments.(isQuick := true));
          if built.Failure? { site.Close(); return built; }
          var begun := Process.Begin("dotnet", [Path.JoinAll([work, "program", project.name + ".dll"])],
                                     Process.Defaults.(workingDirectory := Some(project.folder), environment := map["PLUS_DESKTOP_PAGE" := address]));
          if begun.Failure? { site.Close(); return Failure(Stop(Process.Describe(begun.error), 127)); }
          program := Some(begun.value);
        }
      }
      if program.Some? {
        var hasEnded := program.value.HasEnded();
        if hasEnded {
          var code := program.value.Wait();
          site.Close();
          return if code == 0 then Success(()) else Failure(Stop("", if 0 < code < 256 then code as uint8 else 1));
        }
      }
      Clock.Sleep(150);
    }
  }

  // Shows the program with the page as it is written: the server of the page sees each change, and the window shows it at once. Nothing is
  // proved, so that it starts soon: that is what `verify` and `build` do.
  method Dev(arguments: Arguments) returns (r: Done)
    decreases *
  {
    var project :- Open(".");
    if project.manifest.view.name != "" {
      r := DevView(project, arguments);
      return;
    }
    var page := project.manifest.page;
    if page.from == "" || page.dev == "" {
      return Failure(Stop("there is no page in lemmata.toml: [page] has to say `view`, a function in Dafny that shows it, or [embed] `from`, the folder with the package.json of the page, and `dev`, the address of `npm run dev`"));
    }
    var from := Path.Join(project.folder, page.from);
    var manager := Manager(from);
    var _ :- Packages(from, manager);
    var work :- Temporary();
    // The page comes from its server, so it is not needed inside of the program.
    r := BuildIn(work, Path.Join(work, "out"), project.(manifest := project.manifest.(embedded := "")), arguments.(isQuick := true));
    if r.Success? {
      var program := ["dotnet", Path.JoinAll([work, "out", project.name + ".dll"])];
      if page.types != "" {
        var types := WriteTypes(project, program);
        if types.Failure? { r := Failure(types.error); }
      }
      if r.Success? {
        Say("== " + manager + " run dev, and the program. It ends with its window");
        r := RunBoth(from, manager, page.dev, program, project.folder);
      }
    }
    Folders.Remove(work);
  }

  // The server of the page, and the program in front of it. Both write to the terminal of the user.
  method RunBoth(from: string, manager: string, address: string, program: seq<string>, folder: string) returns (r: Done)
    requires |program| > 0
  {
    var server := Process.Begin(manager, ["run", "dev"], Process.Defaults.(workingDirectory := Some(from)));
    if server.Failure? { return Failure(Stop(Process.Describe(server.error), 127)); }
    var window := Process.Begin(program[0], program[1..], Process.Defaults.(workingDirectory := Some(folder), environment := map["PLUS_DESKTOP_PAGE" := address]));
    var code := 127;
    if window.Success? { code := window.value.Wait(); }
    server.value.Stop();
    if window.Failure? { return Failure(Stop(Process.Describe(window.error), 127)); }
    return if code == 0 then Success(()) else Failure(Stop("", if 0 < code < 256 then code as uint8 else 1));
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

    var root := Path.Join(project.folder, ".dafny-native");
    if !isProject { root := Path.Join(root, project.name); }
    // .NET and its native build fail in a folder with a space, a quote or a bracket in its path: "Platform linker not found".
    if !IsEasyPath(root) { root :- Cached(root); }
    var _ :- Create(root);
    if arguments.source == "" { var _ :- Create(out); }
    var place :- Reserve(root);
    Sweep(root, out, project.name, place);
    var work := Path.Join(root, place.id);
    var stage := Path.Join(out, Stage(project.name, place.id));
    var arguments := arguments;
    r := Success(());
    if isProject {
      // See Verify.
      var ok := Derive.Run(project.mine + project.others, true);
      if !ok { r := Failure(Stop("")); }
    }
    if r.Failure? {
    } else if IsWithoutProofs(arguments.dafny + project.options) {
      Say("nothing is proved, because of --no-verify");
    } else if !arguments.isAll {
      // The packages of dafny-plus were proved before their release, and that takes many times longer than all the rest. About folders of others nobody knows.
      if project.trusted != [] { Say("taken as proved: " + Text.Join(project.trusted, ", ")); }
      var given := ForProofs(arguments.dafny);
      r := Create(work);
      if r.Success? && project.others != [] {
        Say("== dafny verify, the packages in other folders");
        // They can need more time than one gives to one's own.
        r := Prove(project, project.others, work, WithDefaults(given, ["--verification-time-limit:0"]));
      }
      if r.Success? {
        Say("== dafny verify");
        r := Prove(project, Sort.Distinct(project.mine), work, given);
      }
      arguments := arguments.(dafny := AfterProofs(arguments.dafny));
    }
    if r.Failure? {
    } else if IsOnlyPage(project.manifest) {
      if arguments.source != "" { r := Failure(Stop("a page needs no project for .NET: build it without --source", 2)); }
      else { var said; r, said := MakeView(project, work, stage, arguments, false); }
    } else {
      r := MakePage(project, work, arguments);
      if r.Success? { r := BuildIn(work, stage, project, arguments); }
    }
    if r.Success? && arguments.source == "" && arguments.runtime == "" && project.manifest.page.types != "" { r := CheckTypes(project, Path.Join(stage, project.name)); }
    if r.Success? && arguments.source == "" { r := MoveInto(stage, out); }
    Folders.Remove(stage);
    var hasCode := Files.Exists(Path.Join(work, project.name + ".csproj"));
    var hasScript := Files.Exists(Path.JoinAll([work, "view", "page.js"]));
    if r.Failure? && (hasCode || hasScript) {
      Say("what it was working on is in " + work + " until the next build");
    } else {
      Folders.Remove(work);
      var _ := Files.Delete(Path.Join(root, place.id + ".lock"));
    }
    place.lock.Release();
    if r.Success? && !arguments.isPlain { NoteTables(project, project.mine); }
    if r.Success? { var _ := Console.WriteLine(if IsOnlyPage(project.manifest) then Path.Join(out, "index.html") else if arguments.source == "" then Path.Join(out, project.name) else Absolute(here, arguments.source)); }
  }

  // Each build has a folder of its own, so that several of one project do not disturb each other: `id`, below the folder for all of
  // them, next to the file `id`.lock, which it holds for as long as it runs. What it makes goes to a folder in `out` first, and is moved
  // when it is complete: so nobody finds half a program, and one that runs can be replaced.
  datatype Place = Place(id: string, lock: Files.Held)

  function Stage(name: string, id: string): string { "." + name + "-" + id }

  method Reserve(root: string) returns (r: Result<Place, Stop>) {
    for i := 0 to 100 {
      var bytes := Random.Bytes(8);
      var id := Hex.OfBytes(bytes);
      var path := Path.Join(root, id + ".lock");
      var held := Files.Hold(path);
      if held.Failure? { return Failure(Stop(Folders.Describe(held.error))); }
      if held.value.Some? {
        // Another build may have swept the file away between its making and holding it.
        var there := Files.Exists(path);
        if there { return Success(Place(id, held.value.value)); }
        held.value.value.Release();
      }
    }
    return Failure(Stop("no folder for this build could be made in " + root));
  }

  // Removes what builds that failed or were stopped have left.
  method Sweep(root: string, out: string, name: string, own: Place)
    decreases *
  {
    // On a drive without locks everybody gets them: then nobody knows what is left over.
    var second := Files.Hold(Path.Join(root, own.id + ".lock"));
    if second.Failure? || second.value.Some? { return; }
    var names := Files.List(root);
    if names.Failure? { return; }
    for i := 0 to |names.value| {
      var file := names.value[i];
      if |file| == |own.id| && forall c <- file :: c in "0123456789abcdef" {
        // Without a lock: a program that a stopped build had started has written there after the sweep. A build that runs has its lock
        // before its folder, and after it.
        var isLocked := Files.Exists(Path.Join(root, file + ".lock"));
        if !isLocked { Folders.Remove(Path.Join(root, file)); }
        continue;
      }
      if |file| != |own.id| + |".lock"| || !Text.EndsWith(file, ".lock") { continue; }
      var held := Files.Hold(Path.Join(root, file));
      if held.Success? && held.value.Some? {
        var id := file[..|own.id|];
        Folders.Remove(Path.Join(root, id));
        Folders.Remove(Path.Join(out, Stage(name, id)));
        var _ := Files.Delete(Path.Join(root, file));
        held.value.value.Release();
      }
    }
  }

  method MoveInto(from: string, to: string) returns (r: Done)
    decreases *
  {
    var _ :- Create(to);
    var names := Files.List(from);
    if names.Failure? { return Failure(Stop(Folders.Describe(names.error))); }
    for i := 0 to |names.value| {
      var source, target := Path.Join(from, names.value[i]), Path.Join(to, names.value[i]);
      var isFolder := Files.IsDirectory(source);
      if isFolder {
        var _ :- MoveInto(source, target);
      } else {
        var moved := Files.Move(source, target);
        if moved.Failure? { return Failure(Stop(Folders.Describe(moved.error))); }
      }
    }
    return Success(());
  }

  // The major version of .NET.
  method Major() returns (r: Result<string, Stop>) {
    var version :- Start("dotnet", ["--version"], Process.Defaults);
    var major := Text.Split(version.StdoutText().GetOr(""), '.')[0];
    return if major == "" then Failure(Stop("dotnet --version does not say a version: is the .NET SDK installed?")) else Success(major);
  }

  method Copy(from: string, to: string) returns (r: Done) {
    var bytes := Files.ReadBytes(from);
    if bytes.Failure? { return Failure(Stop(Folders.Describe(bytes.error))); }
    var written := Files.WriteBytes(to, bytes.value);
    return written.MapFailure((e: Files.Error) => Stop(Folders.Describe(e)));
  }

  method CopyFolder(from: string, to: string) returns (r: Done)
    decreases *
  {
    var _ :- Create(to);
    var names := Files.List(from);
    if names.Failure? { return Failure(Stop(Folders.Describe(names.error))); }
    for i := 0 to |names.value| {
      var source, target := Path.Join(from, names.value[i]), Path.Join(to, names.value[i]);
      var isFolder := Files.IsDirectory(source);
      if isFolder { var _ :- CopyFolder(source, target); } else { var _ :- Copy(source, target); }
    }
    return Success(());
  }

  // The bytes of the icon in [app], or [].
  method Icon(project: Sources) returns (r: Result<seq<uint8>, Stop>) {
    if project.manifest.app.icon == "" { return Success([]); }
    var path := Path.Join(project.folder, project.manifest.app.icon);
    var png := Files.ReadBytes(path);
    if png.Failure? { return Failure(Stop(Folders.Describe(png.error))); }
    var size := Archives.SizeOfPng(png.value);
    if size.None? || size.value.0 != size.value.1 || !(size.value.0 in [256, 512, 1024]) || |png.value| >= 0x1_0000_0000 {
      return Failure(Stop(path + ": the icon has to be a PNG with 256, 512 or 1024 pixels on each side"));
    }
    return png.MapFailure((e: Files.Error) => Stop(""));
  }

  // What makes installers on macOS and Windows, next to the project for .NET. Is there an icon?
  method WriteInstallers(project: Sources, to: string) returns (r: Result<bool, Stop>) {
    var problem := Installers.Problem(project.manifest);
    if problem != "" { return Failure(Stop("lemmata.toml: " + problem)); }
    var _ :- Write(Path.Join(to, "package.sh"), Installers.MacScript(project.manifest));
    var _ :- Write(Path.Join(to, "Info.plist"), Installers.InfoPlist(project.manifest));
    var _ :- Write(Path.Join(to, "package.ps1"), Installers.WindowsScript(project.manifest));
    var icon :- Icon(project);
    if icon == [] || |icon| >= 0x1_0000_0000 { return Success(false); }
    var _ :- WriteBytes(Path.Join(to, "icon.png"), icon);
    var _ :- WriteBytes(Path.Join(to, "app.ico"), Archives.Ico(icon));
    return Success(true);
  }

  method WriteBytes(path: string, bytes: seq<uint8>) returns (r: Done) {
    var written := Files.WriteBytes(path, bytes);
    return written.MapFailure((e: Files.Error) => Stop(Folders.Describe(e)));
  }

  // Everything that .NET needs, in one folder that can be taken to another machine: native executables for Windows can only be made on
  // Windows, and those for macOS on macOS.
  method WriteSource(program: string, project: Sources, files: string, folder: string, web: bool, window: bool, packages: seq<Package>)
    returns (r: Done)
    decreases *
  {
    var here :- Here();
    var to := Absolute(here, folder);
    var names := Files.List(to);
    if names.Success? && names.value != [] { return Failure(Stop(folder + " is not empty")); }
    var _ :- Create(Path.Join(to, "gen"));
    var _ :- Create(Path.Join(to, "externs"));
    var _ :- Copy(program, Path.JoinAll([to, "gen", project.name + ".cs"]));
    var externs := [];
    for i := 0 to |project.externs| {
      var name := "externs/" + Format.Nat(i + 1) + "-" + Path.FileName(project.externs[i]);
      var _ :- Copy(project.externs[i], Path.Join(to, name));
      externs := externs + [name];
    }
    if project.embedded != "" { var _ :- CopyFolder(files, Path.Join(to, "embed")); }
    var hasIcon := false;
    if window && project.manifest.app != App() {
      hasIcon :- WriteInstallers(project, to);
      Say("package.sh makes a disk image for macOS from it then, and package.ps1 a package for the Windows Installer");
    }
    var major :- Major();
    r := Write(Path.Join(to, project.name + ".csproj"),
               ProjectFile(project.name, major, externs, web, packages, [], window, project.embedded, "embed", if hasIcon then "app.ico" else ""));
    if r.Success? {
      Say("for a native executable, on the system that it is for: dotnet publish " + project.name + ".csproj -c Release -o bin");
    }
  }

  method BuildIn(work: string, stage: string, project: Sources, arguments: Arguments) returns (r: Done)
    decreases *
  {
    var generated, temporary := Path.Join(work, "gen"), Path.Join(work, "tmp");
    var _ :- Create(generated);
    var _ :- Create(temporary);
    // On the disk of the project: /tmp can be small. No properties of the project either: those are for `lem test` and `lem run`.
    var environment := Process.Defaults.(environment := map["TMPDIR" := temporary, "DirectoryBuildPropsPath" := ""]);
    var isProved := !arguments.isQuick && !IsWithoutProofs(arguments.dafny + project.options);
    // NuGet keeps its locks in the temporary folder. Two builds that unpack the same package at the same time must see
    // each other's, or one of them fails.
    var scratch := Variable("NUGET_SCRATCH");
    var cache := Cache();
    if scratch == "" && cache.Success? {
      environment := environment.(environment := environment.environment["NUGET_SCRATCH" := Path.Join(cache.value, "nuget")]);
    }

    Say("== dafny translate");
    var files := Sort.Distinct(project.mine + project.theirs);
    var options, library := project.options, None;
    if !isProved { options, library := Library(files, project.options, Path.Join(temporary, "Std.dfy")); }
    var forDafny := DafnyRuns(environment);
    var done, said := HeardDafny(["translate", "cs"]
      + WithDefaults(arguments.dafny, options + (if arguments.isQuick then ["--no-verify"] else []) + ["--include-runtime", "--output:" + Path.Join(generated, project.name)])
      + files + (if library.Some? then [library.value] else []), forDafny, files, isProved);
    var _ :- done;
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

    var web, window, packages, libraries := false, false, [], [];
    var hasMain := Text.Contains(code, "\nclass __CallToMain {");
    for i := 0 to |project.externs| {
      var code :- Read(project.externs[i]);
      hasMain := hasMain || Text.Contains(code, " Main(");
      web := web || Text.Contains(code, "Microsoft.AspNetCore.");
      window := window || HasWindow(code);
      packages := packages + PackagesIn(code);
      libraries := libraries + LibrariesIn(code);
    }
    if !hasMain { return Failure(Stop("there is no `method Main()`, where a program begins")); }
    var embedded := if project.manifest.view.name != "" then Path.Join(work, "page") else Path.Join(project.folder, project.embedded);
    if project.embedded != "" {
      var there := Files.IsDirectory(embedded);
      if !there { return Failure(Stop("the folder to embed is not there: " + embedded)); }
    }
    if arguments.source != "" {
      for i := 0 to |libraries| {
        Say("note: " + libraries[i].name + " is linked into the program only here. For the other system, add <DirectPInvoke> and <NativeLibrary> with its "
            + libraries[i].archive + " to the project, or put the library next to the program");
      }
      r := WriteSource(program, project, embedded, arguments.source, web, window, Latest(packages));
      return;
    }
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

    var major :- Major();
    var file := Path.Join(work, project.name + ".csproj");
    var _ :- Write(file, ProjectFile(project.name, major, project.externs, web, Latest(packages), linked, window, project.embedded, embedded));
    // .NET takes the nearest file with these names, which would be one of the user.
    var _ :- Write(Path.Join(work, "Directory.Build.props"), "<Project />\n");
    var _ :- Write(Path.Join(work, "Directory.Build.targets"), "<Project />\n");

    if arguments.isQuick {
      Say("== dotnet build");
      r := Run("dotnet", ["build", file, "-c", "Release", "-p:PublishAot=false", "-o", Escaped(stage), "--nologo", "-v", "quiet"], environment);
      return;
    }
    Say("== dotnet publish (Native AOT)");
    var _ :- Run("dotnet", ["publish", file, "-c", "Release", "-o", Escaped(stage), "--nologo", "-v", "quiet"]
      + (if arguments.runtime == "" then [] else ["-r", arguments.runtime]), environment);
    for i := 0 to |linked| {   // part of the executable, so not needed
      var _ := Files.Delete(Path.Join(stage, "lib" + linked[i].name + ".so"));
    }
    return Success(());
  }
}
