module PlusZstdTests {
  import Plus.Archive
  import Plus.Compress
  import Plus.Files
  import Plus.Format
  import Plus.Path
  import Plus.Tar
  import Plus.Utf8
  import Plus.Zstd
  import opened Std.BoundedInts
  import opened Std.Wrappers

  function Mixed(n: nat): seq<uint8> { seq(n, i => (i * i % 65521 * i % 97) as uint8) }

  method {:test} UnpacksWhatItPacks() {
    var texts := [[], [7], Mixed(200_000), seq(1_000_000, _ => 0)];
    for i := 0 to |texts| {
      var efforts := [Compress.Fast, Compress.Balanced, Compress.Smallest];
      for k := 0 to 3 {
        var packed := Zstd.Compress(texts[i], efforts[k]);
        var back := Zstd.Decompress(packed, |texts[i]|);
        expect back == Success(texts[i]), Format.Nat(i);
        if |texts[i]| > 0 {
          var less := Zstd.Decompress(packed, |texts[i]| - 1);
          expect less == Failure(Compress.TooLarge(|texts[i]| - 1));
        }
        var twice := Zstd.Decompress(packed + packed, 2 * |texts[i]|);
        expect twice == Success(texts[i] + texts[i]);
      }
    }
  }

  // As the program `zstd` wrote it: printf 'hello zstd\n' | zstd --check
  const Hello: seq<uint8> := [0x28, 0xb5, 0x2f, 0xfd, 0x04, 0x58, 0x59, 0x00, 0x00, 0x68, 0x65, 0x6c, 0x6c, 0x6f, 0x20, 0x7a, 0x73, 0x74, 0x64, 0x0a, 0x6c, 0x57, 0xf9, 0x51]

  method {:test} SeesDamage() {
    var hello := Zstd.Decompress(Hello, 100);
    expect hello == Success(Utf8.Encode("hello zstd\n"));
    var noSum := Zstd.Decompress(Hello[..|Hello| - 4][4 := 0], 100);      // as with --no-check
    expect noSum == hello;
    for i := 0 to |Hello| {
      var cut := Zstd.Decompress(Hello[..i], 100);
      expect cut.Failure? && cut.error.NotValid?, Format.Nat(i);
    }
    var changed := Zstd.Decompress(Hello[|Hello| - 8 := Hello[|Hello| - 8] / 2], 100);
    expect changed.Failure? && changed.error.NotValid?;
    var more := Zstd.Decompress(Hello + [1, 2, 3, 4, 5], 100);
    expect more.Failure? && more.error.NotValid?;
    var gzip := Compress.Compress([1, 2, 3], Compress.Gzip);
    var wrong := Zstd.Decompress(gzip, 100);
    expect wrong.Failure? && wrong.error.NotValid?;
  }

  method {:test} BoundsTheWindow() {
    expect Zstd.WindowLog(0) == 10 && Zstd.WindowLog(1024) == 10 && Zstd.WindowLog(2047) == 10 && Zstd.WindowLog(Zstd.UsualWindow) == 27 && Zstd.WindowLog(0x1_0000_0000_0000) == 31;
    var packed := Zstd.Compress(Mixed(3_000_000));       // it is packed with a window of 2 MiB
    var small := Zstd.Decompress(packed, 3_000_000, 0x10_0000);
    expect small.Failure? && small.error.NotValid?;
    var enough := Zstd.Decompress(packed, 3_000_000, 0x20_0000);
    expect enough.Success?;
  }

  method {:test} ReadsArchivesInPieces()
    decreases *
  {
    var made := Files.MakeTemporary();
    expect made.Success?;
    var dir := made.value;
    var path := Path.Join(dir, "a.tar.zst");
    var large := Mixed(700_000);
    var packed := Zstd.Compress(Tar.Write([Tar.File("other", [1]), Tar.File("large", large)]));
    var _ := Files.WriteBytes(path, packed);
    for i := 0 to 2 {
      var reader := Zstd.Open(path);
      expect reader.Success?;
      var done := Archive.ExtractSome(reader.value, dir, name => if name == "large" then Some("words") else None);
      var _ := reader.value.Close();
      if i == 0 {
        expect done == Success([Archive.Written("large", "words", 700_000)]);
        var words := Files.ReadBytes(Path.Join(dir, "words"));
        expect words == Success(large);
        expect |packed| > 10;
        var _ := Files.WriteBytes(path, packed[..|packed| - 4]);      // without its sum
      } else { expect done.Failure?; }
    }
    var _ := Files.WriteBytes(path, []);
    var empty := Zstd.Open(path);
    expect empty.Failure?;
    var none := Zstd.Open(Path.Join(dir, "none"));
    expect none.Failure? && none.error.NotFound?;
    var _ := Files.DeleteFolder(dir);
  }
}
