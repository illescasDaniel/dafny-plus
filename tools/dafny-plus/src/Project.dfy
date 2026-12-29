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

  // ---------------------------------------------------------------- arguments

  // `out` and `runtime` are "" when they are not there. `isPlain`: leave the C# of Dafny as it is. `dafny` is what comes after "--".
  datatype Arguments = Arguments(paths: seq<string> := [], check: bool := false, out: string := "", runtime: string := "",
                                 isPlain: bool := false, dafny: seq<string> := [])

  function ReadArguments(command: string, words: seq<string>, read: Arguments := Arguments()): Result<Arguments, string>
    decreases |words|
  {
    if |words| == 0 then Success(read)
    else
      var word, rest := words[0], words[1..];
      if word == "--" && command != "derive" then Success(read.(dafny := rest))
      else if word == "--check" && command == "derive" then ReadArguments(command, rest, read.(check := true))
      else if word == "--plain" && command == "build" then ReadArguments(command, rest, read.(isPlain := true))
      else if word in ["-o", "-r"] && command == "build" then
        if |rest| == 0 || rest[0] == "" then Failure(word + " needs a value")
        else ReadArguments(command, rest[1..], if word == "-o" then read.(out := rest[0]) else read.(runtime := rest[0]))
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

  // ---------------------------------------------------------------- lemmata.toml

  // `folders` are the packages with a path, as they are written there. `restored` says whether there are others, which lem has to fetch.
  datatype Manifest = Manifest(name: string, folders: seq<string>, restored: bool, options: seq<string>)

  // The line up to a "#" that is not in quotes.
  function {:tailrecursion} WithoutComment(line: string, i: nat := 0, quoted: bool := false): string
    requires i <= |line|
    decreases |line| - i
  {
    if i == |line| || (line[i] == '#' && !quoted) then line[..i]
    else WithoutComment(line, i + 1, if line[i] == '"' then !quoted else quoted)
  }

  // What is between the first two quotes.
  function Quoted(text: string): Option<string> {
    var from :- Text.IndexOf(text, '"');
    var to :- Text.Find(text, "\"", from + 1);
    if from + 1 <= to <= |text| then Some(text[from + 1..to]) else None
  }

  // The path of { path = "../plus-core" }.
  function PathIn(value: string): Option<string> {
    var at :- Text.Find(value, "path");
    var rest := if at + 4 <= |value| then Text.Trim(value[at + 4..]) else "";
    if Text.StartsWith(rest, "=") then Quoted(rest) else None
  }

  function Entry(m: Manifest, section: string, key: string, value: string): Manifest {
    var path := if Text.StartsWith(value, "{") then PathIn(value)
                else if Text.StartsWith(section, "dependencies.") && key == "path" then Quoted(value) else None;
    if section == "package" && key == "name" then m.(name := Quoted(value).GetOr(""))
    else if section == "options" && value == "true" then m.(options := m.options + ["--" + key])
    else if section == "options" && value == "false" then m.(options := m.options + ["--" + key + ":false"])
    else if path.Some? then m.(folders := m.folders + [path.value])
    else if section == "dependencies" || (Text.StartsWith(section, "dependencies.") && key == "version") then m.(restored := true)
    else m
  }

  function {:tailrecursion} ReadLines(lines: seq<string>, section: string, m: Manifest): Manifest {
    if |lines| == 0 then m
    else
      var line := Text.Trim(WithoutComment(lines[0]));
      if Text.StartsWith(line, "[") && Text.EndsWith(line, "]") && |line| >= 2 then ReadLines(lines[1..], line[1..|line| - 1], m)
      else
        match Text.IndexOf(line, '=')
        case None => ReadLines(lines[1..], section, m)
        case Some(i) => ReadLines(lines[1..], section, Entry(m, section, Text.Trim(line[..i]), Text.Trim(line[i + 1..])))
  }

  function ReadManifest(text: string): Manifest { ReadLines(Text.Lines(text), "", Manifest("", [], false, [])) }

  // A name becomes a file and goes into the project file of .NET.
  predicate IsProgramName(name: string) {
    name != "" && name[0] != '-' && name[0] != '.' && forall c <- name :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in "-_."
  }

  // ---------------------------------------------------------------- options for Dafny

  // --cores of "--cores:2", "--cores=2" and "--cores".
  function NameOf(option: string): string { Text.SplitBy(option, c => c == ':' || c == '=')[0] }

  predicate Given(options: seq<string>, name: string) { exists option <- options :: NameOf(option) == name }

  // The options of the user, and before them those of `defaults` that have no value yet. Dafny refuses an option that is there twice.
  function WithDefaults(options: seq<string>, defaults: seq<string>): (r: seq<string>)
    ensures forall option <- options :: option in r
    ensures forall option <- defaults :: Given(r, NameOf(option))
  {
    if |defaults| == 0 then options
    else
      var r := WithDefaults(options, defaults[1..]);
      if Given(r, NameOf(defaults[0])) then r else [defaults[0]] + r
  }

  // ---------------------------------------------------------------- the output of Dafny

  // Dafny warns about every library that is a source file, and .NET about the code that Dafny writes. Neither says anything about the program.
  predicate IsNoise(line: string) { Text.Contains(line, "passed to --library") || Text.Contains(line, "warning CS") }

  function WithoutNoise(output: string): string {
    var lines := Sort.Where(Text.Lines(output), (line: string) => !IsNoise(line));
    if lines == [] then "" else Text.Join(lines, "\n") + "\n"
  }

  // ---------------------------------------------------------------- Dafny files

  // Whether the file has a method Main. The program that runs the tests has one of its own.
  predicate HasMain(source: string) { exists line <- Text.Lines(source) :: IsMain(Text.Trim(line)) }

  // Without the {:attributes} at the start.
  function WithoutAttributes(text: string): string
    decreases |text|
  {
    if !Text.StartsWith(text, "{") then text
    else match Text.IndexOf(text, '}')
      case Some(i) => var rest := text[i + 1..]; if |rest| > 0 && Text.IsWhitespace(rest[0]) then WithoutAttributes(rest[1..]) else WithoutAttributes(rest)
      case None => ""
  }

  predicate IsMain(line: string) {
    Text.StartsWith(line, "method ") && |line| >= 7 &&
    var name := Text.Trim(WithoutAttributes(Text.Trim(line[7..])));
    Text.StartsWith(name, "Main") && |name| >= 4 && Text.StartsWith(Text.Trim(name[4..]), "(")
  }

  // ---------------------------------------------------------------- C# files

  // Comments at the start of a line say what a C# file needs:
  //   // nuget: PACKAGE VERSION                    the latest, when several files name the same package
  //   // static: LIBRARY = FILE.a [-lOTHER ...]    a library for P/Invoke that becomes part of the executable when this machine has
  //                                                FILE.a. Otherwise the shared library of the NuGet package goes next to the executable
  datatype Package = Package(name: string, version: string)
  datatype Library = Library(name: string, archive: string, others: seq<string>)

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
    else (if text[0] in "%$@;*?'()&<>\"" then "%" + Text.ToUpperAscii(Hex.OfBytes(Utf8.EncodeChar(text[0]))) else [text[0]]) + Escaped(text[1..])
  }

  function Each<T>(all: seq<T>, line: T -> string): string {
    if |all| == 0 then "" else line(all[0]) + Each(all[1..], line)
  }

  // `major` is that of .NET, `externs` are paths, `libraries` those that become part of the executable, with the path of their archive.
  function ProjectFile(name: string, major: string, externs: seq<string>, web: bool, packages: seq<Package>, libraries: seq<Library>): string {
    "<Project Sdk=\"Microsoft.NET.Sdk\">\n"
    + "  <PropertyGroup>\n"
    + "    <OutputType>Exe</OutputType>\n"
    + "    <TargetFramework>net" + Escaped(major) + ".0</TargetFramework>\n"
    + "    <AssemblyName>" + Escaped(name) + "</AssemblyName>\n"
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
    + "  </PropertyGroup>\n"
    + "  <ItemGroup>\n"
    + "    <Compile Include=\"gen/*.cs\" />\n"
    + Each(externs, (path: string) => "    <Compile Include=\"" + Escaped(path) + "\" />\n")
    + (if web then "    <FrameworkReference Include=\"Microsoft.AspNetCore.App\" />\n" else "")
    + Each(packages, (p: Package) => "    <PackageReference Include=\"" + Escaped(p.name) + "\" Version=\"" + Escaped(p.version) + "\" />\n")
    + Each(libraries, (l: Library) =>
        "    <DirectPInvoke Include=\"" + Escaped(l.name) + "\" />\n    <NativeLibrary Include=\"" + Escaped(l.archive) + "\" />\n"
        + Each(l.others, (other: string) => "    <LinkerArg Include=\"" + Escaped(other) + "\" />\n"))
    // Up to 64 MB of new objects before the garbage collector looks at them, instead of what .NET takes, which is about half of the cache of
    // the processor. A server has little that stays, and each look stops all its threads. (Programs with much that stays get slower.) .NET
    // reads the number as hexadecimal.
    + (if web then "    <IlcArg Include=\"--runtimeopt:GCgen0size=4000000\" />\n" else "")
    + "  </ItemGroup>\n"
    + "</Project>\n"
  }
}
