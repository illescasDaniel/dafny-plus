module ToolProjectTests {
  import opened Std.Wrappers
  import opened ToolProject
  import Plus.Text

  method {:test} ReadsArguments() {
    expect ReadArguments("build", ["-o", "out", "a.dfy", "-r", "linux-arm64", "--", "--no-verify", "-o"])
        == Success(Arguments(["a.dfy"], out := "out", runtime := "linux-arm64", dafny := ["--no-verify", "-o"]));
    expect ReadArguments("derive", ["src", "--check"]) == Success(Arguments(["src"], check := true));
    expect ReadArguments("build", ["--plain"]) == Success(Arguments(isPlain := true));
    var wrong := [("build", ["-o"]), ("build", ["-r", ""]), ("build", ["--check"]), ("test", ["--plain"]), ("verify", ["-o", "x"]), ("derive", ["src", "--"]), ("test", ["--cores", "2"])];
    for i := 0 to |wrong| { expect ReadArguments(wrong[i].0, wrong[i].1).Failure?, wrong[i].0; }
  }

  method {:test} FindsOneNameForAFile() {
    expect Absolute("/a/b", "../c/./x.dfy") == "/a/c/x.dfy";
    expect Absolute("/a/b", ".") == "/a/b";
    expect Absolute("/a", "/d//e/") == "/d/e";
    expect Absolute("/a", "../../..") == "/";
  }

  method {:test} ReadsManifests() {
    expect ReadManifest("[package]\nname = \"sums\" # not \"this\"\nversion = \"1.0.0\"\n\n[toolchain]\ndafny = \">= 4.11.0\"\n[options]\n"
        + "unicode-char = true\nstandard-libraries=false\n[dependencies]\nplus-core = { path = \"../a # b\" }\r\n# x = { path = \"no\" }\n"
        + "plus-sys={path=\"/lib/plus-sys\"}\n")
      == Manifest("sums", ["../a # b", "/lib/plus-sys"], false, ["--unicode-char", "--standard-libraries:false"]);
    expect ReadManifest("[package]\nname = \"a\"\n[dependencies]\nplus-core = \"^0.1.0\"\n") == Manifest("a", [], true, []);
    expect ReadManifest("[dependencies]\nplus-core = { version = \"1\" }\n") == Manifest("", [], true, []);
    expect ReadManifest("[dependencies.plus-core]\npath = \"../c\"\n[dependencies.x]\nversion = \"1\"\n") == Manifest("", ["../c"], true, []);
    expect IsProgramName("my-program_2.x") && !IsProgramName("") && !IsProgramName("../x") && !IsProgramName("a/b") && !IsProgramName("-o");
  }

  method {:test} OptionsOfTheUserWin() {
    var defaults := ["--unicode-char", "--cores:2", "--standard-libraries"];
    expect WithDefaults([], defaults) == defaults;
    expect WithDefaults(["--cores", "4"], defaults) == ["--unicode-char", "--standard-libraries", "--cores", "4"];
    expect WithDefaults(["--cores:4", "--unicode-char=false"], defaults) == ["--standard-libraries", "--cores:4", "--unicode-char=false"];
    expect WithDefaults([], ["--no-verify", "--no-verify"]) == ["--no-verify"];
  }

  method {:test} FindsMain() {
    var yes := ["method Main()", "  method Main (args: seq<string>)", "module A { }\n  method {:main} Main()\n", "method {:print} {:x} Main()"];
    var no := ["method MainLoop()", "// method Main()", "function Main()", "method Other() { Main(); }", ""];
    for i := 0 to |yes| { expect HasMain(yes[i]), yes[i]; }
    for i := 0 to |no| { expect !HasMain(no[i]), no[i]; }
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
                  "\"Npgsql\" Version=\"8.0.6\"", "<DirectPInvoke Include=\"s\" />", "<LinkerArg Include=\"-lm\" />", "GCgen0size"];
    for i := 0 to |parts| { expect Text.Contains(file, parts[i]), parts[i]; }
    var small := ProjectFile("a", "8", [], false, [], []);
    expect !Text.Contains(small, "AspNetCore") && !Text.Contains(small, "GCgen0size");
  }

  method {:test} LeavesOutNoise() {
    expect WithoutNoise("a\nwarning: X.dfy passed to --library\nb") == "a\nb\n";
    expect WithoutNoise("/x.cs(1,2): warning CS0105: twice\n") == "" && WithoutNoise("") == "";
  }
}
