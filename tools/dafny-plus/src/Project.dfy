// What dafny-plus works out before it runs anything: the arguments, lemmata.toml, the options for Dafny, what C# files say that
// they need, and the project file for .NET. Pure, so that it can be tested without files.
module ToolProject {
  import opened Std.Wrappers
  import Plus.Format
  import Plus.Hex
  import Plus.Parse
  import Plus.Path
  import Plus.Sort
  import Plus.Text
  import Plus.Utf8
  import Toml = ToolToml

  // ---------------------------------------------------------------- arguments

  // `out`, `runtime` and `source` are "" when they are not there. `isQuick`: for .NET and not for the processor, which takes less time to make. `isPlain`: leave the C# of Dafny as it is. `isAll`: prove the packages too.
  // `users`: and the files that need these. `seeds`: how many times `verify` proves them, or 0 when nobody has said that. `dafny` is what comes after "--".
  datatype Arguments = Arguments(paths: seq<string> := [], check: bool := false, out: string := "", runtime: string := "",
                                 isPlain: bool := false, dafny: seq<string> := [], source: string := "", isQuick: bool := false,
                                 browser: string := "", isAll: bool := false, users: bool := false, seeds: nat := 0)

  // Those that Playwright has.
  const Browsers := ["chromium", "firefox", "webkit"]

  const SeedsWanted := "--seeds needs a number from 1 on, such as 5"

  function ReadArguments(command: string, words: seq<string>, read: Arguments := Arguments()): Result<Arguments, string>
    decreases |words|
  {
    if |words| == 0 then Success(read)
    else
      var word, rest := words[0], words[1..];
      if word == "--" && command != "derive" then Success(read.(dafny := rest))
      else if word == "--check" && command == "derive" then ReadArguments(command, rest, read.(check := true))
      else if word == "--plain" && command in ["build", "package"] then ReadArguments(command, rest, read.(isPlain := true))
      else if word == "--all" && command in ["build", "package"] then ReadArguments(command, rest, read.(isAll := true))
      else if word == "--users" && command == "verify" then ReadArguments(command, rest, read.(users := true))
      else if word == "--seeds" && command == "verify" then
        match (if |rest| == 0 then None else Parse.Nat(rest[0]).ToOption())
        case Some(seeds) => if seeds == 0 then Failure(SeedsWanted) else ReadArguments(command, rest[1..], read.(seeds := seeds))
        case None => Failure(SeedsWanted)
      else if word == "--browser" && command == "test" then
        if |rest| == 0 || rest[0] !in Browsers then Failure("--browser needs a name: chromium, firefox or webkit") else ReadArguments(command, rest[1..], read.(browser := rest[0]))
      else if word in ["-o", "-r", "--source"] && (command == "build" || (command == "package" && word != "--source")) then
        if |rest| == 0 || rest[0] == "" then Failure(word + " needs a value")
        else ReadArguments(command, rest[1..], if word == "-o" then read.(out := rest[0])
                                               else if word == "-r" then read.(runtime := rest[0]) else read.(source := rest[0]))
      else if Text.StartsWith(word, "-") then
        Failure("unknown option " + word + (if command == "derive" then "" else "; options for Dafny come after --"))
      else ReadArguments(command, rest, read.(paths := read.paths + [word]))
  }

  // ---------------------------------------------------------------- paths

  function Folded(names: seq<string>, done: seq<string>): (r: seq<string>)
    requires "." !in done && ".." !in done
    ensures "." !in r && ".." !in r
    decreases |names|
  {
    if |names| == 0 then done
    else
      var next := if names[0] == "." then done
                  else if names[0] == ".." then (if |done| == 0 then done else done[..|done| - 1])
                  else done + [names[0]];
      Folded(names[1..], next)
  }

  // The path from the root, without "." and "..", so that one file has one name. `folder` is where `path` starts.
  function Absolute(folder: string, path: string): string {
    "/" + Text.Join(Folded(Path.Components(Path.Join(folder, path)), []), "/")
  }

  // A path without anything that .NET, MSBuild or a shell reads as something else.
  predicate IsEasyPath(path: string) {
    forall c <- path :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "/._-+=@#~" || c >= '\U{a1}'
  }

  // ---------------------------------------------------------------- lemmata.toml

  // `folders` are the packages with a path, as they are written there. `restored` says whether there are others, which lem has to fetch.
  // `embedded` is a folder of the project whose files become part of the program, or "": see Plus.Http.Assets. `page` says how they are made.
  datatype Manifest = Manifest(name: string := "", folders: seq<string> := [], restored: bool := false, options: seq<string> := [],
                               embedded: string := "", version: string := "", description: string := "", app: App := App(), page: Page := Page(),
                               target: string := "", view: View := View())

  // [app]: what installers say about the program. `icon` is a file, a square PNG.
  datatype App = App(title: string := "", id: string := "", maker: string := "", icon: string := "", categories: string := "", depends: string := "", recommends: string := "")

  // [embed]: `from` is the folder with the package.json of the page, "" when the embedded files are written by hand; `types` a file that gets the
  // types of the functions of the program; `dev` the address of the server that shows the page while it is written.
  datatype Page = Page(from: string := "", types: string := "", dev: string := "")

  // [page]: a page in Dafny. `name` is the function that shows it, such as "Notes.App"; `files` a folder with what goes next to it, such as
  // pictures, or an index.html instead of the one with `title` and `language`.
  datatype View = View(name: string := "", title: string := "", language: string := "en", files: string := "")

  // Is there nothing but the page? Then it is what a build makes. A program has it inside of it otherwise.
  predicate IsOnlyPage(m: Manifest) { m.view.name != "" && m.target == "js" }

  // A.B.c, as Dafny reads it.
  predicate IsMember(name: string) {
    var names := Text.Split(name, '.');
    |names| > 1 && forall n <- names :: n != "" && !('0' <= n[0] <= '9') && n[0] !in "_'" && forall c <- n :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "_'?"
  }

  predicate IsAddress(text: string) {
    (Text.StartsWith(text, "http://") || Text.StartsWith(text, "https://")) && forall c <- text :: '!' <= c <= '~' && c !in "'\"\\`$"
  }

  // Keys with a text. None: there is no such key.
  function Texts(m: Manifest, path: seq<string>, text: string): Option<Result<Manifest, string>> {
    var file := (r: Manifest) => if IsInside(text) then Success(r) else Failure(Text.Join(path, ".") + " has to be in this project, such as \"web\"");
    if |path| != 2 then None
    else match path[0] + "." + path[1]
    case "package.name" => Some(Success(m.(name := text)))
    case "package.version" => Some(Success(m.(version := text)))
    case "package.description" => Some(Success(m.(description := text)))
    case "package.preferredTarget" => Some(Success(m.(target := text)))
    case "page.view" =>
      Some(if IsMember(text) then Success(m.(view := m.view.(name := text))) else Failure("view has to be a function with its module, such as \"Notes.App\""))
    case "page.title" => Some(Success(m.(view := m.view.(title := text))))
    case "page.language" =>
      Some(if text != "" && forall c <- text :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' then Success(m.(view := m.view.(language := text)))
           else Failure("language has to be a tag, such as \"en\""))
    case "page.files" => Some(file(m.(view := m.view.(files := text))))
    case "embed.folder" => Some(file(m.(embedded := text)))
    case "embed.from" => Some(file(m.(page := m.page.(from := text))))
    case "embed.types" => Some(file(m.(page := m.page.(types := text))))
    case "embed.dev" =>
      Some(if IsAddress(text) then Success(m.(page := m.page.(dev := text))) else Failure("dev has to be an address, such as \"http://localhost:5173\""))
    case "app.title" => Some(Success(m.(app := m.app.(title := text))))
    case "app.id" => Some(Success(m.(app := m.app.(id := text))))
    case "app.maker" => Some(Success(m.(app := m.app.(maker := text))))
    case "app.icon" => Some(file(m.(app := m.app.(icon := text))))
    case "app.categories" => Some(Success(m.(app := m.app.(categories := text))))
    case "app.depends" => Some(Success(m.(app := m.app.(depends := text))))
    case "app.recommends" => Some(Success(m.(app := m.app.(recommends := text))))
    case _ => None
  }

  // The path of a folder below the one of the project, written in the shortest way: the program asks for it by this name.
  predicate IsInside(path: string) {
    path != "" && !Path.IsAbsolute(path) && Path.Components(path) == Text.Split(path, '/') && ".." !in Path.Components(path) && "." !in Path.Components(path)
  }

  // An option as Dafny takes it on its command line. lem passes numbers and texts on as well.
  function OptionOf(key: string, value: Toml.Value): string
    requires !value.List?
  {
    var text := if value.Word? then Sort.Where(value.text, (c: char) => c != '_') else value.text;   // 1_000 is a number in TOML
    if text == "true" then "--" + key else "--" + key + ":" + text
  }

  function Entry(m: Manifest, e: Toml.Entry, paths: seq<seq<string>>): Result<Manifest, string> {
    var line := "line " + Format.Nat(e.line) + ": ";
    var known := Texts(m, e.path, if e.value.List? then "" else e.value.text);
    if known.Some? then
      if e.value.Quoted? then known.value.MapFailure((problem: string) => line + problem) else Failure(line + Text.Join(e.path, ".") + " has to be a text")
    else if |e.path| == 2 && e.path[0] in ["embed", "app", "page"] then Failure(line + "there is no " + e.path[1] + " in [" + e.path[0] + "]")
    else if |e.path| > 1 && e.path[0] == "options" then
      if e.value.List? || |e.path| > 2 then Failure(line + "an option is true, false, a number or a text: " + Text.Join(e.path[1..], "."))
      else Success(m.(options := m.options + [OptionOf(e.path[1], e.value)]))
    else if |e.path| == 3 && e.path[0] == "dependencies" && e.path[2] == "path" then
      if e.value.Quoted? then Success(m.(folders := m.folders + [e.value.text])) else Failure(line + "a path has to be a text")
    else if |e.path| > 1 && e.path[0] == "dependencies" && e.path[..2] + ["path"] !in paths then Success(m.(restored := true))
    else Success(m)
  }

  function Entries(all: seq<Toml.Entry>, m: Manifest, paths: seq<seq<string>>): Result<Manifest, string>
    decreases |all|
  {
    if |all| == 0 then Success(m)
    else
      var next :- Entry(m, all[0], paths);
      Entries(all[1..], next, paths)
  }

  method ReadManifest(text: string) returns (r: Result<Manifest, string>) {
    var all :- Toml.Read(text);
    var m :- Entries(all, Manifest(), seq(|all|, i requires 0 <= i < |all| => all[i].path));
    if m.view != View() && m.view.name == "" { return Failure("[page] has to say `view`, the function that shows it, such as \"Notes.App\""); }
    if m.view.name != "" && m.embedded != "" { return Failure("[page] is what the program gets as its page: there cannot be an [embed] folder as well"); }
    return Success(m);
  }

  // ---------------------------------------------------------------- a page in Dafny

  // What the browser runs first. No other module of a project has this name.
  const PageModule := "DafnyPlusPage"

  // A module that shows the view of the project.
  function PageStart(view: string): string {
    "module " + PageModule + " {\n  import Plus.UiPage\n  import Module = " + ModuleOf(view) + "\n  method Show() decreases * { UiPage.Start(Module." + MemberOf(view) + "); }\n}\n"
  }

  function ModuleOf(view: string): string { var names := Text.Split(view, '.'); if |names| == 0 then "" else Text.Join(names[..|names| - 1], ".") }
  function MemberOf(view: string): string { var names := Text.Split(view, '.'); if |names| == 0 then "" else names[|names| - 1] }

  function InHtml(text: string): string { Each(text, (c: char) => match c case '&' => "&amp;" case '<' => "&lt;" case _ => [c]) }

  // The page is one file, so that it needs one request, and opens without a server and at every address. Nothing in the script can end it:
  // see Script.InPage.
  function IndexHtml(view: View, name: string, script: string): string {
    "<!doctype html>\n<html lang=\"" + view.language + "\">\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>"
    + InHtml(if view.title == "" then name else view.title) + "</title>\n<style>body{margin:0}</style>\n<body>\n<div id=\"app\"></div>\n<script>\n" + script + "</script>\n</body>\n</html>\n"
  }

  // A name becomes a file and goes into the project file of .NET.
  predicate IsProgramName(name: string) {
    name != "" && name[0] != '-' && name[0] != '.' && forall c <- name :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "-_."
  }

  // ---------------------------------------------------------------- options for Dafny

  // The packages of dafny-plus: their proofs run before a release, and `build` does not repeat them. It proves other packages in folders.
  const Released := ["plus-core", "plus-crypto", "plus-db", "plus-desktop", "plus-formats", "plus-http", "plus-http-server",
                     "plus-mail", "plus-mongo", "plus-mysql", "plus-postgres", "plus-redis", "plus-regex", "plus-rest",
                     "plus-s3", "plus-sqlite", "plus-stardict", "plus-sys", "plus-test", "plus-ui", "plus-ui-test",
                     "plus-unicode", "plus-web", "plus-zstd"]

  predicate IsWithoutProofs(options: seq<string>) { "--no-verify" in options || "--no-verify:true" in options || "--no-verify=true" in options }

  // Options that only the step after the proofs has.
  const OfTranslation := ["--no-verify", "--include-runtime", "--optimize-erasable-datatype-wrapper", "--outer-module", "--translate-standard-library",
                          "--translation-record", "--translation-record-output", "--test-assumptions", "--include-test-runner"]

  // `build` is two commands of Dafny: what the user gave for it, for the proofs and for the translation after them.
  function ForProofs(given: seq<string>): seq<string> { Sort.Where(given, (option: string) => NameOf(option) !in OfTranslation) }

  function AfterProofs(given: seq<string>): seq<string> { Sort.Where(given, (option: string) => NameOf(option) != "--no-verify") + ["--no-verify"] }

  // --cores of "--cores:2", "--cores=2" and "--cores".
  function NameOf(option: string): string { Text.SplitBy(option, c => c == ':' || c == '=')[0] }

  predicate Given(options: seq<string>, name: string) { exists option <- options :: NameOf(option) == name }

  // The options of the user, and before them those of `defaults` that have no value yet: a later one of those counts before an earlier one.
  // Dafny refuses an option that is there twice.
  function WithDefaults(options: seq<string>, defaults: seq<string>): (r: seq<string>)
    ensures forall option <- options :: option in r
    ensures forall option <- defaults :: Given(r, NameOf(option))
  {
    if |defaults| == 0 then options
    else
      var r := WithDefaults(options, defaults[1..]);
      if Given(r, NameOf(defaults[0])) then r else [defaults[0]] + r
  }

  // What is given on the command line counts first, then what the project says, then this tool.
  function ToVerify(given: seq<string>, project: seq<string>): seq<string> {
    WithDefaults(given, ["--allow-warnings", "--cores:2", "--verification-time-limit:60"] + ForProofs(project))
  }

  // The time that `lem build` gives a proof: one that needs more fails there.
  function ToMeasure(given: seq<string>, project: seq<string>): seq<string> { ToVerify(given, WithDefaults(project, ["--verification-time-limit:30"])) }

  // In seconds; 0: none.
  function TimeLimit(options: seq<string>): nat {
    if |options| == 0 then 0
    else if NameOf(options[0]) != "--verification-time-limit" then TimeLimit(options[1..])
    else Parse.Nat(if |options[0]| > |"--verification-time-limit"| then options[0][|"--verification-time-limit:"|..] else if |options| > 1 then options[1] else "").GetOr(0)
  }

  // What `verify` says about the files that need those that it has proved: `asked` of them.
  function NotProved(asked: nat, users: seq<string>): string {
    var one, names := |users| == 1, seq(|users|, i requires 0 <= i < |users| => Path.FileName(users[i]));
    "not proved again: " + Format.Nat(|users|) + (if one then " file that needs " else " files that need ") + (if asked == 1 then "it" else "them")
    + " (" + Text.Join(if |names| > 5 then names[..5] else names, ", ") + (if |names| > 5 then " and " + Format.Nat(|names| - 5) + " more" else "") + "); `verify --users` proves "
    + (if one then "it" else "them") + " too"
  }

  // Dafny's own library is only for what needs all of it: see Standard.dfy.
  function WithoutLibrary(options: seq<string>): seq<string> { Sort.Where(options, (option: string) => NameOf(option) != "--standard-libraries") }

  function ToTest(given: seq<string>, project: seq<string>, output: string): seq<string> {
    WithDefaults(given, ["--no-verify", "--allow-warnings", "--cores:2"] + project + ["--output:" + output])
  }

  // ---------------------------------------------------------------- the output of Dafny

  // Dafny warns about every library that is a source file, and .NET about the code that Dafny writes. Neither says anything about the program.
  // It also says that it proved nothing, in the step after the proofs; `build` itself says so when there were none.
  predicate IsNoise(line: string) {
    line == "Dafny program verifier did not attempt verification"
    || (Text.StartsWith(line, "CLI: Warning: The file '") && Text.Contains(line, "' was passed to --library. "))
    || (Text.Contains(line, "): warning CS") && Text.Contains(line, ".cs("))
    // Of --seeds when nothing was proved; the file is gone by then.
    || (exists start <- ["Starting verification of mutation ", "The total consumed resources are ", "The most demanding 10 verification tasks "] :: Text.StartsWith(line, start))
    || (Text.StartsWith(line, "Results File: ") && Text.EndsWith(line, "proofs.csv"))
  }

  function WithoutNoise(output: string): string {
    var lines := Sort.Where(Text.Lines(output), (line: string) => !IsNoise(line));
    if lines == [] then "" else Text.Join(lines, "\n") + "\n"
  }

  // ---------------------------------------------------------------- C# files

  // Comments at the start of a line say what a C# file needs:
  //   // nuget: PACKAGE VERSION                    the latest, when several files name the same package
  //   // static: LIBRARY = FILE.a [-lOTHER ...]    a library for P/Invoke that becomes part of the executable when this machine has
  //                                                FILE.a. Otherwise the shared library of the NuGet package goes next to the executable
  datatype Package = Package(name: string, version: string)
  datatype Library = Library(name: string, archive: string, others: seq<string>)

  //   // window: app                               the program shows windows, and needs no console on Windows

  // What comes after `mark` in the lines that start with it, as words.
  function Marked(source: string, mark: string): seq<seq<string>> {
    var lines := Sort.Where(Text.Lines(source), (line: string) => Text.StartsWith(line, mark));
    seq(|lines|, i requires 0 <= i < |lines| => if |mark| <= |lines[i]| then Text.Words(lines[i][|mark|..]) else [])
  }

  function PackagesIn(source: string): seq<Package> {
    var all := Sort.Where(Marked(source, "// nuget:"), (words: seq<string>) => |words| == 2);
    seq(|all|, i requires 0 <= i < |all| => if |all[i]| == 2 then Package(all[i][0], all[i][1]) else Package("", ""))
  }

  function LibrariesIn(source: string): seq<Library> {
    var all := Sort.Where(Marked(source, "// static:"), (words: seq<string>) => |words| >= 3);
    seq(|all|, i requires 0 <= i < |all| => if |all[i]| >= 3 then Library(all[i][0], all[i][2], all[i][3..]) else Library("", "", []))
  }

  predicate HasWindow(source: string) { ["app"] in Marked(source, "// window:") }

  // 8.0.11 is later than 8.0.6.
  predicate IsLater(a: string, b: string) { IsLaterFrom(Text.Split(a, '.'), Text.Split(b, '.')) }

  predicate IsLaterFrom(a: seq<string>, b: seq<string>)
    decreases |a|
  {
    if |a| == 0 then false
    else if |b| == 0 then true
    else if a[0] == b[0] then IsLaterFrom(a[1..], b[1..])
    else
      match (Parse.Nat(a[0]), Parse.Nat(b[0]))
      case (Success(m), Success(n)) => m > n || (m == n && IsLaterFrom(a[1..], b[1..]))
      case _ => !Sort.Texts()(a[0], b[0])
  }

  // Each package once, with its latest version.
  function {:tailrecursion} Latest(all: seq<Package>, done: seq<Package> := []): (r: seq<Package>)
    requires forall i, j | 0 <= i < j < |done| :: done[i].name != done[j].name
    ensures forall i, j | 0 <= i < j < |r| :: r[i].name != r[j].name
    decreases |all|
  {
    if |all| == 0 then done
    else
      if forall p <- done :: p.name != all[0].name then
        Latest(all[1..], done + [all[0]])
      else Latest(all[1..], seq(|done|, i requires 0 <= i < |done| =>
                              if done[i].name == all[0].name && IsLater(all[0].version, done[i].version) then all[0] else done[i]))
  }

  // ---------------------------------------------------------------- the project file for .NET

  // As a value in a project file: what MSBuild and XML would read as something else is written as a number.
  function Escaped(text: string): string {
    if |text| == 0 then ""
    else (if text[0] in "%$@;,*?'()&<>\"" then "%" + Text.ToUpperAscii(Hex.OfBytes(Utf8.EncodeChar(text[0]))) else [text[0]]) + Escaped(text[1..])
  }

  function Each<T>(all: seq<T>, line: T -> string): string {
    if |all| == 0 then "" else line(all[0]) + Each(all[1..], line)
  }

  // `major` is that of .NET, `externs` are paths, `libraries` those that become part of the executable, with the path of their archive.
  // `files` is the path of the folder that is embedded, and `embedded` its name in the program; "" for none.
  function ProjectFile(name: string, major: string, externs: seq<string>, web: bool, packages: seq<Package>, libraries: seq<Library>,
                       window: bool := false, embedded: string := "", files: string := "", icon: string := ""): string {
    "<Project Sdk=\"Microsoft.NET.Sdk\">\n"
    + "  <PropertyGroup>\n"
    + "    <OutputType>Exe</OutputType>\n"
    + (if window then "    <OutputType Condition=\"$([MSBuild]::IsOSPlatform('Windows'))\">WinExe</OutputType>\n" else "")
    + (if icon == "" then "" else "    <ApplicationIcon>" + Escaped(icon) + "</ApplicationIcon>\n")
    + "    <TargetFramework>net" + Escaped(major) + ".0</TargetFramework>\n"
    + "    <AssemblyName>" + Escaped(name) + "</AssemblyName>\n"
    + "    <BaseOutputPath>obj/bin/</BaseOutputPath>\n"   // so that `bin` has only what is published there
    + "    <Nullable>disable</Nullable>\n"
    + "    <TreatWarningsAsErrors>false</TreatWarningsAsErrors>\n"
    + "    <NoWarn>CS0164;CS0219;CS1717;CS0162;CS0168;CS8981;CS0105;CS0649;CS0618;CS1718</NoWarn>\n"
    + "    <PublishAot>true</PublishAot>\n"
    + "    <InvariantGlobalization>true</InvariantGlobalization>\n"
    // The code of a program from Dafny is many small calls on sequences: worth compiling for speed. It also makes many small objects that
    // live briefly, for which garbage collection beside the program costs more than it saves. Servers have it all the same: with much in
    // memory, their slowest requests wait less than half as long (docs/benchmarks.md).
    + "    <OptimizationPreference>Speed</OptimizationPreference>\n"
    + "    <ConcurrentGarbageCollection>" + (if web then "true" else "false") + "</ConcurrentGarbageCollection>\n"
    + "    <DebugType>none</DebugType>\n"
    + "    <StripSymbols>true</StripSymbols>\n"
    + "    <EnableDefaultCompileItems>false</EnableDefaultCompileItems>\n"
    + (if web then "    <DefineConstants>$(DefineConstants);DAFNY_PLUS_SERVER</DefineConstants>\n" else "")   // see Sequences.cs
    + "  </PropertyGroup>\n"
    + "  <ItemGroup>\n"
    + "    <Compile Include=\"gen/*.cs\" />\n"
    + Each(externs, (path: string) => "    <Compile Include=\"" + Escaped(path) + "\" />\n")
    + References(web, packages)
    + Each(libraries, (l: Library) =>
        "    <DirectPInvoke Include=\"" + Escaped(l.name) + "\" />\n    <NativeLibrary Include=\"" + Escaped(l.archive) + "\" />\n"
        + Each(l.others, (other: string) => "    <LinkerArg Include=\"" + Escaped(other) + "\" />\n"))
    // WithCulture: .NET would put messages.de.json into a library for German, beside the program.
    + (if embedded == "" then "" else
        "    <EmbeddedResource Include=\"" + Escaped(files) + "/**/*\" WithCulture=\"false\" LogicalName=\"embed/" + Escaped(embedded)
        + "/%(RecursiveDir)%(Filename)%(Extension)\" />\n")
    // Up to 64 MB of new objects before the garbage collector looks at them, instead of what .NET takes, which is about half of the cache of
    // the processor. A server has little that stays, and each look stops all its threads. (Programs with much that stays get slower.) .NET
    // reads the number as hexadecimal.
    + (if web then "    <IlcArg Include=\"--runtimeopt:GCgen0size=4000000\" />\n" else "")
    + "  </ItemGroup>\n"
    + "</Project>\n"
  }

  // What `dafny test` has to know of these packages: a Directory.Build.props, as it writes the project file itself.
  function PropsFile(web: bool, packages: seq<Package>): string {
    "<Project>\n  <ItemGroup>\n" + References(web, packages) + "  </ItemGroup>\n</Project>\n"
  }

  function References(web: bool, packages: seq<Package>): string {
    (if web then "    <FrameworkReference Include=\"Microsoft.AspNetCore.App\" />\n" else "")
    + Each(packages, (p: Package) => "    <PackageReference Include=\"" + Escaped(p.name) + "\" Version=\"" + Escaped(p.version) + "\" />\n")
  }
}
