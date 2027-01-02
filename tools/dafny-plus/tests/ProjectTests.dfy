module ToolProjectTests {
  import opened Std.Wrappers
  import opened ToolProject
  import Plus.Text

  method {:test} ReadsArguments() {
    expect ReadArguments("build", ["-o", "out", "a.dfy", "-r", "linux-arm64", "--", "--no-verify", "-o"])
        == Success(Arguments(["a.dfy"], out := "out", runtime := "linux-arm64", dafny := ["--no-verify", "-o"]));
    expect ReadArguments("derive", ["src", "--check"]) == Success(Arguments(["src"], check := true));
    expect ReadArguments("build", ["--source", "/tmp/a", "b"]) == Success(Arguments(["b"], source := "/tmp/a"));
    expect ReadArguments("build", ["--plain"]) == Success(Arguments(isPlain := true));
    expect ReadArguments("build", ["--all"]) == Success(Arguments(isAll := true));
    expect ReadArguments("verify", ["--all"]).Failure?;
    expect ReadArguments("verify", ["--seeds", "5", "a.dfy", "--users", "--", "--cores:1"]) == Success(Arguments(["a.dfy"], seeds := 5, users := true, dafny := ["--cores:1"]));
    var wrong := [("build", ["-o"]), ("build", ["-r", ""]), ("build", ["--check"]), ("test", ["--plain"]), ("verify", ["-o", "x"]), ("derive", ["src", "--"]), ("test", ["--cores", "2"]),
                  ("test", ["--browser"]), ("test", ["--browser", "netscape"]), ("test", ["--browser", ""]), ("verify", ["--browser", "webkit"]),
                  ("verify", ["--seeds"]), ("verify", ["--seeds", "0"]), ("verify", ["--seeds", "x"]), ("verify", ["--seeds", "a.dfy"]), ("build", ["--seeds", "5"]), ("test", ["--users"])];
    expect ReadArguments("test", ["a.dfy", "--browser", "firefox"]) == Success(Arguments(["a.dfy"], browser := "firefox"));
    expect ReadArguments("package", ["-o", "out"]) == Success(Arguments(out := "out")) && ReadArguments("package", ["--source", "x"]).Failure?;
    for i := 0 to |wrong| { expect ReadArguments(wrong[i].0, wrong[i].1).Failure?, wrong[i].0; }
  }

  method {:test} FindsOneNameForAFile() {
    expect Absolute("/a/b", "../c/./x.dfy") == "/a/c/x.dfy";
    expect Absolute("/a/b", ".") == "/a/b";
    expect Absolute("/a", "/d//e/") == "/d/e";
    expect Absolute("/a", "../../..") == "/";
  }

  method Reads(text: string, manifest: Manifest) {
    var r := ReadManifest(text);
    expect r == Success(manifest), text;
  }

  method Refuses(text: string, message: string) {
    var r := ReadManifest(text);
    expect r.Failure? && Text.Contains(r.error, message), text + ": " + if r.Failure? then r.error else "accepted";
  }

  method {:test} ReadsManifests() {
    Reads("[package]\nname = \"sums\" # not \"this\"\n\n[toolchain]\ndafny = \">= 4.11.0\"\n[options]\n"
        + "unicode-char = true\nstandard-libraries=false\n[dependencies]\nplus-core = { path = \"../a # b\" }\r\n# x = { path = \"no\" }\n"
        + "plus-sys={path=\"/lib/plus-sys\"}\n",
      Manifest("sums", ["../a # b", "/lib/plus-sys"], false, ["--unicode-char", "--standard-libraries:false"]));
    Reads("[package]\nname = \"a\"\n[dependencies]\nplus-core = \"^0.1.0\"\n", Manifest("a", [], true, []));
    Reads("[dependencies]\nplus-core = { version = \"1\" }\n", Manifest(restored := true));
    Reads("[dependencies.plus-core]\npath = \"../c\"\n[dependencies.x]\nversion = \"1\"\n", Manifest(folders := ["../c"], restored := true));
    Reads("[dependencies]\nplus-core = { version = \"1\", path = \"../c\" }", Manifest(folders := ["../c"]));
    Reads("[embed]\nfolder = \"page/build\"\n", Manifest(embedded := "page/build"));
    Reads("[package]\nversion = \"1.2.3\"\ndescription = \"b\"\n[embed]\nfolder = \"web/dist\"\nfrom = \"web\"\ntypes = \"web/src/dafny.ts\"\ndev = \"http://localhost:5173\"\n"
        + "[app]\ntitle = \"T\"\nid = \"a.b\"\nmaker = \"M\"\nicon = \"i.png\"\ncategories = \"Game;\"\ndepends = \"x\"\n",
      Manifest(version := "1.2.3", description := "b", embedded := "web/dist", page := Page("web", "web/src/dafny.ts", "http://localhost:5173"),
               app := App("T", "a.b", "M", "i.png", "Game;", "x")));
    Refuses("[app]\nicon = \"../i.png\"", "line 2: app.icon has to be in this project");
    Refuses("[app]\ntitel = \"T\"", "line 2: there is no titel in [app]");
    Refuses("[app]\ntitle = 3", "line 2: app.title has to be a text");
    Refuses("[embed]\ndev = \"localhost\"", "line 2: dev has to be an address");
    Refuses("[embed]\ndev = \"http://a\\\"b\"", "line 2: dev has to be an address");
    expect IsProgramName("my-program_2.x") && !IsProgramName("") && !IsProgramName("../x") && !IsProgramName("a/b") && !IsProgramName("-o");
  }

  // The same things in other words.
  method {:test} ReadsAllOfToml() {
    Reads("package.name = 'p'\n[ dependencies ]\nplus-core.path = '/a\\b'\n\"plus-sys\" = { 'path' = \"\\u00e9\\t\\\"\", } # x\n",
      Manifest("p", ["/a\\b", "\U{e9}\t\""]));
  }

  method {:test} PassesOptionsOn() {
    Reads("[options]\nfunction-syntax = \"3\"\nverification-time-limit = 45 # s\nunicode-char = \"false\"\nwarn-shadowing = \"true\"\n",
      Manifest(options := ["--function-syntax:3", "--verification-time-limit:45", "--unicode-char:false", "--warn-shadowing"]));
    Reads("[options]\nresource-limit = 1_000\nx = \"a_b\"\n", Manifest(options := ["--resource-limit:1000", "--x:a_b"]));
    // The command line counts first, then the project, then the tool.
    expect ToVerify([], []) == ["--allow-warnings", "--cores:2", "--verification-time-limit:60"];
    var project := ["--verification-time-limit:120", "--allow-warnings:false", "--unicode-char"];
    expect ToVerify(["--cores", "4"], project) == ["--verification-time-limit:120", "--allow-warnings:false", "--unicode-char", "--cores", "4"],
      ToVerify(["--cores", "4"], project);
    expect ToVerify(["--verification-time-limit=9"], project) == ["--cores:2", "--allow-warnings:false", "--unicode-char", "--verification-time-limit=9"];
    expect ToTest(["--unicode-char:false"], project + ["--output:mine"], "ours")
        == ["--no-verify", "--cores:2", "--verification-time-limit:120", "--allow-warnings:false", "--output:ours", "--unicode-char:false"];
    Refuses("[options]\n\nlibrary = [\"a\"]\n", "line 3: an option is");
    Refuses("[options]\na.b = 1\n", "line 2: an option is");
  }

  method {:test} KnowsTheTimeLimit() {
    expect ToMeasure([], ["--unicode-char"]) == ["--allow-warnings", "--cores:2", "--verification-time-limit:30", "--unicode-char"];
    var limits := [([], [], 30), ([], ["--verification-time-limit:120"], 120), (["--cores:4", "--verification-time-limit=9"], ["--verification-time-limit:120"], 9),
                   (["--verification-time-limit", "45", "--cores:4"], [], 45), (["--verification-time-limit:0"], [], 0)];
    for i := 0 to |limits| { expect TimeLimit(ToMeasure(limits[i].0, limits[i].1)) == limits[i].2, limits[i]; }
  }

  method {:test} SaysWhatIsNotProved() {
    var files := ["/a/src/B.dfy", "/a/src/C.dfy", "/a/tests/D.dfy", "E.dfy", "F.dfy", "G.dfy", "H.dfy"];
    var said := [NotProved(1, files[..1]), NotProved(2, files[..5]), NotProved(1, files)];
    expect said[0] == "not proved again: 1 file that needs it (B.dfy); `verify --users` proves it too", said[0];
    expect said[1] == "not proved again: 5 files that need them (B.dfy, C.dfy, D.dfy, E.dfy, F.dfy); `verify --users` proves them too", said[1];
    expect said[2] == "not proved again: 7 files that need it (B.dfy, C.dfy, D.dfy, E.dfy, F.dfy and 2 more); `verify --users` proves them too", said[2];
  }

  method {:test} DividesOptionsOfBuild() {
    var given := ["--cores:4", "--no-verify:false", "--optimize-erasable-datatype-wrapper:false"];
    expect ForProofs(given) == ["--cores:4"] && AfterProofs(given) == ["--cores:4", "--optimize-erasable-datatype-wrapper:false", "--no-verify"];
    expect ToVerify([], ["--no-verify", "--optimize-erasable-datatype-wrapper:false", "--unicode-char"]) == ["--allow-warnings", "--cores:2", "--verification-time-limit:60", "--unicode-char"];
    expect !IsWithoutProofs(given) && IsWithoutProofs(["--no-verify"]) && IsWithoutProofs(["--cores:4", "--no-verify:true"]);
  }

  method {:test} RefusesTwoValues() {
    Refuses("[options]\nunicode-char = true\nunicode-char = false\n", "line 3: options.unicode-char has a value already");
    Refuses("[package]\nname = \"a\"\n\n[package]\n\"name\" = \"b\"\n", "line 5: package.name has a value already");
    Refuses("[dependencies]\nx = { path = \"a\" }\nx.path = \"b\"\n", "line 3: dependencies.x.path has a value already");
    // Each of these is another one.
    Reads("[package]\nname = \"p\"\n[[bin]]\nname = \"a\"\n[bin.more]\nx = 1\n[[bin]]\nname = \"b\"\n[bin.more]\nx = 2\n", Manifest("p"));
  }

  // What is in a text or a list of several lines is no line of its own.
  method {:test} SkipsTexts() {
    Reads("[package]\ndescription = \"\"\"\nname = \"no\"\n[options]\nx = true \\\"\"\" \\\n   \"\"\"\nauthors = [ \"a\", # name = \"b\"\n  'c]', [1, 2],\n]\nname = \"p\"\n[[bin]]\nname = \"no\"\nat = 1979-05-27 07:32:00\n",
      Manifest("p", description := "name = \"no\"\n[options]\nx = true \"\"\" "));
  }

  method {:test} SaysWhatIsWrong() {
    Refuses("[package\nname = \"a\"", "line 1: expected ]");
    Refuses("[package]\nname = \"a", "line 2: this text does not end");
    Refuses("[package]\nname = 5\n", "line 2: package.name has to be a text");
    Refuses("[package]\nname \"a\"\n", "line 2: expected =");
    Refuses("a = \"C:\\dir\"", "line 1: a backslash is written");
    Refuses("a = \"\\ud800\"", "line 1: there is no such character");
    Refuses("a = 'x' y", "line 1: expected the end of the line");
    Refuses("a =\nb = 1", "line 1: expected a value");
    Refuses("a = { b = 1", "line 1: expected }");
    Refuses("a = [ 1", "line 1: expected ]");
    Refuses("\n = 1", "line 2: expected a name");
    var outside := ["/etc", "..", "../a", "a/../..", "", "./a", "a//b", "a/"];
    for i := 0 to |outside| { Refuses("[embed]\nfolder = \"" + outside[i] + "\"", "line 2: embed.folder has to be in this project"); }
    Refuses("[dependencies]\na = { path = 1 }", "line 2: a path has to be a text");
  }

  method {:test} OptionsOfTheUserWin() {
    var defaults := ["--unicode-char", "--cores:2", "--standard-libraries"];
    expect WithDefaults([], defaults) == defaults;
    expect WithDefaults(["--cores", "4"], defaults) == ["--unicode-char", "--standard-libraries", "--cores", "4"];
    expect WithDefaults(["--cores:4", "--unicode-char=false"], defaults) == ["--standard-libraries", "--cores:4", "--unicode-char=false"];
    expect WithDefaults([], ["--no-verify", "--no-verify"]) == ["--no-verify"];
  }

  method {:test} ReadsWhatCodeNeeds() {
    var code := "// Externs\n// nuget: Npgsql 8.0.6\n// static: e_sqlite3 = libsqlite3.a -lm -ldl\n // nuget: Not This\n// nuget: Broken\n";
    expect PackagesIn(code) == [Package("Npgsql", "8.0.6")];
    expect LibrariesIn(code) == [Library("e_sqlite3", "libsqlite3.a", ["-lm", "-ldl"])];
    expect Latest([Package("A", "8.0.6"), Package("B", "1"), Package("A", "8.0.11"), Package("A", "8.0.9")]) == [Package("A", "8.0.11"), Package("B", "1")];
    expect IsLater("8.0.11", "8.0.6") && !IsLater("8.0.6", "8.0.11") && IsLater("2.0.1", "2.0") && !IsLater("2", "2") && IsLater("10", "9.9");
  }

  method {:test} WritesProjectFiles() {
    var file := ProjectFile("sums", "8", ["/a & b/50%;/X.cs"], true, [Package("Npgsql", "8.0.6")], [Library("s", "/usr/lib/libs.a", ["-lm"])]);
    var parts := ["<TargetFramework>net8.0<", "<AssemblyName>sums<", "\"/a %26 b/50%25%3B/X.cs\"", "Microsoft.AspNetCore.App",
                  "\"Npgsql\" Version=\"8.0.6\"", "<DirectPInvoke Include=\"s\" />", "<LinkerArg Include=\"-lm\" />", "GCgen0size", "DAFNY_PLUS_SERVER"];
    for i := 0 to |parts| { expect Text.Contains(file, parts[i]), parts[i]; }
    var small := ProjectFile("a", "8", [], false, [], []);
    expect !Text.Contains(small, "Embedded") && !Text.Contains(small, "WinExe");
    var page := ProjectFile("a", "8", [], false, [], [], true, "web", "/a;b/web");
    expect Text.Contains(page, "Include=\"/a%3Bb/web/**/*\" WithCulture=\"false\" LogicalName=\"embed/web/%(RecursiveDir)%(Filename)%(Extension)\"");
    expect Text.Contains(page, ">WinExe<") && HasWindow("// a\n// window: app\n") && !HasWindow("// window: none\n// a window: app\n");
    expect !Text.Contains(small, "AspNetCore") && !Text.Contains(small, "GCgen0size") && !Text.Contains(small, "SERVER");
  }

  method {:test} TellsTestsWhatTheyNeed() {
    expect PropsFile(true, [Package("A&B", "1.2")]) == "<Project>\n  <ItemGroup>\n    <FrameworkReference Include=\"Microsoft.AspNetCore.App\" />\n"
      + "    <PackageReference Include=\"A%26B\" Version=\"1.2\" />\n  </ItemGroup>\n</Project>\n";
    expect !Text.Contains(PropsFile(false, []), "Reference");
  }

  method {:test} KnowsPathsThatNeedAnother() {
    var easy := ["/home/me/a-b_c.d/x", "/tmp/\U{f1}/@1", "/a+b=c"];
    var hard := ["/a b", "/o(1)", "/R&D", "/it's", "/a;b", "/a,b", "/a%20b", "/$HOME", "/`a`", "/a\"b", "/star*", "/a\nb", "/a\\b"];
    for i := 0 to |easy| { expect IsEasyPath(easy[i]), easy[i]; }
    for i := 0 to |hard| { expect !IsEasyPath(hard[i]), hard[i]; }
    expect Escaped("/a;b,c%20 d") == "/a%3Bb%2Cc%2520 d";
  }

  // What the program prints stays, also when it looks alike.
  method {:test} LeavesOutNoise() {
    expect WithoutNoise("a\nCLI: Warning: The file '/x/X.dfy' was passed to --library. Verification for that file might ...\nb") == "a\nb\n";
    expect WithoutNoise("/x.cs(1,2): warning CS0105: twice [/x.csproj]\n") == "" && WithoutNoise("") == "";
    expect WithoutNoise("Starting verification of mutation 2/3 with seed 15\nThe total consumed resources are 0\nThe most demanding 10 verification tasks consumed these resources:\nResults File: /tmp/x/proofs.csv\n") == "";
    expect WithoutNoise("Results File: /home/me/mine.csv\n") != "";
    var mine := "T.N: program warning CS0000: hello\nit was passed to --library\n";
    expect WithoutNoise(mine) == mine;
  }
}
