module PlusCoreTests.PathTests {
  import Plus.Path
  import opened Std.Wrappers

  method {:test} Join() {
    expect Path.Join("a", "b") == "a/b";
    expect Path.Join("a/", "b") == "a/b";
    expect Path.Join("a", "/b") == "/b";
    expect Path.Join("", "b") == "b";
    expect Path.Join("/", "b") == "/b";
    expect Path.JoinAll(["/usr", "local", "bin"]) == "/usr/local/bin";
  }

  method {:test} FileName() {
    expect Path.FileName("a/b.txt") == "b.txt";
    expect Path.FileName("a/b/") == "b";
    expect Path.FileName("b") == "b";
    expect Path.FileName("/") == "";
    expect Path.FileName("") == "";
  }

  method {:test} Parent() {
    expect Path.Parent("a/b") == Some("a");
    expect Path.Parent("a/b/") == Some("a");
    expect Path.Parent("a//b") == Some("a");
    expect Path.Parent("/a") == Some("/");
    expect Path.Parent("a") == Some("");
    expect Path.Parent("/") == None;
    expect Path.Parent("") == None;
  }

  method {:test} ExtensionAndStem() {
    expect Path.Extension("a/b.tar.gz") == Some("gz");
    expect Path.Stem("a/b.tar.gz") == "b.tar";
    expect Path.Extension("b.") == Some("");
    expect Path.Extension("b") == None;
    expect Path.Extension(".profile") == None;
    expect Path.Stem(".profile") == ".profile";
    expect Path.Extension("a.d/b") == None;
  }

  method {:test} Components() {
    expect Path.Components("/usr//lib/") == ["usr", "lib"];
    expect Path.Components("") == [];
    expect Path.IsAbsolute("/usr") && !Path.IsAbsolute("usr");
  }

  method {:test} Long() {
    var slashes := seq(100_000, i requires 0 <= i => '/');
    expect Path.StripTrailingSeparators("a" + slashes) == "a";
    expect Path.StripTrailingSeparators(slashes) == "/";
    var names := seq(100_000, i requires 0 <= i => if i % 2 == 0 then "ab" else "c/");
    var path := Path.JoinAll(names);
    expect |path| == 250_000 && path[..8] == "ab/c/ab/";
  }

  method {:test} JoinsLikeJoin() {
    var parts := ["", "a", "/", "/b", "c/", " ", "", "d"];
    for i := 0 to |parts| {
      for k := 0 to |parts| {
        for m := 0 to |parts| {
          var a, b, c := parts[i], parts[k], parts[m];
          expect Path.JoinAll([a, b, c]) == Path.Join(Path.Join(Path.Join("", a), b), c), [a, b, c];
        }
      }
    }
  }
}
