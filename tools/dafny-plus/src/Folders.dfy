// Finding and removing files, for the commands of dafny-plus.
module ToolFolders {
  import opened Std.Wrappers
  import Plus.Files
  import Plus.Path
  import Plus.Text

  function Describe(error: Files.Error): string {
    error.path + ": " +
    match error
    case NotFound(_) => "there is no such file"
    case PermissionDenied(_) => "permission denied"
    case IsADirectory(_) => "this is a folder"
    case InvalidText(_) => "not a text in UTF-8"
    case Other(_, message) => message
    case _ => "cannot be used"
  }

  // Folders that hold no sources of a project.
  const Left := ["bin", "obj", "deps"]

  predicate HasEnding(name: string, endings: seq<string>) { exists ending <- endings :: Text.EndsWith(name, ending) }

  // These files, and those of these folders that have one of the endings.
  method Within(paths: seq<string>, endings: seq<string>) returns (files: seq<string>)
    decreases *
  {
    files := [];
    var todo := paths;
    while |todo| > 0
      decreases *
    {
      var path := todo[0];
      todo := todo[1..];
      var folder := Files.IsDirectory(path);
      var names := Failure(Files.InvalidPath(path));
      if folder { names := Files.List(path); }
      if names.Failure? {
        files := files + [path];   // reading it says what is wrong
      } else {
        for i := 0 to |names.value| {
          var name := names.value[i];
          var inside := Path.Join(path, name);
          var deeper := Files.IsDirectory(inside);
          if deeper && !(name in Left) && !Text.StartsWith(name, ".") { todo := todo + [inside]; }
          if !deeper && HasEnding(name, endings) { files := files + [inside]; }
        }
      }
    }
  }

  // Removes a folder that this program made, with everything in it. Links are removed and not followed. What cannot be removed stays.
  method Remove(folder: string)
    decreases *
  {
    var gone := Files.Delete(folder);     // a file, a link, or an empty folder
    if gone.Success? || !gone.error.DirectoryNotEmpty? { return; }
    var names := Files.List(folder);
    if names.Failure? { return; }
    for i := 0 to |names.value| { Remove(Path.Join(folder, names.value[i])); }
    var _ := Files.Delete(folder);
  }
}
