// What README.md shows.
module PlusZstdReadme {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Archive
  import Plus.Compress
  import Plus.Files
  import Plus.Text
  import Plus.Zstd

  method Both(bytes: seq<uint8>) returns (r: Result<seq<uint8>, Zstd.Error>) {
    var packed := Zstd.Compress(bytes);                            // the content of a .zst file
    var back :- Zstd.Decompress(packed, 10_000_000);               // never more than this, whatever `packed` says
    return Success(back);
  }

  // The files of an archive that end with .txt.
  method Texts(path: string, folder: string) returns (r: Result<nat, string>)
    decreases *
  {
    var file := Zstd.Open(path);                                   // "words.tar.zst", of any size: it is read in pieces
    if file.Failure? { return Failure(Files.Describe(file.error)); }
    var wanted := (name: string) => if Archive.EndsWith(name, ".txt") then Some(Text.Replace(name, "/", "-")) else None;
    var written := Archive.ExtractSome(file.value, folder, wanted, limit := 2_000_000_000);
    var _ := file.value.Close();
    return if written.Success? then Success(|written.value|) else Failure(written.error);
  }

  method {:test} IsAsShown()
    decreases *
  {
    var back := Both([1, 2, 3]);
    expect back == Success([1, 2, 3]);
    var folder := Files.MakeTemporary();
    expect folder.Success?;
    var tar := Archive.Pack([Archive.File("a/one.txt", "one"), Archive.File("two.md", "two")], Archive.PlainTar);
    expect tar.Success?;
    var packed := Zstd.Compress(tar.value, Compress.Smallest);
    var path := folder.value + "/words.tar.zst";
    var made := Files.WriteBytes(path, packed);
    expect made.Success?;
    var count := Texts(path, folder.value + "/out");
    expect count == Success(1), if count.Failure? then count.error else "another number";
    var text := Files.ReadText(folder.value + "/out/a-one.txt");
    expect text == Success("one");
    var _ := Files.DeleteFolder(folder.value);
  }
}
