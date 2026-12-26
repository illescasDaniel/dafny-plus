// Run with `lem test`. Standard input and Env.Exit cannot be exercised here; the programs in
// examples/ cover them.
module PlusSysTests {
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Clock
  import Plus.Path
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
}
