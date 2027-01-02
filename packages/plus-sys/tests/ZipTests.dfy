// Run with `lem test`. The zip of Plus.Archive that is written piece by piece.
module ZipTests {
  import Plus.Archive
  import Plus.Files
  import Plus.Process
  import Plus.Tar
  import Std.Strings
  import Plus.Utf8
  import opened Std.BoundedInts
  import opened Std.Wrappers

  method Scratch() returns (dir: string) {
    var made := Files.MakeTemporary();
    expect made.Success?, made;
    return made.value;
  }

  method Zip(path: string) returns (zip: Archive.ZipWriter) {
    var made := Archive.CreateZip(path);
    expect made.Success?, made;
    return made.value;
  }

  method Entry(zip: Archive.ZipWriter, name: string, compressed: bool := true) returns (writer: Files.Writer) {
    var made := Archive.AddEntry(zip, name, Some(1_700_000_000_000), compressed);
    expect made.Success?, made;
    return made.value;
  }

  // What Python says of each entry: name, method (0 stored, 8 deflate) and size. Nothing is checked where there is no Python.
  method Python(path: string, expected: string) {
    var script := "import sys,zipfile\nz=zipfile.ZipFile(sys.argv[1])\nassert z.testzip() is None\nfor i in z.infolist(): sys.stdout.buffer.write(f'{i.filename} {i.compress_type} {i.file_size}\\n'.encode())";
    var run := Process.Run("python3", ["-I", "-c", script, path], Process.Defaults);
    if run.Success? {
      expect run.value.exitCode == 0, Utf8.DecodeAll(run.value.stderr);
      expect Utf8.DecodeAll(run.value.stdout) == expected, Utf8.DecodeAll(run.value.stdout);
    }
  }

  method {:test} PieceByPiece() decreases * {
    var dir := Scratch();
    var path := dir + "/z.zip";
    var bytes: seq<uint8> := seq(200_000, i => (i % 7) as uint8);
    var _ := Files.WriteBytes(dir + "/source", bytes);

    var zip := Zip(path);
    var one := Entry(zip, "sub/é 🎉.bin", false);
    var source := Files.OpenBytes(dir + "/source");
    expect source.Success?;
    while true
      decreases *
    {
      var n := Files.Pump(source.value, one, 65536);
      expect n.Success?, n;
      if n.value == 0 { break; }
    }
    var closed := one.Close();
    var _ := source.value.Close();
    expect closed == Success(()), closed;
    var two := Entry(zip, "text.txt");
    var wrote := two.Write("héllo");
    wrote := two.WriteBytes(bytes);
    // The next one ends this one, which nothing can be written to then.
    var three := Entry(zip, "empty");
    wrote := two.Write("late");
    expect wrote == Failure(Files.Closed(path)), wrote;
    var done := zip.Close();
    var again := zip.Close();
    expect done == Success(()) && again == Success(()), done;
    var late := Archive.AddEntry(zip, "late");
    expect late == Failure(Files.Closed(path)), late;
    wrote := three.Write("late");
    expect wrote.Failure?;
    zip.Discard();   // nothing happens
    var there := Files.Exists(path);
    expect there;

    var packed := Files.ReadBytes(path);
    expect packed.Success? && |packed.value| < 2 * |bytes|;
    var entries := Archive.Unpack(packed.value);
    expect entries.Success?, entries;
    expect |entries.value| == 3;
    var first, second, third := entries.value[0], entries.value[1], entries.value[2];
    expect first.File? && first.name == "sub/é 🎉.bin" && first.bytes == bytes && first.modified == 1_700_000_000;
    expect second.File? && second.name == "text.txt" && second.bytes == Utf8.Encode("héllo") + bytes;
    expect third.File? && third.name == "empty" && third.bytes == [];
    Python(path, "sub/é 🎉.bin 0 200000\ntext.txt 8 200006\nempty 0 0\n");
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} WhatIsNotMade() {
    var dir := Scratch();
    var path := dir + "/z.zip";
    var _ := Files.WriteText(path, "mine");
    var made := Archive.CreateZip(path);
    expect made == Failure(Files.AlreadyExists(path)), made;
    var text := Files.ReadText(path);
    expect text == Success("mine");
    made := Archive.CreateZip(dir + "/missing/z.zip");
    expect made == Failure(Files.NotFound(dir + "/missing/z.zip")), made;

    var zip := Zip(dir + "/given up.zip");
    var unsafe_ := ["", "..", "../a", "a/../../b", "/a", "a/", "a\\b", "C:a", "a\nb"];
    for i := 0 to |unsafe_| {
      var entry := Archive.AddEntry(zip, unsafe_[i]);
      expect entry == Failure(Files.InvalidPath(unsafe_[i])), unsafe_[i];
    }
    var writer := Entry(zip, "a");
    var wrote := writer.Write("text");
    zip.Discard();
    var there := Files.Exists(dir + "/given up.zip");
    expect !there;
    var done := zip.Close();
    expect done == Failure(Files.Closed(dir + "/given up.zip")), done;
    wrote := writer.Write("more");
    expect wrote.Failure?, wrote;

    // A time that zip cannot have, and one with an entry that was never closed.
    var aged := Zip(dir + "/old.zip");
    var early := Archive.AddEntry(aged, "early", Some(0));
    var later := Archive.AddEntry(aged, "later", Some(1_000_000_000_000_000_000_000));
    expect early.Success? && later.Success?, later;
    wrote := later.value.Write("x");
    done := aged.Close();
    expect done == Success(()), done;
    Python(dir + "/old.zip", "early 0 0\nlater 8 1\n");
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} MoreThan65535Files() {
    var dir := Scratch();
    var zip := Zip(dir + "/many.zip");
    for i := 0 to 70_000 {
      var entry := Archive.AddEntry(zip, "n/" + Strings.OfNat(i), compressed := false);
      expect entry.Success?, entry;
    }
    var done := zip.Close();
    expect done == Success(()), done;
    var script := "import sys,zipfile\nprint(len(zipfile.ZipFile(sys.argv[1]).infolist()), end='')";
    var run := Process.Run("python3", ["-I", "-c", script, dir + "/many.zip"], Process.Defaults);
    expect run.Success? ==> Utf8.DecodeAll(run.value.stdout) == "70000", run;
    var _ := Files.DeleteFolder(dir);
  }
}
