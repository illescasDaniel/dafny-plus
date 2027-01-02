// Files and archives in parts: any place of a file, and what is unpacked while it is read.
module PlusSysPartsTests {
  import Plus.Archive
  import Plus.Clock
  import Plus.Compress
  import Plus.Files
  import Plus.Format
  import Plus.Parallel
  import Plus.Path
  import Plus.Process
  import Plus.Shared
  import Plus.Tar
  import Plus.Text
  import Plus.Utf8
  import opened Std.BoundedInts
  import opened Std.Wrappers

  method Folder() returns (dir: string) {
    var made := Files.MakeTemporary();
    expect made.Success?;
    return made.value;
  }

  class Look extends Parallel.Task<bool> {
    const file: Files.PartReader
    const from: nat
    constructor (file: Files.PartReader, from: nat) { this.file, this.from := file, from; }
    method Do() returns (r: bool)
      decreases *
    {
      for i := 0 to 200 {
        var bytes := file.ReadAt(from + i, 100);
        if bytes.Failure? || |bytes.value| != 100 { return false; }
        for k := 0 to 100 { if bytes.value[k] as nat != (from + i + k) % 251 { return false; } }
      }
      return true;
    }
  }

  method {:test} AnyPlaceOfAFile()
    decreases *
  {
    var dir := Folder();
    var path := Path.Join(dir, "numbers");
    var all: seq<uint8> := seq(300_000, i => (i % 251) as uint8);
    expect |all| == 300_000;
    var _ := Files.WriteBytes(path, all);
    var opened_ := Files.OpenParts(path);
    expect opened_.Success?;
    var file := opened_.value;
    var length := Files.LengthOf(file);
    var end := file.ReadAt(299_990, 100);
    var first := file.ReadAt(0, 2);
    var whole := file.ReadAt(0, 0x1_0000_0000_0000_0000);
    var none := file.ReadAt(300_000, 1);
    var far := file.ReadAt(0x1_0000_0000_0000_0000, 1);
    var nothing := file.ReadAt(5, 0);
    expect length == 300_000 && end == Success(all[299_990..]) && first == Success([0, 1]) && whole == Success(all);
    expect none == Success([]) && far == Success([]) && nothing == Success([]);
    // Eight threads share it.
    var tasks: seq<Parallel.Task<bool>> := [];
    for i := 0 to 8 { var look := new Look(file, 30_000 * i); tasks := tasks + [look]; }
    var found := Parallel.Run(tasks, 8);
    expect found == seq(8, _ => true);
    var closed := file.Close();
    var again := file.Close();
    var late := file.ReadAt(0, 1);
    length := Files.LengthOf(file);
    expect closed.Success? && again.Success? && late == Failure(Files.Closed(path)) && length == 0;
    var wrong := Files.OpenParts(dir);
    expect wrong.Failure? && wrong.error == Files.IsADirectory(dir);
    wrong := Files.OpenParts(Path.Join(dir, "none"));
    expect wrong.Failure? && wrong.error == Files.NotFound(Path.Join(dir, "none"));
    wrong := Files.OpenParts("/dev/stdin/x");
    expect wrong.Failure?;
    var _ := Files.DeleteFolder(dir);
  }

  // Eight lines, packed by zlib in two pieces that stand alone, as dictzip does it: each ends with an empty block, and none with the last block of a stream.
  const Pieces: seq<seq<uint8>> := [
    [202, 201, 204, 75, 85, 48, 80, 200, 79, 83, 40, 201, 72, 85, 40, 73, 173, 40, 225, 202, 1, 9, 25, 98, 10, 25, 97, 10, 25, 99, 10, 153, 96, 10, 1, 0, 0, 0, 255, 255],
    [50, 85, 200, 79, 83, 40, 201, 72, 85, 40, 73, 173, 40, 225, 202, 201, 204, 75, 85, 48, 195, 20, 50, 71, 17, 2, 0, 0, 0, 255, 255]]

  method {:test} PiecesOfAStream() {
    var lines := "";
    for i := 0 to 8 { lines := lines + "line " + [(('0' as nat) + i) as char] + " of the text\n"; }
    var all := Utf8.Encode(lines);
    expect |all| == 152;
    var one := Compress.Inflate(Pieces[0], 100);
    var two := Compress.Inflate(Pieces[1], 100);
    expect one == Success(all[..100]) && two == Success(all[100..]), one;
    // Both together are one piece as well.
    var both := Compress.Inflate(Pieces[0] + Pieces[1], 152);
    expect both == Success(all);
    both := Compress.Inflate(Pieces[0] + Pieces[1], 151);
    expect both == Failure(Compress.TooLarge(151));
    // Cut in the middle, it is what could be read until there, and never anything else.
    for k := 0 to 40 {
      var part := Compress.Inflate(Pieces[0][..k], 100);
      expect part.Success? && part.value <= all[..100] && (k > 35 ==> |part.value| > 0), k;
    }
    var nothing := Compress.Inflate([], 0);
    expect nothing == Success([]);
    var wrong := Compress.Inflate([0xff, 0xff, 0xff], 100);
    expect wrong.Failure? && wrong.error.NotValid?;
    // A whole stream, which has its end: what is in a .gz file between the ten bytes of its head and the eight of its sums.
    var gz := Compress.Compress(all, Compress.Gzip);
    expect |gz| > 18;
    var whole := Compress.Inflate(gz[10..|gz| - 8], 1000);
    expect whole == Success(all);
    whole := Compress.Inflate(gz[10..|gz| - 8], 10);
    expect whole == Failure(Compress.TooLarge(10));
  }

  method All(path: string, format: Compress.Format, most: nat) returns (r: Result<seq<uint8>, Files.Error>)
    requires most > 0
    decreases *
  {
    var file :- Compress.Open(path, format);
    var all: seq<uint8> := [];
    while true
      decreases *
    {
      var bytes := file.Read(most);
      if bytes.Failure? { var _ := file.Close(); return Failure(bytes.error); }
      if bytes.value == [] { break; }
      expect |bytes.value| <= most;
      all := all + bytes.value;
    }
    var _ := file.Close();
    return Success(all);
  }

  method {:test} UnpackedWhileItIsRead()
    decreases *
  {
    var dir := Folder();
    var path := Path.Join(dir, "packed");
    var all: seq<uint8> := seq(200_000, i => (i * i % 65521 * i % 64) as uint8);
    var formats := [Compress.Gzip, Compress.Zlib, Compress.Brotli];
    for i := 0 to 3 {
      var packed := Compress.Compress(all, formats[i]);
      expect |packed| > 1000;
      var _ := Files.WriteBytes(path, packed);
      var back := All(path, formats[i], 7_000);
      expect back == Success(all), ("not the same", i, if back.Failure? then Some(back.error) else None);
      // What ends too early is never taken for the whole.
      var cuts := [1, 3, 4, 9, 500, |packed| / 2];
      for k := 0 to |cuts| {
        expect cuts[k] <= |packed|;
        var _ := Files.WriteBytes(path, packed[..|packed| - cuts[k]]);
        back := All(path, formats[i], 70_000);
        expect back.Failure? && back.error.Other?, ("cut", i, k);
      }
      var _ := Files.WriteText(path, "this is not packed at all");
      back := All(path, formats[i], 100);
      expect back.Failure? && back.error.Other?;
    }
    var none := Compress.Open(Path.Join(dir, "none"));
    expect none.Failure? && none.error.NotFound?;
    var _ := Files.DeleteFolder(dir);
  }

  class Write extends Parallel.Task<bool> {
    const path: string
    const byte: uint8
    constructor (path: string, byte: uint8) { this.path, this.byte := path, byte; }
    method Do() returns (r: bool)
      decreases *
    {
      for i := 0 to 20 {
        var saved := Files.Replace(path, seq(100_000 + byte as nat, _ => byte));
        var now := Files.ReadBytes(path);
        if saved.Failure? || now.Failure? || !IsOfOne(now.value) { return false; }
      }
      return true;
    }
  }

  // The file of one of them, and all of it.
  predicate IsOfOne(bytes: seq<uint8>) { |bytes| > 100_000 && |bytes| == 100_000 + bytes[0] as nat && bytes == seq(|bytes|, _ => bytes[0]) }

  // What a failed download leaves is no archive of nothing.
  method {:test} FilesWithNothingInThem() {
    var dir := Folder();
    var path := Path.Join(dir, "a.gz");
    var _ := Files.WriteBytes(path, []);
    var formats := [Compress.Gzip, Compress.Zlib, Compress.Brotli];
    for i := 0 to 3 {
      var reader := Compress.Open(path, formats[i]);
      expect reader.Failure? && reader.error.Other?;
    }
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} MoreThanMemoryHas() {
    var dir := Folder();
    var path := Path.Join(dir, "large");
    var made := Process.Run("truncate", ["-s", "3G", path], Process.Defaults);     // it takes no place on the disk
    if made.Success? && made.value.Succeeded() {
      var file :- expect Files.OpenParts(path);
      var all := file.ReadAt(0, 0x1_0000_0000);
      var end := file.ReadAt(0xBFFF_FFFE, 0x1_0000_0000);
      var _ := file.Close();
      expect all.Failure? && all.error.Other? && end == Success([0, 0]);
    }
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} FoldersForOneUser() {
    var dir := Folder();
    var folder := Path.Join(dir, "a/b");
    var made := Files.CreatePrivate(folder);
    var again := Files.CreatePrivate(folder);
    expect made.Success? && again.Success?;
    var said := Process.Run("stat", ["-c", "%a", Path.Join(dir, "a"), folder], Process.Defaults);   // of GNU
    if said.Success? && said.value.Succeeded() {
      expect said.value.StdoutText() == Success("700\n700\n");
    }
    var file := Path.Join(dir, "c");
    var _ := Files.WriteText(file, "");
    var onFile := Files.CreatePrivate(Path.Join(file, "d"));
    expect onFile.Failure?;
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} ReplacedAsAWhole()
    decreases *
  {
    var dir := Folder();
    var path := Path.Join(dir, "a");
    var first := Files.Replace(path, [1, 2]);
    var one := Files.ReadBytes(path);
    var second := Files.Replace(path, []);
    var two := Files.ReadBytes(path);
    expect first.Success? && one == Success([1, 2]) && second.Success? && two == Success([]);
    var again := Files.WriteNew(path, [3]);
    expect again == Failure(Files.AlreadyExists(path));
    var missing := Path.Join(dir, "no/such");
    var nowhere := Files.Replace(missing, [1]);
    expect nowhere == Failure(Files.NotFound(missing));
    var folder := Path.Join(dir, "b");
    var _ := Files.CreateDirectory(folder);
    var onFolder := Files.Replace(folder, [1]);
    expect onFolder == Failure(Files.IsADirectory(folder));
    var tasks: seq<Parallel.Task<bool>> := [];
    for i := 1 to 9 { var write := new Write(path, i as uint8); tasks := tasks + [write]; }
    var done := Parallel.Run(tasks, 8);
    expect done == seq(8, _ => true);
    var left := Files.List(dir);
    expect left == Success(["a", "b"]);
    // Only this user can read it; a shell knows how to say that, except on Windows.
    var shell := Process.Run("sh", ["-c", "stat -c %a \"$1\" 2>/dev/null || stat -f %Lp \"$1\"", "sh", path], Process.Defaults);
    if Path.IsAbsolute(dir) && dir[0] == '/' { expect shell.Success? && shell.value.stdout == Utf8.Encode("600\n"); }
    var _ := Files.DeleteFolder(dir);
  }

  // ---------------------------------------------------------------- single files of an archive

  method Some_(tar: seq<uint8>, dir: string, isPacked: bool, wanted: string -> Option<string>, limit: nat := Archive.UsualLimit, mostOfFile: nat := Archive.UsualLimit)
    returns (r: Result<seq<Archive.Written>, string>)
    decreases *
  {
    var path := Path.Join(dir, "a.tar");
    var bytes := tar;
    if isPacked { bytes := Compress.Compress(tar, Compress.Gzip); }
    var _ := Files.WriteBytes(path, bytes);
    var reader: Result<Files.ByteReader, Files.Error>;
    if isPacked { reader := Compress.Open(path); } else { reader := Files.OpenBytes(path); }
    expect reader.Success?;
    r := Archive.ExtractSome(reader.value, Path.Join(dir, "out"), wanted, limit, mostOfFile);
    var _ := reader.value.Close();
  }

  method {:test} OnlyTheFilesThatAreWanted()
    decreases *
  {
    var large: seq<uint8> := seq(200_000, i => (i * i % 65521 * i % 251) as uint8);
    var long := "d/" + Text.Repeat('n', 150);      // a name that has an entry of its own in front
    var tar := Tar.Write([Tar.Folder("d"), Tar.File(long, [1, 2, 3], 1_000_000_000, true), Tar.File("other", large), Tar.File("large", large), Tar.File("empty", [])]);
    var names := map[long := "in/long", "large" := "large", "empty" := "empty", "d" := "folder", "missing" := "missing"];
    var wanted := (name: string) => if name in names then Some(names[name]) else None;
    for i := 0 to 2 {
      var dir := Folder();
      var done := Some_(tar, dir, i == 1, wanted);
      expect done == Success([Archive.Written(long, "in/long", 3), Archive.Written("large", "large", 200_000), Archive.Written("empty", "empty", 0)]);
      var out := Path.Join(dir, "out");
      var found := Files.Below(out);
      expect found == Success(["empty", "in/long", "large"]);
      var a := Files.ReadBytes(Path.Join(out, "large"));
      var b := Files.ReadBytes(Path.Join(out, "in/long"));
      var c := Files.About(Path.Join(out, "in/long"));
      expect a == Success(large) && b == Success([1, 2, 3]) && c.Success? && c.value.modified == 1_000_000_000_000;
      // Once more: what is there is replaced. All bytes count, to the last one, and one less is too few.
      var exact := Some_(tar, dir, i == 1, wanted, |tar|, 200_000);
      expect exact == done;
      var _ := Files.DeleteFolder(out);
      var fewer := Some_(tar, dir, i == 1, wanted, |tar|, 199_999);
      expect fewer.Failure?;
      var less := Some_(tar, dir, i == 1, wanted, |tar| - 1);
      expect less == Failure(Tar.TooMuch);
      var _ := Files.DeleteFolder(dir);
    }
  }

  method {:test} NothingIsLeftOfAWrongArchive()
    decreases *
  {
    var all := (name: string) => Some(name);
    var first := Tar.File("a", [1, 2, 3]);
    var good := Tar.Write([first, Tar.File("b", seq(1000, _ => 7))]);
    expect |good| == 7 * 512;
    var wrong: seq<seq<uint8>> := [
      Tar.Write([first, Tar.Link("l", "a")]), Tar.Write([first, first]), Tar.Write([first, Tar.File("../b", [])]), Tar.Write([first, Tar.File("/b", [])]), Tar.Write([first, Tar.File("c\\d", [])]),
      good[..1536], good[..1024 + 700], good[..|good| - 1024], good[1024 + 3 := 65]];
    for i := 0 to |wrong| {
      var dir := Folder();
      var done := Some_(wrong[i], dir, false, all);
      expect done.Failure?, Format.Nat(i);
      var left := Files.Below(Path.Join(dir, "out"));
      expect left.Failure? || left.value == [], Format.Nat(i);
      // Also when nobody wants that file, but for the same name twice, which then is nowhere.
      var none := Some_(wrong[i], dir, true, name => if name == "a" && i != 1 then Some("x") else None);
      expect none.Failure? || i == 1, Format.Nat(i);
      var _ := Files.DeleteFolder(dir);
    }
    var dir := Folder();
    var notTar := Some_(Utf8.Encode("not found"), dir, false, all);
    expect notTar == Failure(Tar.NoTar);
    var outside := Some_(good, dir, false, name => Some("../" + name));
    expect outside.Failure?;
    // A .gz that is damaged behind the end of the archive in it.
    var gz := Compress.Compress(good, Compress.Gzip);
    var path := Path.Join(dir, "cut.gz");
    expect |gz| > 8;
    var _ := Files.WriteBytes(path, gz[|gz| - 6 := gz[|gz| - 6] / 2 + 100]);
    var reader := Compress.Open(path);
    expect reader.Success?;
    var cut := Archive.ExtractSome(reader.value, Path.Join(dir, "out"), all);
    expect cut.Failure?;
    var _ := reader.value.Close();
    var left := Files.Below(Path.Join(dir, "out"));
    expect left.Failure? || left.value == [];
    var _ := Files.DeleteFolder(dir);
  }

  // ---------------------------------------------------------------- programs

  class Waiting extends Parallel.Task<Result<Process.Output, Process.Error>> {
    const work: Process.Work
    constructor (work: Process.Work) { this.work := work; }
    method Do() returns (r: Result<Process.Output, Process.Error>)
      decreases *
    { r := work.Wait(); }
  }

  method {:test} ProgramsThatAreStopped()
    decreases *
  {
    var work := Process.Launch("sh", ["-c", "echo one; sleep 60; echo two"]);
    expect work.Success?;
    var waiting := new Waiting(work.value);
    var running := Parallel.Start(waiting);
    Clock.Sleep(100);
    var before := Clock.Monotonic();
    work.value.Stop();
    var r := running.Wait();
    var again := work.value.Wait();
    work.value.Stop();
    expect r == Failure(Process.Stopped) && again == r;
    var after := Clock.Monotonic();
    expect Clock.MillisecondsBetween(before, after) < 20_000;

    var short := Process.Launch("sh", ["-c", "cat; echo no >&2; exit 3"], Process.Defaults.(input := [104, 105]));
    expect short.Success?;
    var done := short.value.Wait();
    short.value.Stop();
    var same := short.value.Wait();
    expect done == Success(Process.Output(3, [104, 105], [110, 111, 10])) && same == done;
    var none := Process.Launch("no-such-program-here", []);
    expect none == Failure(Process.NotFound("no-such-program-here"));
    // What keeps the output open is no longer waited for either.
    var left := Process.Launch("sh", ["-c", "sleep 30 & echo started"]);
    expect left.Success?;
    Clock.Sleep(300);
    left.value.Stop();
    var ofLeft := left.value.Wait();
    expect ofLeft == Failure(Process.Stopped);
    var late := Process.Launch("sleep", ["60"], Process.Defaults.(timeoutMilliseconds := Some(50)));
    expect late.Success?;
    var ofLate := late.value.Wait();
    expect ofLate == Failure(Process.Timeout);
  }

  // Says that a program has to stop when it has made a file, and when that was. Until then it changes the variable all the time.
  class Stopper extends Parallel.Task<Clock.Ticks> {
    const stop: Shared.Variable<bool>
    const path: string
    constructor (stop: Shared.Variable<bool>, path: string) { this.stop, this.path := stop, path; }
    method Do() returns (r: Clock.Ticks)
      decreases *
    {
      for i := 0 to 6_000 {
        var isThere := Files.Exists(path);
        if isThere { break; }
        for k := 0 to 1_000 { Shared.Write(stop, false); }
        Clock.Sleep(5);
      }
      r := Clock.Monotonic();
      Shared.Write(stop, true);
    }
  }

  class Late extends Parallel.Task<()> {
    const stop: Shared.Variable<bool>
    const milliseconds: nat
    constructor (stop: Shared.Variable<bool>, milliseconds: nat) { this.stop, this.milliseconds := stop, milliseconds; }
    method Do() returns (r: ())
      decreases *
    { Clock.Sleep(milliseconds); Shared.Write(stop, true); r := (); }
  }

  method {:test} ProgramsThatRunUntil()
    decreases *
  {
    var dir := Folder();
    var least := 60_000;
    for i := 0 to 5 {
      var path := Path.Join(dir, "t" + Format.Int(i));
      var stop := Shared.NewVariable(false);
      var stopper := new Stopper(stop, path);
      var running := Parallel.Start(stopper);
      // One that it started writes until it is ended as well.
      var r := Process.RunUntil("sh", ["-c", "while :; do echo x >> \"$1\"; sleep 0.02; done & sleep 60", "sh", path], Process.Defaults, stop);
      var after := Clock.Monotonic();
      expect r == Failure(Process.Stopped);
      var before := running.Wait();
      var took := Clock.MillisecondsBetween(before, after);
      if took < least { least := took; }
      Clock.Sleep(50);
      var written := Files.ReadBytes(path);
      Clock.Sleep(200);
      var later := Files.ReadBytes(path);
      expect written.Success? && later == written;
    }
    expect least < 1_000, least;

    var never := Path.Join(dir, "never");
    var already := Shared.NewVariable(true);
    var ofAlready := Process.RunUntil("touch", [never], Process.Defaults, already);
    var isThere := Files.Exists(never);
    expect ofAlready == Failure(Process.Stopped) && !isThere;
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} ProgramsThatEndBefore()
    decreases *
  {
    var no := Shared.NewVariable(false);
    var all := Process.RunUntil("sh", ["-c", "cat; echo no >&2; exit 3"], Process.Defaults.(input := [104, 105]), no);
    expect all == Success(Process.Output(3, [104, 105], [110, 111, 10]));
    var late := Process.RunUntil("sleep", ["60"], Process.Defaults.(timeoutMilliseconds := Some(50)), no);
    expect late == Failure(Process.Timeout);
    var endless := Process.RunUntil("yes", [], Process.Defaults.(mostOutput := Some(1_000_000)), no);
    expect endless == Failure(Process.TooMuchOutput(1_000_000));
    var none := Process.RunUntil("no-such-program-here", [], Process.Defaults, no);
    expect none == Failure(Process.NotFound("no-such-program-here"));
    // At about the same time: all of it, or Stopped.
    for i := 0 to 20 {
      var stop := Shared.NewVariable(false);
      var task := new Late(stop, i);
      var running := Parallel.Start(task);
      var r := Process.RunUntil("echo", ["done"], Process.Defaults, stop);
      expect r == Failure(Process.Stopped) || r == Success(Process.Output(0, Utf8.Encode("done\n"), []));
      var _ := running.Wait();
    }
  }

  method {:test} ProgramsThatAreWaitedForNotForever()
    decreases *
  {
    var dir := Folder();
    var path := Path.Join(dir, "go");
    var work := Process.Launch("sh", ["-c", "until [ -e \"$1\" ]; do sleep 0.01; done; echo done", "sh", path]);
    expect work.Success?;
    var waiting := new Waiting(work.value);
    var other := Parallel.Start(waiting);
    var early := work.value.WaitFor(50);
    var now := work.value.WaitFor(0);
    expect early == None && now == None;
    var _ := Files.WriteBytes(path, []);
    var before := Clock.Monotonic();
    var r := work.value.WaitFor(60_000);
    var after := Clock.Monotonic();
    expect r == Some(Success(Process.Output(0, Utf8.Encode("done\n"), []))), r;
    expect Clock.MillisecondsBetween(before, after) < 20_000;
    var again := work.value.WaitFor(0);
    var all := work.value.Wait();
    var ofOther := other.Wait();
    expect again == r && Some(all) == r && ofOther == all;

    var long := Process.Launch("sleep", ["60"]);
    expect long.Success?;
    var ofLong := long.value.WaitFor(20);
    long.value.Stop();
    var stopped := long.value.Wait();
    var same := long.value.WaitFor(1_000_000_000_000);
    expect ofLong == None && stopped == Failure(Process.Stopped) && same == Some(stopped);
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} ProgramsThatWriteTooMuch() {
    var some := Process.Defaults.(mostOutput := Some(6));
    var exact := Process.Run("sh", ["-c", "printf abc; printf def >&2"], some);
    expect exact == Success(Process.Output(0, [97, 98, 99], [100, 101, 102]));
    var more := Process.Run("sh", ["-c", "printf abc; printf defg >&2"], some);
    expect more == Failure(Process.TooMuchOutput(6));
    var endless := Process.Run("yes", [], Process.Defaults.(mostOutput := Some(1_000_000)));
    expect endless == Failure(Process.TooMuchOutput(1_000_000));
    var nothing := Process.Run("true", [], Process.Defaults.(mostOutput := Some(0)));
    expect nothing == Success(Process.Output(0, [], []));
  }

  method {:test} VariablesThatAreLeftOut() {
    var show := ["-c", "echo ${HOME-none} ${B-none}"];
    var all := Process.Run("sh", show, Process.Defaults.(environment := map["HOME" := "h", "B" := "b"]));
    var fewer := Process.Run("sh", show, Process.Defaults.(without := ["HOME", "NO_SUCH_VARIABLE", ""]));
    var both := Process.Run("sh", show, Process.Defaults.(without := ["HOME"], environment := map["HOME" := "h"]));
    expect all.Success? && all.value.stdout == Utf8.Encode("h b\n");
    expect fewer.Success? && fewer.value.stdout == Utf8.Encode("none none\n");
    expect both.Success? && both.value.stdout == Utf8.Encode("h none\n");
  }
}
