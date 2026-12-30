// Externs of Plus.Http.Assets (Assets.dfy). No exception leaves this file.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DFile = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<byte>>;

  public static class AssetsExterns {
    private const string Mark = "embed/";   // as in the project file that dafny-plus writes

    public static void Load(DString folder, out DString problem, out Dafny.ISequence<DFile> files) {
      problem = Dafny.Sequence<Dafny.Rune>.Empty;
      files = Dafny.Sequence<DFile>.Empty;
      try {
        var found = new System.Collections.Generic.List<DFile>();
        var name = HttpInterop.ToNet(folder).TrimEnd('/');
        var program = typeof(AssetsExterns).Assembly;
        var start = Mark + name + "/";
        foreach (var resource in program.GetManifestResourceNames()) {
          var path = resource.Replace('\\', '/');   // written on Windows
          if (!path.StartsWith(start, System.StringComparison.Ordinal)) { continue; }
          using var stream = program.GetManifestResourceStream(resource);
          var bytes = new byte[stream.Length];
          stream.ReadExactly(bytes);
          found.Add(File(path.Substring(start.Length), bytes));
        }
        if (found.Count == 0) {
          var root = System.IO.Path.GetFullPath(name);
          if (!System.IO.Directory.Exists(root)) {
            problem = HttpInterop.ToDafny("no files of \"" + name + "\" in this program, and there is no folder " + root);
            return;
          }
          foreach (var file in System.IO.Directory.EnumerateFiles(root, "*", System.IO.SearchOption.AllDirectories)) {
            found.Add(File(System.IO.Path.GetRelativePath(root, file).Replace('\\', '/'), System.IO.File.ReadAllBytes(file)));
          }
        }
        files = HttpInterop.Own(found.ToArray());
      } catch (System.Exception e) {
        problem = HttpInterop.ToDafny(e.Message);
      }
    }

    private static DFile File(string name, byte[] bytes) {
      return _System.Tuple2<DString, Dafny.ISequence<byte>>.create(HttpInterop.ToDafny(name), HttpInterop.Own(bytes));
    }
  }
}
