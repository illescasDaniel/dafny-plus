// Run with `lem test`. OpenNew, MoveNew, Copy, Pump, Size, FreeSpace, RealPath, CanWriteTo and Measure of Plus.Files.
module FilesTests {
  import Plus.Files
  import Plus.Parallel
  import Plus.Process
  import Plus.Env
  import Plus.Random
  import opened Std.BoundedInts
  import opened Std.Wrappers

  method Scratch() returns (dir: string) {
    var made := Files.MakeTemporary();
    expect made.Success?, made;
    var whole := Files.RealPath(made.value);
    expect whole.Success?, whole;
    return whole.value;
  }

  // ln -s, for what there is no method for.
  method Link(to: string, path: string) {
    var run := Process.Run("ln", ["-s", to, path], Process.Defaults);
    expect run.Success? && run.value.exitCode == 0, run;
  }

  method {:test} NewFiles() {
    var dir := Scratch();
    var path := dir + "/new é";
    var made := Files.OpenNew(path);
    expect made.Success?, made;
    var wrote := made.value.Write("héllo");
    var closed := made.value.Close();
    var text := Files.ReadText(path);
    expect wrote == Success(()) && closed == Success(()) && text == Success("héllo"), text;

    var again := Files.OpenNew(path);
    expect again == Failure(Files.AlreadyExists(path)), again;
    text := Files.ReadText(path);
    expect text == Success("héllo");
    again := Files.OpenNew(dir);
    expect again.Failure?;
    again := Files.OpenNew(dir + "/missing/x");
    expect again == Failure(Files.NotFound(dir + "/missing/x")), again;
    var platform := Env.RunsOn();
    if platform != Env.Windows {
      Link(dir + "/nowhere", dir + "/dangling");
      again := Files.OpenNew(dir + "/dangling");
      expect again == Failure(Files.AlreadyExists(dir + "/dangling")), again;
      var made := Files.Exists(dir + "/nowhere");
      expect !made;
      var others := Files.OpenNew(dir + "/for all", onlyMine := false);
      expect others.Success?;
      var _ := others.value.Close();
    }
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} MovesThatReplaceNothing() {
    var dir := Scratch();
    var a, b := dir + "/a é", dir + "/b";
    var _ := Files.WriteText(a, "one");
    var _ := Files.WriteText(b, "two");
    var moved := Files.MoveNew(a, b);
    expect moved == Failure(Files.AlreadyExists(b)), moved;
    var one := Files.ReadText(a);
    var two := Files.ReadText(b);
    expect one == Success("one") && two == Success("two");
    moved := Files.MoveNew(a, dir);
    expect moved == Failure(Files.AlreadyExists(dir)), moved;
    moved := Files.MoveNew(a, a);
    expect moved == Failure(Files.AlreadyExists(a)), moved;

    moved := Files.MoveNew(a, dir + "/c");
    var gone := Files.Exists(a);
    var text := Files.ReadText(dir + "/c");
    expect moved == Success(()) && !gone && text == Success("one"), moved;
    moved := Files.MoveNew(a, dir + "/d");
    expect moved == Failure(Files.NotFound(a)), moved;
    moved := Files.MoveNew(b, dir + "/missing/x");
    expect moved == Failure(Files.NotFound(dir + "/missing/x")), moved;
    moved := Files.MoveNew("", dir + "/x");
    expect moved.Failure?;

    var _ := Files.CreateDirectory(dir + "/folder");
    var _ := Files.CreateDirectory(dir + "/empty");
    moved := Files.MoveNew(dir + "/folder", dir + "/empty");
    expect moved == Failure(Files.AlreadyExists(dir + "/empty")), moved;
    moved := Files.MoveNew(dir + "/folder", dir + "/renamed");
    var there := Files.IsDirectory(dir + "/renamed");
    expect moved == Success(()) && there, moved;

    var platform := Env.RunsOn();
    if platform != Env.Windows {
      Link("b", dir + "/link");
      moved := Files.MoveNew(dir + "/link", dir + "/link2");
      var about := Files.About(dir + "/link2");
      expect moved == Success(()) && about.Success? && about.value.link == Some("b"), about;
    }
    if platform == Env.Linux {
      // /dev/shm is another file system than the folder for temporary files, where there is one.
      var token := Random.Uuid();
      var other := "/dev/shm/plus-sys-move-" + token;
      var possible := Files.CanWriteTo("/dev/shm");
      if possible {
        moved := Files.MoveNew(b, other);
        var left := Files.Exists(b);
        var over := Files.ReadText(other);
        expect moved == Success(()) && !left && over == Success("two"), moved;
        var _ := Files.WriteText(b, "three");
        moved := Files.MoveNew(b, other);
        over := Files.ReadText(other);
        expect moved == Failure(Files.AlreadyExists(other)) && over == Success("two"), moved;
        var _ := Files.Delete(other);
      }
    }
    var _ := Files.DeleteFolder(dir);
  }

  // Moves its own file to the one name that all of them want.
  class Mover extends Parallel.Task<bool> {
    const from: string
    const to: string
    constructor (from: string, to: string) { this.from, this.to := from, to; }
    method Do() returns (won: bool) decreases * {
      var moved := Files.MoveNew(from, to);
      expect moved.Success? || moved == Failure(Files.AlreadyExists(to)), moved;
      return moved.Success?;
    }
  }

  method {:test} OnlyOneMoveWins() decreases * {
    var dir := Scratch();
    for round := 0 to 20 {
      var to := dir + "/target";
      var _ := Files.Delete(to);
      var movers: seq<Parallel.Task<bool>> := [];
      var names := ["0", "1", "2", "3", "4", "5", "6", "7"];
      for i := 0 to 8
        invariant |movers| == i
      {
        var _ := Files.WriteText(dir + "/" + names[i], names[i]);
        var mover := new Mover(dir + "/" + names[i], to);
        movers := movers + [mover];
      }
      var results := Parallel.Run(movers);
      var winners := 0;
      for i := 0 to |results| {
        var there := Files.Exists(dir + "/" + names[i]);
        if results[i] { winners := winners + 1; }
        expect there == !results[i];
      }
      expect winners == 1, winners;
    }
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} CopiesAndPieces() decreases * {
    var dir := Scratch();
    var from, to := dir + "/from", dir + "/to";
    var bytes: seq<uint8> := seq(3_000_000, i => (i % 251) as uint8);
    var _ := Files.WriteBytes(from, bytes);

    var copied := Files.Copy(from, to);
    var back := Files.ReadBytes(to);
    expect copied == Success(()) && back == Success(bytes), copied;
    var run := Files.SetExecutable(from, true);
    var _ := Files.Copy(from, dir + "/runs");
    var about := Files.About(dir + "/runs");
    var platform := Env.RunsOn();
    expect platform != Env.Windows ==> about.Success? && about.value.isExecutable, about;
    copied := Files.Copy(from, to);
    expect copied == Failure(Files.AlreadyExists(to)), copied;
    copied := Files.Copy(dir + "/missing", dir + "/x");
    var there := Files.Exists(dir + "/x");
    expect copied == Failure(Files.NotFound(dir + "/missing")) && !there, copied;
    copied := Files.Copy(dir, dir + "/x");
    there := Files.Exists(dir + "/x");
    expect copied == Failure(Files.IsADirectory(dir)) && !there, copied;

    var source := Files.OpenBytes(from);
    var target := Files.OpenNew(dir + "/pieces");
    expect source.Success? && target.Success?;
    var start := source.value.Read(10);
    expect start == Success(bytes[..10]);
    var wrote := target.value.Write("ab");
    var total := 0;
    while true
      invariant true
      decreases *
    {
      var n := Files.Pump(source.value, target.value, 100_000);
      expect n.Success? && n.value <= 100_000, n;
      if n.value == 0 { break; }
      total := total + n.value;
    }
    wrote := target.value.Write("yz");
    var closed := target.value.Close();
    back := Files.ReadBytes(dir + "/pieces");
    expect total == |bytes| - 10, total;
    expect back == Success([97, 98] + bytes[10..] + [121, 122]);

    var none := Files.Pump(source.value, target.value);
    expect none == Failure(Files.Closed(dir + "/pieces")), none;
    var other := Files.OpenNew(dir + "/other");
    var _ := source.value.Close();
    expect other.Success?, other;
    none := Files.Pump(source.value, other.value);
    expect none == Failure(Files.Closed(from)), none;
    var _ := other.value.Close();
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} FullDisk() {
    var platform := Env.RunsOn();
    if platform == Env.Linux {
      var written := Files.WriteText("/dev/full", "x");
      expect written.Failure? && Files.IsFull(written.error), written;
      expect Files.Describe(written.error) == "/dev/full: there is no room left on the disk";
      var source := Files.OpenBytes("/dev/zero");
      var full := Files.OpenWrite("/dev/full");
      expect source.Success? && full.Success?, full;
      var n := Files.Pump(source.value, full.value);
      expect n.Failure? && Files.IsFull(n.error) && n.error.path == "/dev/full", n;
      var _ := full.value.Close();
      var _ := source.value.Close();
    }
    var missing := Files.ReadText("/no/such/file");
    expect missing.Failure? && !Files.IsFull(missing.error);
  }

  method {:test} SizeFollowsLinks() {
    var dir := Scratch();
    var _ := Files.WriteText(dir + "/f", "12345");
    var linked := Process.Run("sh", ["-c", "cd \"$1\" && ln -s f one && ln -s one two && ln -s . here && ln -s nothing broken && mkfifo pipe", "sh", dir], Process.Defaults);
    expect linked.Success? && linked.value.exitCode == 0, linked;
    var names := ["f", "one", "two"];
    for i := 0 to |names| {
      var size := Files.Size(dir + "/" + names[i]);
      expect size == Success(5), names[i];
    }
    var broken := Files.Size(dir + "/broken");
    expect broken == Failure(Files.NotFound(dir + "/broken")), broken;
    var folder := Files.Size(dir + "/here");
    expect folder == Failure(Files.IsADirectory(dir + "/here")), folder;
    var pipe := Files.Size(dir + "/pipe");
    expect pipe.Failure?, pipe;
  }

  method {:test} WhereAndHowMuchRoom() {
    var dir := Scratch();
    var free := Files.FreeSpace(dir);
    expect free.Success? && free.value > 0, free;
    var _ := Files.WriteText(dir + "/f", "x");
    free := Files.FreeSpace(dir + "/f");
    expect free.Success? && free.value > 0, free;
    free := Files.FreeSpace(dir + "/missing");
    expect free == Failure(Files.NotFound(dir + "/missing")), free;

    var can := Files.CanWriteTo(dir);
    var canFile := Files.CanWriteTo(dir + "/f");
    var canMissing := Files.CanWriteTo(dir + "/missing");
    var canEmpty := Files.CanWriteTo("");
    expect can && !canFile && !canMissing && !canEmpty;

    var whole := Files.RealPath(dir + "/./f");
    expect whole == Success(dir + "/f"), whole;
    whole := Files.RealPath(dir + "/missing/deeper/../more");
    expect whole == Success(dir + "/missing/more"), whole;
    whole := Files.RealPath(dir + "/f/below a file");
    expect whole == Success(dir + "/f/below a file") || whole.Failure?, whole;
    whole := Files.RealPath("");
    expect whole == Failure(Files.InvalidPath("")), whole;
    var here := Env.CurrentDirectory();
    whole := Files.RealPath("no such thing");
    expect here.Success? ==> whole == Success(here.value + "/no such thing"), whole;

    var platform := Env.RunsOn();
    if platform != Env.Windows {
      var _ := Files.CreateDirectory(dir + "/a/b");
      Link(dir + "/a/b", dir + "/link");
      whole := Files.RealPath(dir + "/link/new");
      expect whole == Success(dir + "/a/b/new"), whole;
      whole := Files.RealPath(dir + "/link/../x");   // from where the link leads
      expect whole == Success(dir + "/a/x"), whole;
      Link("a/not yet", dir + "/dangling");
      whole := Files.RealPath(dir + "/dangling/n");
      expect whole == Success(dir + "/a/not yet/n"), whole;
      Link("round", dir + "/round");
      whole := Files.RealPath(dir + "/round");
      expect whole.Failure? && whole.error.Other?, whole;
    }
    var _ := Files.DeleteFolder(dir);
  }

  method {:test} Measuring() {
    var dir := Scratch();
    var empty := Files.Measure(dir);
    expect empty == Success(Files.Measured(0, 0, 0, 0)), empty;
    var _ := Files.CreateDirectory(dir + "/a/.hidden");
    var _ := Files.CreateDirectory(dir + "/a/node_modules");
    var _ := Files.WriteText(dir + "/x.JPG", "1234");
    var _ := Files.WriteText(dir + "/a/y.jpg", "12");
    var _ := Files.WriteText(dir + "/a/.hidden/z.tar.gz", "1");
    var _ := Files.WriteText(dir + "/a/.jpg", "");
    var _ := Files.WriteText(dir + "/a/node_modules/n.jpg", "123456");
    var platform := Env.RunsOn();
    if platform != Env.Windows {
      Link(dir + "/a", dir + "/folder link");
      Link(dir + "/x.JPG", dir + "/file link");
      var fifo := Process.Run("mkfifo", [dir + "/pipe.jpg"], Process.Defaults);
      expect fifo.Success?;
    }
    var all := Files.Measure(dir);
    expect all == Success(Files.Measured(5, 13, 0, 0)), all;
    var some := Files.Measure(dir, ["jpg", "tar.gz"], ["node_modules"]);
    expect some == Success(Files.Measured(4, 7, 3, 0)), some;
    var missing := Files.Measure(dir + "/missing");
    expect missing == Failure(Files.NotFound(dir + "/missing")), missing;
    var file := Files.Measure(dir + "/x.JPG");
    expect file == Failure(Files.NotADirectory(dir + "/x.JPG")), file;
    if platform == Env.Linux {
      var run := Process.Run("id", ["-u"], Process.Defaults);
      if run.Success? && run.value.stdout != [48, 10] {
        var _ := Process.Run("chmod", ["000", dir + "/a/.hidden"], Process.Defaults);
        var closed := Files.Measure(dir);
        expect closed == Success(Files.Measured(4, 12, 0, 1)), closed;
        var _ := Process.Run("chmod", ["700", dir + "/a/.hidden"], Process.Defaults);
      }
    }
    var _ := Files.DeleteFolder(dir);
  }
}
