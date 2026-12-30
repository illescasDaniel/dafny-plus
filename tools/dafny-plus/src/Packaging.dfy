// dafny-plus package: an installer for the system that this runs on, from a new build. A Debian package is written here, from its first byte;
// on macOS the script does it that `build --source` writes as well. See Installers.dfy.
module ToolPackaging {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import opened ToolArchives
  import opened ToolCommands
  import opened ToolProject
  import Folders = ToolFolders
  import Installers = ToolInstallers
  import Plus.Clock
  import Plus.Compress
  import Plus.Console
  import Plus.Files
  import Plus.Path
  import Plus.Random
  import Plus.Text
  import Plus.Utf8

  method Package(arguments: Arguments) returns (r: Done)
    decreases *
  {
    if |arguments.paths| > 1 { return Failure(Stop("package takes one project", 2)); }
    var project :- Open(if arguments.paths == [] then "." else arguments.paths[0]);
    var problem := Installers.Problem(project.manifest);
    if problem != "" { return Failure(Stop("lemmata.toml: " + problem)); }
    var icon :- Icon(project);
    var system := Ask("uname", ["-s"]);
    if system != "Linux" && system != "Darwin" {
      return Failure(Stop("this makes installers on Linux and macOS. For Windows: dafny-plus build --source FOLDER, and there package.ps1"));
    }
    if system == "Linux" && !Installers.IsPackageName(project.name) {
      return Failure(Stop("a Debian package has a name of small letters, digits, +, - and .: not " + project.name));
    }
    var here :- Here();
    var out := if arguments.out != "" then Absolute(here, arguments.out) else Path.Join(project.folder, "bin");
    // A folder of its own: in bin/ there can be files that do not belong to this program.
    var id := Random.Uuid();
    var work := Path.JoinAll([out, ".installer-" + id]);
    var program := Path.Join(work, "bin");
    r := Build(arguments.(out := program, paths := [project.folder]));
    if r.Success? {
      if system == "Linux" { r := Debian(project, program, icon, out); } else { r := DiskImage(project, work, program, out); }
    }
    Folders.Remove(work);
  }

  method DiskImage(project: Sources, work: string, program: string, out: string) returns (r: Done) {
    var _ :- WriteInstallers(project, work);
    r := Run("sh", [Path.Join(work, "package.sh"), program, out]);
  }

  // The files of the program: all in one folder.
  method Collected(folder: string) returns (r: Result<seq<(string, seq<uint8>)>, Stop>) {
    var names := Files.List(folder);
    if names.Failure? { return Failure(Stop(Folders.Describe(names.error))); }
    var files := [];
    for i := 0 to |names.value| {
      var name := names.value[i];
      if Text.EndsWith(name, ".dbg") { continue; }
      var bytes := Files.ReadBytes(Path.Join(folder, name));
      if bytes.Failure? { return Failure(Stop(Folders.Describe(bytes.error))); }
      files := files + [(name, bytes.value)];
    }
    return Success(files);
  }

  method Debian(project: Sources, program: string, icon: seq<uint8>, out: string) returns (r: Done) {
    var files :- Collected(program);
    var architecture, libc, window := None, 17, false;
    var size: nat := |icon|;
    for i := 0 to |files| {
      var newest := NewestLibc(files[i].1);
      if newest > libc { libc := newest; }
      size := size + |files[i].1|;
      if files[i].0 == project.name { architecture := Architecture(files[i].1); }
    }
    if architecture.None? { return Failure(Stop("the program is not one for Linux on x64 or arm64")); }
    for i := 0 to |project.externs| {
      var code :- Read(project.externs[i]);
      window := window || HasWindow(code);
    }
    var now := Clock.Now();
    var time := if now.UnixSeconds() < 0 then 0 else now.UnixSeconds();
    var m := project.manifest;
    var data := Installers.Contents(m, files, window, icon);
    var control := [Entry("./control", File, Utf8.Encode(Installers.Control(m, architecture.value, libc, window, size)))];
    if exists e <- data + control :: !Fits(e) { return Failure(Stop("a file has a name that is too long for a package")); }
    Say("== " + m.name + "_" + m.version + "_" + architecture.value + ".deb");
    var first := Compress.Compress(Tar(control, time), Compress.Gzip);
    var second := Compress.Compress(Tar(data, time), Compress.Gzip);
    var package := Ar([("debian-binary", Utf8.Encode("2.0\n")), ("control.tar.gz", first), ("data.tar.gz", second)], time);
    var path := Path.Join(out, m.name + "_" + m.version + "_" + architecture.value + ".deb");
    var _ :- WriteBytes(path, package);
    var _ := Console.WriteLine(path);
    return Success(());
  }
}
