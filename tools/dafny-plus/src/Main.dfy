// dafny-plus: the commands for a project that uses the packages. See tools/README.md.
module DafnyPlus {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Env
  import Commands = ToolCommands
  import Derive
  import Packaging = ToolPackaging
  import Project = ToolProject

  const Usage :=
    "usage: dafny-plus COMMAND ...\n"
    + "  derive [--check] FILE.dfy|FOLDER ...   writes X.derived.dfy for each X.dfy with {:json}, {:table} or {:call}\n"
    + "                                         --check: writes nothing, fails when one is not up to date\n"
    + "\nIn the folder of a project, where lemmata.toml is:\n"
    + "  verify [FILE.dfy ...]                  proves src/, or these files, and takes the packages as proved\n"
    + "        [--users]                        and the files that need these, as a change can break their proofs\n"
    + "        [--seeds N]                      proves N times, each time with other random numbers for the solver, and says\n"
    + "                                         which proofs failed at least once, and which are slow\n"
    + "  test [FILE.dfy ...]                    runs the {:test} methods of tests/, or of these files, without proofs\n"
    + "        [--browser chromium|firefox|webkit]\n"
    + "                                         the page in a browser, for tests with Plus.PageTest; it needs Playwright\n"
    + "  build [-o FOLDER] [-r RUNTIME]         proves src/ and packages in folders of your own, and makes one\n"
    + "                                         native executable in bin/\n"
    + "        [--all]                          proves all packages, which takes many minutes, as `lem build` does\n"
    + "        [PROJECT | FILE.dfy|FILE.cs ...] of another project, or of files without one\n"
    + "        [--source FOLDER]                writes a project for .NET instead, to compile on Windows or macOS\n"
    + "        [--plain]                        with the C# as Dafny writes it, which is slower; a page keeps its long names\n"
    + "                                         a page in Dafny, [page] in lemmata.toml, becomes bin/index.html\n"
    + "  dev                                    shows the page as you write it, with its program when there is one: a page in\n"
    + "                                         Dafny, or one with a package.json\n"
    + "  package [-o FOLDER] [-r RUNTIME]       builds, and makes an installer: a .deb on Linux, a .dmg on macOS.\n"
    + "                                         For Windows, --source writes a script that makes an .msi there\n"
    + "\nOptions for Dafny come last, after --, such as: dafny-plus verify -- --cores:4\n"
    + "DAFNY_PLUS_PROOFS=2 in the environment: no more than 2 of your commands prove at the same time, and the others wait\n"

  method Main()
    decreases *
  {
    var words := Env.Args();
    if |words| == 0 || !(words[0] in ["derive", "verify", "test", "build", "dev", "package"]) {
      if words in [["help"], ["--help"], ["-h"]] {
        var _ := Console.Write(Usage);
        return;
      }
      var _ := Console.WriteError(Usage);
      Env.Exit(2);
    }
    var command := words[0];
    var arguments := Project.ReadArguments(command, words[1..]);
    if arguments.Failure? || (command == "derive" && arguments.value.paths == []) {
      var _ := Console.WriteError((if arguments.Failure? then "error: " + arguments.error + "\n" else "") + Usage);
      Env.Exit(2);
    }
    if command == "derive" {
      var ok := Derive.Run(arguments.value.paths, arguments.value.check);
      if !ok { Env.Exit(1); }
      return;
    }
    var done;
    match command {
      case "verify" => done := Commands.Verify(arguments.value);
      case "test" => done := Commands.Test(arguments.value);
      case "dev" => done := Commands.Dev(arguments.value);
      case "package" => done := Packaging.Package(arguments.value);
      case _ => done := Commands.Build(arguments.value);
    }
    if done.Failure? {
      if done.error.message != "" { var _ := Console.WriteErrorLine("error: " + done.error.message); }
      Env.Exit(done.error.code);
    }
  }
}
