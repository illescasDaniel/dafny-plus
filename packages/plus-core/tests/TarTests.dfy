module PlusTarTests {
  import Plus.Tar
  import Plus.Text
  import Plus.Utf8
  import opened Std.BoundedInts
  import opened Std.Wrappers

  method {:test} ReadsWhatItWrites() {
    var long := Text.Repeat('é', 200);
    var entries := [
      Tar.Folder("notes", 1), Tar.File("notes/a.txt", Utf8.Encode("one\n"), 1767177900), Tar.File("run", [], 0, true), Tar.Link("newest", "notes/a.txt", 7),
      Tar.File("notes/" + long, Utf8.Encode(Text.Repeat('x', 512)), 1), Tar.Link(long + "2", "../" + long)];
    var bytes := Tar.Write(entries);
    expect |bytes| % 512 == 0 && Tar.Read(bytes) == Success(entries);
    expect Tar.Read(Tar.Write([])) == Success([]);
  }

  method {:test} KeepsNamesInside() {
    var cases := [("a/b", true), ("../a", false), ("a/../../b", false), ("/etc/passwd", false), ("a//b", false), ("C:/a", false), ("a\\..\\b", false), ("a\nb", false), ("..a/b..", true), ("a/", false), (".", false)];
    for i := 0 to |cases| { expect Tar.IsSafe(cases[i].0) == cases[i].1, cases[i].0; }
    expect Tar.Normal("./a//b/") == Some("a/b") && Tar.Normal("./") == Some("") && Tar.Normal("a/../b") == None && Tar.Normal("/a") == None;
    expect Tar.Read(Tar.Write([Tar.File("../up", [])])).Failure?;
  }

  // A name in other letters could become that of another file, and a file with holes is only a list of its pieces.
  method {:test} RefusesWhatItCannotName() {
    var latin := Tar.Header(['a' as uint8, 0xe9], 420, 0, 0, Tar.FileKind, []);
    expect Tar.Read(latin + Tar.Zeros(1024)) == Failure("a name in the archive is not UTF-8: a\U{FFFD}");
    var records := Utf8.Encode("22 GNU.sparse.major=1\n");
    var sparse := Tar.Header(['x' as uint8], 420, |records|, 0, Tar.MoreKind, []) + records + Tar.Zeros(512 - |records|) + Tar.Header(['a' as uint8], 420, 0, 0, Tar.FileKind, []);
    expect Tar.Read(sparse + Tar.Zeros(1024)) == Failure("the archive has a file with holes, which is not read here");
    // A long name is cut in the header, and there it does not matter where.
    var long := Text.Repeat('é', 200);
    var name := Record("path", Utf8.Encode(long));
    expect |name| <= 512;
    var both := Tar.Header(['x' as uint8], 420, |name|, 0, Tar.MoreKind, []) + name + Tar.Zeros(512 - |name|) + Tar.Header(Utf8.Encode(long)[..99], 420, 0, 0, Tar.FileKind, []);
    expect Tar.Read(both + Tar.Zeros(1024)) == Success([Tar.File(long, [])]);
  }

  function Record(key: string, value: seq<uint8>): seq<uint8> { Tar.Record(key, value) }

  method {:test} SaysWhatIsWrong() {
    var bytes := Tar.Write([Tar.File("a", Utf8.Encode("one"))]);
    expect |bytes| > 600;
    expect Tar.Read(bytes[..600]) == Failure(Tar.Short);
    expect Tar.Read(Utf8.Encode(Text.Repeat('x', 600))) == Failure(Tar.NoTar);
    // Without the zeros at the end, something can be missing.
    expect Tar.Read(bytes[..1024]) == Failure(Tar.Short) && Tar.Read([]) == Failure(Tar.NoTar);
    // Another letter, and the sum says so.
    expect Tar.Read(['b' as uint8] + bytes[1..]) == Failure(Tar.NoTar);
  }
}
