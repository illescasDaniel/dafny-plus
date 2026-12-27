// sha256: prints the SHA-256 digest of files, in the format of sha256sum.
//   sha256 FILE...
// Exit code: 0, 1 when some file could not be read, 64 for wrong usage.
module Sha256 {
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Hash
  import Plus.Hex
  import opened Std.Wrappers

  method Main() {
    var paths := Env.Args();
    if |paths| == 0 {
      var _ := Console.WriteErrorLine("usage: sha256 FILE...");
      Env.Exit(64);
    }
    var failed := false;
    for i := 0 to |paths| {
      var digest := Hash.Sha256OfFile(paths[i]);
      match digest {
        case Success(bytes) =>
          var written := Console.WriteLine(Hex.OfBytes(bytes) + "  " + paths[i]);
          if written.Failure? { Env.Exit(1); }
        case Failure(error) =>
          failed := true;
          var reason := match error
            case NotFound(_) => "no such file"
            case PermissionDenied(_) => "permission denied"
            case IsADirectory(_) => "is a directory"
            case _ => "cannot be read";
          var _ := Console.WriteErrorLine("sha256: " + paths[i] + ": " + reason);
      }
    }
    if failed { Env.Exit(1); }
  }
}
