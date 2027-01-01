// What Files.Below and Files.Reachable say about a folder, in lines that windows.ps1 can compare.
module FilesLive {
  import opened Std.Wrappers
  import Plus.Env
  import Plus.Files
  import Plus.Text

  method {:main} Main() {
    var arguments := Env.Args();
    if |arguments| != 1 { print "files-live FOLDER\n"; return; }
    var below := Files.Below(arguments[0]);
    print "below: ", if below.Success? then Text.Join(below.value, "|") else Kind(below.error), "\n";
    var found := Files.Reachable(arguments[0]);
    if found.Failure? { print "reachable: ", Kind(found.error), "\n"; return; }
    print "reachable: ", Text.Join(found.value.files, "|"), "\nclosed: ", Text.Join(found.value.closed, "|"), "\n";
  }

  function Kind(error: Files.Error): string { if error.PermissionDenied? then "PermissionDenied" else Files.Describe(error) }
}
