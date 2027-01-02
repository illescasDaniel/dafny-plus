// Run with `lem test`. Standard input and Env.Exit cannot be exercised here; the programs in
// examples/ cover them.
module PlusSysTests {
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Clock
  import Plus.Compress
  import Plus.Path
  import Plus.Random
  import Plus.Hash
  import Plus.Hex
  import Plus.Process
  import Plus.Utf8
  import Plus.Text
  import opened Std.BoundedInts
  import Std.Strings
  import opened Std.Wrappers

  // A fresh directory under $TMPDIR (or /tmp).
  method MakeScratchDirectory(name: string) returns (dir: string) {
    var tmp := Env.Get("TMPDIR");
    var ticks := Clock.Monotonic();
    var unique := Strings.OfNat(ticks.nanoseconds);
    dir := Path.Join((if tmp.Some? then tmp.value else "/tmp"), "plus-sys-" + name + "-" + unique);
    var created := Files.CreateDirectory(dir);
    expect created.Success?, "cannot create scratch directory";
  }

  // Deleting a link leaves alone what it leads to.
  method {:test} Moves() {
    var dir := "/tmp/plus-sys-moves";
    var _ := Files.CreateDirectory(dir);
    var a, b := dir + "/a é", dir + "/b";
    var _ := Files.WriteText(a, "new");
    var _ := Files.WriteText(b, "old");
    var moved := Files.Move(a, b);
    var there := Files.Exists(a);
    var text := Files.ReadText(b);
    expect moved == Success(()) && !there && text == Success("new");
    moved := Files.Move(a, b);
    expect moved == Failure(Files.NotFound(a)), moved;
    moved := Files.Move(b, dir);
    expect moved == Failure(Files.IsADirectory(dir)), moved;
    var _ := Files.CreateDirectory(dir + "/c");
    moved := Files.Move(dir + "/c", dir + "/d");
    there := Files.IsDirectory(dir + "/d");
    expect moved == Success(()) && there;
    var _ := Files.Delete(dir + "/d");
    var _ := Files.Delete(b);
    var _ := Files.Delete(dir);
  }

  method {:test} DeletesLinksOnly() {
    var dir := MakeScratchDirectory("links");
    var folder, file, link := Path.Join(dir, "folder"), Path.Join(dir, "folder/kept.txt"), Path.Join(dir, "link");
    var made := Files.CreateDirectory(folder);
    expect made.Success?;
    var written := Files.WriteText(file, "kept");
    expect written.Success?;
    for i := 0 to 2 {   // to a folder that is not empty, and to nothing
      var linked := Process.Run("ln", ["-s", if i == 0 then folder else "nothing", link], Process.Defaults);
      expect linked.Success? && linked.value.Succeeded();
      var deleted := Files.Delete(link);
      expect deleted.Success?;
      deleted := Files.Delete(link);
      expect deleted == Failure(Files.NotFound(link));
    }
    var text := Files.ReadText(file);
    expect text == Success("kept");
    var _ := Files.Delete(file);
    var _ := Files.Delete(folder);
    var _ := Files.Delete(dir);
  }

  method {:test} TextFileRoundTrip() {
    var dir := MakeScratchDirectory("text");
    var file := Path.Join(dir, "note.txt");
    var text := "línea 1\nline 2 😀\n";

    var written := Files.WriteText(file, text);
    expect written.Success?;
    var read := Files.ReadText(file);
    expect read == Success(text);

    var appended := Files.Append(file, "line 3\n");
    expect appended.Success?;
    read := Files.ReadText(file);
    expect read == Success(text + "line 3\n");

    var e := Files.Exists(file);
    expect e;
    var deleted := Files.Delete(file);
    expect deleted.Success?;
    e := Files.Exists(file);
    expect !e;
    deleted := Files.Delete(dir);
    expect deleted.Success?;
  }

  method {:test} BytesAndStrictText() {
    var dir := MakeScratchDirectory("bytes");
    var file := Path.Join(dir, "data.bin");

    var written := Files.WriteBytes(file, [0x61, 0xFF, 0x00]);
    expect written.Success?;
    var bytes := Files.ReadBytes(file);
    expect bytes == Success([0x61, 0xFF, 0x00]);
    var text := Files.ReadText(file);
    expect text == Failure(Files.InvalidText(file));

    // A byte order mark is dropped by ReadText.
    written := Files.WriteBytes(file, [0xEF, 0xBB, 0xBF, 0x68, 0x69]);
    expect written.Success?;
    text := Files.ReadText(file);
    expect text == Success("hi");

    var d := Files.Delete(file);
    d := Files.Delete(dir);
    expect d.Success?;
  }

  method {:test} DirectoriesAndListing() {
    var dir := MakeScratchDirectory("dirs");
    var nested := Path.JoinAll([dir, "a", "b"]);
    var created := Files.CreateDirectory(nested);
    expect created.Success?;
    created := Files.CreateDirectory(nested);
    expect created.Success?, "creating an existing directory succeeds";
    var isDir := Files.IsDirectory(nested);
    expect isDir;

    var w := Files.WriteText(Path.Join(dir, "z.txt"), "");
    w := Files.WriteText(Path.Join(dir, "B.txt"), "");
    expect w.Success?;
    var names := Files.List(dir);
    expect names == Success(["B.txt", "a", "z.txt"]);

    var d := Files.Delete(dir);
    expect d == Failure(Files.DirectoryNotEmpty(dir));
    d := Files.Delete(Path.Join(dir, "z.txt"));
    d := Files.Delete(Path.Join(dir, "B.txt"));
    d := Files.Delete(nested);
    d := Files.Delete(Path.Join(dir, "a"));
    d := Files.Delete(dir);
    expect d.Success?;
  }

  method {:test} ErrorsAreValues() {
    var dir := MakeScratchDirectory("errors");
    var missing := Path.Join(dir, "missing.txt");

    var read := Files.ReadText(missing);
    expect read == Failure(Files.NotFound(missing));
    var deleted := Files.Delete(missing);
    expect deleted == Failure(Files.NotFound(missing));
    var listed := Files.List(missing);
    expect listed == Failure(Files.NotFound(missing));
    read := Files.ReadText(dir);
    expect read == Failure(Files.IsADirectory(dir));
    var written := Files.WriteText(dir, "x");
    expect written == Failure(Files.IsADirectory(dir));
    written := Files.WriteText(Path.JoinAll([dir, "no", "such", "f.txt"]), "x");
    expect written.Failure? && written.error.NotFound?;

    var file := Path.Join(dir, "f.txt");
    written := Files.WriteText(file, "x");
    listed := Files.List(file);
    expect listed == Failure(Files.NotADirectory(file));
    var bad := Files.ReadText("a\0b");
    expect bad.Failure? && bad.error.InvalidPath?;

    var d := Files.Delete(file);
    d := Files.Delete(dir);
    expect d.Success?;
  }

  method {:test} StreamingReadAndWrite() {
    var dir := MakeScratchDirectory("stream");
    var file := Path.Join(dir, "lines.txt");

    var target := Files.OpenWrite(file);
    expect target.Success?;
    var writer := target.value;
    var w := writer.Write("first\nsecond\r\n");
    expect w.Success?;
    w := writer.Close();
    expect w.Success?;
    w := writer.Write("late");
    expect w == Failure(Files.Closed(file));

    target := Files.OpenAppend(file);
    expect target.Success?;
    var lock := file + ".lock";
    var held := Files.Hold(lock);
    expect held.Success? && held.value.Some?;
    var other := Files.Hold(lock);
    expect other.Success? && other.value.None?;
    held.value.value.Release();
    held.value.value.Release();
    other := Files.Hold(lock);
    expect other.Success? && other.value.Some?;
    other.value.value.Release();
    w := Files.Delete(lock);
    expect w.Success?;
    other := Files.Hold(Path.Join(file, "in a file"));
    expect other.Failure?;
    w := target.value.Write("third, no terminator");
    w := target.value.Close();
    expect w.Success?;

    var source := Files.OpenRead(file);
    expect source.Success?;
    var reader := source.value;
    var lines: seq<string> := [];
    for i := 0 to 10 {
      var line := reader.ReadLine();
      expect line.Success?;
      if line.value.None? { break; }
      lines := lines + [line.value.value];
    }
    expect lines == ["first", "second", "third, no terminator"];
    var c := reader.Close();
    expect c.Success?;
    var late := reader.ReadLine();
    expect late == Failure(Files.Closed(file));

    // Longer than what is written at once, and with characters of two units at every place where it can be cut.
    var long := seq(20_000, i requires 0 <= i => if i % 3 == 0 then 'x' else if i % 3 == 1 then '😀' else 'ñ');
    target := Files.OpenWrite(file);
    expect target.Success?;
    w := target.value.Write(long);
    w := target.value.Write("");
    w := target.value.Write("\n");
    w := target.value.Close();
    expect w.Success?;
    var text := Files.ReadText(file);
    expect text == Success(long + "\n"), "a long text has changed";

    var missing := Files.OpenRead(Path.Join(dir, "missing"));
    expect missing == Failure(Files.NotFound(Path.Join(dir, "missing")));

    var d := Files.Delete(file);
    d := Files.Delete(dir);
    expect d.Success?;
  }

  method {:test} Environment() {
    var path := Env.Get("PATH");
    expect path.Some? && |path.value| > 0;
    var none := Env.Get("PLUS_SYS_SURELY_NOT_SET_42");
    expect none.None?;
    var all := Env.All();
    expect "PATH" in all && all["PATH"] == path.value;
    var folder := Env.ProgramFolder();
    var isThere := Files.IsDirectory(folder);
    expect isThere, folder;
    var places :- expect Env.PlacesOf("notes");
    expect Path.FileName(places.data) == "notes" && places.data != places.cache;
    var home := map["HOME" := "/home/ada", "XDG_CACHE_HOME" := "/tmp/c", "XDG_DATA_HOME" := "not/whole", "LOCALAPPDATA" := "C:\\Users\\ada\\AppData\\Local"];
    expect Env.PlacesFor(Env.Linux, home, "notes") == Some(Env.Places("/home/ada/.local/share/notes", "/tmp/c/notes"));
    expect Env.PlacesFor(Env.MacOS, home, "notes") == Some(Env.Places("/home/ada/Library/Application Support/notes", "/home/ada/Library/Caches/notes"));
    expect Env.PlacesFor(Env.Windows, home, "notes") == Some(Env.Places("C:/Users/ada/AppData/Local/notes", "C:/Users/ada/AppData/Local/notes/Cache"));
    expect Env.PlacesFor(Env.Linux, map[], "notes") == None && Env.PlacesFor(Env.Windows, map["HOME" := "/home/ada"], "notes") == None;

    var cwd := Env.CurrentDirectory();
    expect cwd.Success? && Path.IsAbsolute(cwd.value);
    var isDir := Files.IsDirectory(cwd.value);
    expect isDir;
    var args := Env.Args();   // whatever the test runner passed; only checks that the call works
    expect |args| >= 0;
  }

  method {:test} ClockAdvances() {
    var now := Clock.Now();
    expect now.UnixSeconds() > 1_700_000_000, "the wall clock is after November 2023";
    var start := Clock.Monotonic();
    Clock.Sleep(30);
    var end := Clock.Monotonic();
    expect 25 <= Clock.MillisecondsBetween(start, end) < 5000;
  }

  method {:test} ConsoleOutput() {
    var w := Console.Write("Console.Write ");
    expect w.Success?;
    w := Console.WriteLine("and WriteLine: ñ 😀");
    expect w.Success?;
    print "print after Write keeps its place\n";
    w := Console.WriteBytes([0x62, 0x79, 0x74, 0x65, 0x73, 0x0A]);
    expect w.Success?;
    w := Console.WriteErrorLine("this line goes to standard error");
    expect w.Success?;
    w := Console.Flush();
    expect w.Success?;
  }

  method {:test} RandomValues() {
    var a := Random.Bytes(32);
    var b := Random.Bytes(32);
    expect a != b;
    var none := Random.Bytes(0);
    expect none == [];
    var seen: set<nat> := {};
    for i := 0 to 200 {
      var die := Random.Below(6);
      seen := seen + {die};
    }
    expect seen == {0, 1, 2, 3, 4, 5};
    var big := 0x1_0000_0000_0000_0000_0000;
    var small := true;
    for i := 0 to 20 {
      var n := Random.Below(big);
      small := small && n < 0x1_0000_0000;
    }
    expect !small;
    var id := Random.Uuid();
    var other := Random.Uuid();
    expect id != other;
    expect Random.UuidOfBytes(seq(16, _ => 0xFF)) == "ffffffff-ffff-4fff-bfff-ffffffffffff";
  }

  // The published SplitMix64 values for seed 0.
  method {:test} SeededRandom() {
    var (first, g1) := Random.Seeded(0).Next();
    var (second, _) := g1.Next();
    expect first == 0xE220A8397B1DCDAF;
    expect second == 0x6E789E6AA1B965F4;

    var cards := seq(52, i => i);
    var a, after := Random.Shuffle(cards, Random.Seeded(7));
    var b, _ := Random.Shuffle(cards, Random.Seeded(7));
    var c, _ := Random.Shuffle(cards, after);
    expect a == b && a != c && a != cards;
    expect multiset(a) == multiset(cards);
  }

  // Test vectors of FIPS 180 and RFC 4231.
  method {:test} Hashes() {
    expect Hex.OfBytes(Hash.Sha256([])) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855";
    expect Hex.OfBytes(Hash.Sha256(Utf8.Encode("abc"))) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
    var signature := Hash.HmacSha256(Utf8.Encode("Jefe"), Utf8.Encode("what do ya want for nothing?"));
    expect Hex.OfBytes(signature) == "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843";
    expect Hash.SameSecret(signature, signature);
    expect !Hash.SameSecret(signature, signature[31 := 0]);
    expect !Hash.SameSecret(signature, signature[..31]);

    var dir := MakeScratchDirectory("hash");
    var file := Path.Join(dir, "abc");
    var written := Files.WriteText(file, "abc");
    expect written.Success?;
    var digest := Hash.Sha256OfFile(file);
    expect digest == Success(Hash.Sha256(Utf8.Encode("abc")));
    digest := Hash.Sha256OfFile(dir);
    expect digest == Failure(Files.IsADirectory(dir));
    var _ := Files.Delete(file);
    digest := Hash.Sha256OfFile(file);
    expect digest == Failure(Files.NotFound(file));
    var _ := Files.Delete(dir);
  }

  method {:test} ProcessesThatGoOn() {
    var folder := MakeScratchDirectory("begin");
    var said := Path.Join(folder, "said");
    var one := Process.Begin("sh", ["-c", "echo $PLUS_TEST > \"$1\"; exit 3", "sh", said], Process.Defaults.(environment := map["PLUS_TEST" := "yes"]));
    expect one.Success?;
    var code := one.value.Wait();
    var text := Files.ReadText(said);
    expect code == 3 && text == Success("yes\n");
    // It is stopped, and what it started too.
    var two := Process.Begin("sh", ["-c", "sleep 30; echo no > \"$1\"", "sh", said]);
    expect two.Success?;
    var isOver := two.value.HasEnded();
    expect !isOver;
    two.value.Stop();
    code := two.value.Wait();
    isOver := two.value.HasEnded();
    expect isOver && code != 0;
    two.value.Stop();
    var _ := Files.Delete(said);
    var _ := Files.Delete(folder);
    var none := Process.Begin("there-is-no-such-program", []);
    expect none == Failure(Process.NotFound("there-is-no-such-program"));
  }

  method {:test} TalksWithAProgram()
    decreases *
  {
    var one := Process.Talk("sh", ["-c", "while read -r line; do echo \"$PLUS_TEST $line\"; done; echo end"], Process.Defaults.(environment := map["PLUS_TEST" := "you said"]));
    expect one.Success?;
    var isHeard := one.value.Say("ñ {\"a\":1}");
    var line := one.value.Hear(5_000);
    expect isHeard && line == Success(Some("you said ñ {\"a\":1}")), line;
    // It says nothing by itself, and goes on after that.
    line := one.value.Hear(50);
    expect line == Failure(Process.Timeout), line;
    isHeard := one.value.Say("");
    line := one.value.Hear(5_000);
    expect line == Success(Some("you said ")), line;
    one.value.Stop();
    one.value.Stop();
    // Many of them, one after the other, leave nothing open.
    var before := Files.List("/proc/self/fd");
    for i := 0 to 30 {
      var short := Process.Talk("cat", []);
      expect short.Success?;
      isHeard := short.value.Say("a");
      line := short.value.Hear(5_000);
      expect line == Success(Some("a")), line;
      short.value.Stop();
    }
    var after := Files.List("/proc/self/fd");
    expect before.Failure? || (after.Success? && |after.value| < |before.value| + 20);
    // One that leaves another behind, which holds its output open, is not waited for.
    var left := Process.Talk("sh", ["-c", "sleep 30 & cat"]);
    expect left.Success?;
    var begin := Clock.UnixMilliseconds();
    left.value.Stop();
    var end := Clock.UnixMilliseconds();
    expect end - begin < 10_000;
    // One that has ended says what it said, and then nothing more.
    var two := Process.Talk("sh", ["-c", "echo last"]);
    expect two.Success?;
    line := two.value.Hear(5_000);
    expect line == Success(Some("last")), line;
    line := two.value.Hear(5_000);
    expect line == Success(None), line;
    isHeard := two.value.Say("hello");
    expect !isHeard;
    two.value.Stop();
    var none := Process.Talk("there-is-no-such-program", []);
    expect none == Failure(Process.NotFound("there-is-no-such-program"));
  }

  method {:test} Processes() {
    var r := Process.Run("sh", ["-c", "cat; echo \"$1 $PLUS_TEST\" >&2; exit 3", "sh", "a  'b' *"],
                         Process.Defaults.(input := Utf8.Encode("ñ"), environment := map["PLUS_TEST" := "yes"]));
    expect r.Success?;
    expect r.value.exitCode == 3 && !r.value.Succeeded();
    expect r.value.StdoutText() == Success("ñ");
    expect r.value.StderrText() == Success("a  'b' * yes\n");

    var dir := MakeScratchDirectory("process");
    r := Process.Run("pwd", [], Process.Defaults.(workingDirectory := Some(dir)));
    expect r.Success? && r.value.StdoutText() == Success(dir + "\n");
    var file := Path.Join(dir, "plain");
    var _ := Files.WriteText(file, "not a program");
    r := Process.Run(file, [], Process.Defaults);
    expect r == Failure(Process.PermissionDenied(file));
    var _ := Files.Delete(file);
    r := Process.Run(file, [], Process.Defaults);
    expect r == Failure(Process.NotFound(file));
    r := Process.Run("no-such-program-here", [], Process.Defaults);
    expect r == Failure(Process.NotFound("no-such-program-here"));
    r := Process.Run("sh", [], Process.Defaults.(workingDirectory := Some(file)));
    expect r == Failure(Process.NotFound(file));
    r := Process.Run("sh", ["a" + [0 as char]], Process.Defaults);
    expect r == Failure(Process.InvalidArgument);
    // The PATH of the program is the one that finds it.
    r := Process.Run("sh", [], Process.Defaults.(environment := map["PATH" := dir]));
    expect r == Failure(Process.NotFound("sh"));
    // A program ends as usual when nobody reads its output any more, also when it is the first one.
    r := Process.Run("sh", ["-c", "while echo y; do :; done 2>/dev/null | head -1; yes | head -1; grep SigIgn /proc/self/status || true"], Process.Defaults.(timeoutMilliseconds := Some(20_000)));
    expect r.Success? && r.value.stderr == [];
    var said := r.value.StdoutText();
    expect said.Success? && "y\ny\n" <= said.value && (|said.value| < 24 || said.value[|said.value| - 5] == '0'), said;   // the digit with SIGPIPE; under nohup, another one is ignored
    var _ := Files.Delete(dir);
  }

  // More than a pipe holds, in all three streams at the same time; and input nobody reads.
  method {:test} ProcessLargeStreams() {
    var input: seq<uint8> := seq(1_000_000, i requires 0 <= i => (i % 251) as uint8);
    var r := Process.Run("sh", ["-c", "tee /dev/stderr"], Process.Defaults.(input := input));
    expect r.Success? && r.value.stdout == input && r.value.stderr == input;
    r := Process.Run("true", [], Process.Defaults.(input := input));
    expect r.Success? && r.value.Succeeded();
  }

  method {:test} ProcessTimeout() {
    var start := Clock.Monotonic();
    var r := Process.Run("sh", ["-c", "sleep 30 & sleep 30"], Process.Defaults.(timeoutMilliseconds := Some(200)));
    expect r == Failure(Process.Timeout);
    // The program ends at once, but one that it started keeps the output open.
    r := Process.Run("sh", ["-c", "sleep 3 & echo hi; exit 4"], Process.Defaults.(timeoutMilliseconds := Some(200)));
    expect r.Success? && r.value.exitCode == 4 && r.value.StdoutText() == Success("hi\n");
    var end := Clock.Monotonic();
    expect end.nanoseconds - start.nanoseconds < 2_500_000_000;
    r := Process.Run("sh", ["-c", "kill -9 $$"], Process.Defaults);
    expect r.Success? && r.value.exitCode == 137;
  }

  method {:test} BytesPieceByPiece() {
    var dir := MakeScratchDirectory("bytes");
    var file := Path.Join(dir, "b");
    var writer := Files.OpenWrite(file);
    expect writer.Success?;
    var _ := writer.value.Write("ñ");
    var _ := writer.value.WriteBytes([0, 255]);
    var last := writer.value.Write("x");
    var closed := writer.value.Close();
    expect last.Success? && closed.Success?;
    var after := writer.value.WriteBytes([1]);
    expect after == Failure(Files.Closed(file));

    var reader := Files.OpenBytes(file);
    expect reader.Success?;
    var length := Files.Length(reader.value);
    var a := reader.value.Read(3);
    var b := reader.value.Read();
    var end := reader.value.Read();
    expect length == 5 && a == Success([0xc3, 0xb1, 0]) && b == Success([255, 120]) && end == Success([]);
    var _ := reader.value.Close();
    var late := reader.value.Read();
    expect late == Failure(Files.Closed(file));
    var none := Files.OpenBytes(Path.Join(dir, "none"));
    expect none.Failure? && none.error.NotFound?;
    var _ := Files.Delete(file);
    var _ := Files.Delete(dir);
  }

  method {:test} Compressing() {
    var texts: seq<seq<uint8>> := [[], [7], seq(100_000, i => (i % 251) as uint8), Utf8.Encode("hello hello hello")];
    var formats := [Compress.Gzip, Compress.Zlib, Compress.Brotli];
    var efforts := [Compress.Fast, Compress.Balanced, Compress.Smallest];
    for i := 0 to 3 {
      for j := 0 to |texts| {
        var packed := Compress.Compress(texts[j], formats[i], efforts[(i + j) % 3]);
        var back := Compress.Decompress(packed, formats[i], |texts[j]|);
        expect back == Success(texts[j]), "not the same";
        if |texts[j]| > 0 {
          var more := Compress.Decompress(packed, formats[i], |texts[j]| - 1);
          expect more == Failure(Compress.TooLarge(|texts[j]| - 1)), "too large";
        }
        // Cut anywhere, it is never taken for the whole.
        var k := 0;
        while k < |packed| && k < 40 {
          var cut := Compress.Decompress(packed[..|packed| - 1 - k], formats[i], |texts[j]|);
          expect cut.Failure?, "cut";
          k := k + 1;
        }
      }
      var wrong := Compress.Decompress(Utf8.Encode("not compressed at all"), formats[i], 1000);
      expect wrong.Failure?, "nonsense";
    }
    // Two .gz files, one after the other, are the two contents.
    var one := Compress.Compress([1, 2], Compress.Gzip);
    var two := Compress.Compress([3], Compress.Gzip);
    var both := Compress.Decompress(one + two, Compress.Gzip, 10);
    expect both == Success([1, 2, 3]), "two members";
    var none := Compress.Compress([], Compress.Gzip);
    expect |none| > 0;
    both := Compress.Decompress(none + one + none + none, Compress.Gzip, 10);
    expect both == Success([1, 2]), "empty members";
    var many := seq(|none| * 50_000, i requires 0 <= i => none[i % |none|]);
    both := Compress.Decompress(one + many, Compress.Gzip, 10);
    expect both == Success([1, 2]), "50,000 empty members";
    // What is packed of zeros is nearly all zeros, and so looks as the end of a file does.
    var zeros := Compress.Compress(seq(200_000, _ => 0), Compress.Gzip);
    expect |zeros| > 0;
    for k := 1 to |zeros| {
      var cut := Compress.Decompress(zeros[..k], Compress.Gzip, 1_000_000);
      expect cut.Failure?, "cut zeros";
      cut := Compress.Decompress(one + zeros[..k], Compress.Gzip, 1_000_000);
      expect cut.Failure?, "cut zeros behind another part";
    }
  }

  // Lines at the ends of the buffer of a reader, which has 65,536 bytes: with characters, "\r\n" and mistakes in both halves.
  method {:test} LinesAcrossBuffers() {
    var dir := MakeScratchDirectory("lines");
    var file := Path.Join(dir, "lines.txt");
    var ends := ["\n", "\r\n", "😀\n", "ñ\r\n", "€", "", "\r"];
    for i := 0 to 7 * 8 {
      var x := seq(65_536 - i / 7, _ => 'x');
      var end := ends[i % 7];
      var body := if |end| > 0 && end[|end| - 1] == '\n' then end[..|end| - 1] else end;
      var line := x + (if |body| > 0 && body[|body| - 1] == '\r' then body[..|body| - 1] else body);
      var isLine := |end| > 0 && end[|end| - 1] == '\n';
      var w := Files.WriteText(file, x + end + (if isLine then "next\n\n" + x else ""));
      expect w.Success?;
      var r := Files.OpenRead(file);
      expect r.Success?;
      var expected := [line] + (if isLine then ["next", "", x] else []);
      for k := 0 to |expected| {
        var got := r.value.ReadLine();
        expect got == Success(Some(expected[k])), "a line has changed";
      }
      var over := r.value.ReadLine();
      expect over == Success(None);
      over := r.value.ReadLine();
      expect over == Success(None);
      var c := r.value.Close();
    }
    var _ := Files.Delete(file);
    var _ := Files.Delete(dir);
  }

  // A line that is no UTF-8 is an error, and the next line can be read.
  method {:test} WrongLines() {
    var dir := MakeScratchDirectory("wrong");
    var file := Path.Join(dir, "lines.txt");
    var wrong: seq<seq<uint8>> := [[0xFF], [0xC3], [0xE2, 0x82], [0xF0, 0x9F, 0x98], [0xED, 0xA0, 0x80], [0xC0, 0x80], [0xF4, 0x90, 0x80, 0x80], [0x61, 0x80, 0x62]];
    for i := 0 to |wrong| {
      var w := Files.WriteBytes(file, [0xEF, 0xBB, 0xBF, 0x61, 0x0A] + wrong[i] + [0x0A, 0xEF, 0xBB, 0xBF, 0x62, 0x0D, 0x0A] + wrong[i]);
      expect w.Success?;
      var r := Files.OpenRead(file);
      expect r.Success?;
      var line := r.value.ReadLine();
      expect line == Success(Some("a"));         // the mark is left out at the start of the file only
      line := r.value.ReadLine();
      expect line == Failure(Files.InvalidText(file));
      line := r.value.ReadLine();
      expect line == Success(Some("\U{FEFF}b"));
      line := r.value.ReadLine();
      expect line == Failure(Files.InvalidText(file));
      line := r.value.ReadLine();
      expect line == Success(None);
      var c := r.value.Close();
      var all := Files.ReadText(file);
      expect all == Failure(Files.InvalidText(file));
    }
    var _ := Files.Delete(file);
    var _ := Files.Delete(dir);
  }

  // Text and bytes in one file stay in order, whatever their size.
  method {:test} TextAndBytes() {
    var dir := MakeScratchDirectory("both");
    var file := Path.Join(dir, "both.bin");
    var sizes := [1, 3, 65_535, 65_536, 65_537, 0, 200_000, 7];
    var w := Files.OpenWrite(file);
    expect w.Success?;
    var expected: seq<uint8> := [];
    for i := 0 to |sizes| {
      var text := seq(sizes[i], k requires 0 <= k => if k % 2 == 0 then 'a' else 'ñ');
      var bytes: seq<uint8> := seq(sizes[i], k requires 0 <= k => (k % 256) as uint8);
      var done := w.value.Write(text);
      expect done.Success?;
      done := w.value.WriteBytes(bytes);
      expect done.Success?;
      expected := expected + Utf8.Encode(text) + bytes;
      if i == 3 {
        done := w.value.Flush();
        var now := Files.ReadBytes(file);
        expect now == Success(expected);
      }
    }
    var c := w.value.Close();
    expect c.Success?;
    var all := Files.ReadBytes(file);
    expect all == Success(expected);
    c := w.value.Write("late");
    expect c == Failure(Files.Closed(file));
    var a := Files.Append(file, "ñ");
    all := Files.ReadBytes(file);
    expect all == Success(expected + [0xC3, 0xB1]);
    // Shorter and longer than what is encoded in one go.
    var more := expected + [0xC3, 0xB1];
    for n := 8_190 to 8_195 {
      a := Files.Append(file, "€" + Text.Repeat('x', n));
      all := Files.ReadBytes(file);
      more := more + [0xE2, 0x82, 0xAC] + seq(n, _ => 'x' as uint8);
      expect all == Success(more);
    }
    var _ := Files.Delete(file);
    var _ := Files.Delete(dir);
  }
}
