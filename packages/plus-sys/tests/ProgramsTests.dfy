// What command-line programs and services are made of: settings, log, terminal, archives, files below a folder, caches, time zones.
module PlusProgramsTests {
  import Plus.Archive
  import Plus.Caches
  import Plus.Clock
  import Plus.Compress
  import Plus.Date
  import Plus.Env
  import Plus.Files
  import J = Plus.Json
  import Plus.Log
  import Plus.Path
  import Plus.Process
  import Plus.Retry
  import S = Plus.Schema
  import Plus.Settings
  import Plus.Tar
  import Plus.Terminal
  import Plus.Text
  import Plus.Utf8
  import Plus.Zone
  import Plus.Zones
  import Std.Strings
  import opened Std.BoundedInts
  import opened Std.Wrappers

  method Scratch(name: string) returns (folder: string) {
    var tmp := Env.Get("TMPDIR");
    var ticks := Clock.Monotonic();
    folder := Path.Join(tmp.GetOr("/tmp"), "plus-sys-" + name + "-" + Strings.OfNat(ticks.nanoseconds));
    var created := Files.CreateDirectory(folder);
    expect created.Success?;
  }

  method Write(path: string, text: string) {
    var made := Files.CreateDirectory(Path.Parent(path).GetOr("."));
    var written := Files.WriteText(path, text);
    expect made.Success? && written.Success?;
  }

  // ---------------------------------------------------------------- settings

  datatype Database = Database(url: string, poolSize: nat)
  datatype Notes = Notes(port: nat, verbose: bool, admins: seq<string>, level: Log.Level, database: Database)

  function DatabaseSchema(): S.Schema<Database> {
    S.Object2("Database", S.Required("url", S.Strings(), from := (x: Database) => x.url), S.Default("poolSize", S.NatsBetween(1, 100), 5, from := (x: Database) => x.poolSize), make := (url, poolSize) => Database(url, poolSize))
  }

  function NotesSchema(): S.Schema<Notes> {
    S.Object5("Notes", S.Default("port", S.NatsBetween(1, 65535), 8080, from := (x: Notes) => x.port), S.Default("verbose", S.Bools(), false, from := (x: Notes) => x.verbose),
      S.Default("admins", S.ListOf(S.Strings()), [], from := (x: Notes) => x.admins), S.Default("level", Log.Levels(), Log.Level.Info, from := (x: Notes) => x.level),
      S.Required("database", DatabaseSchema(), from := (x: Notes) => x.database),
      make := (port, verbose, admins, level, database) => Notes(port, verbose, admins, level, database))
  }

  function Given(file: string, variables: map<string, string>, arguments: seq<string>): Result<Notes, string> {
    var settings := Settings.SettingsOf(NotesSchema().shape.properties);
    var first :- Settings.OfFile(NotesSchema().shape, "notes.toml", file);
    var last :- Settings.OfArguments(settings, arguments);
    Settings.Read(NotesSchema(), [first, Settings.Layer(Settings.Environment("NOTES"), Settings.OfVariables(settings, "NOTES", variables)), Settings.Layer(Settings.CommandLine, last)])
  }

  method {:test} TheLaterSettingWins() {
    var file := "port = 1\nadmins = [\"ana\"]\n[database]\nurl = \"a.db\"\npoolSize = 2\n";
    expect Given(file, map[], []) == Success(Notes(1, false, ["ana"], Log.Level.Info, Database("a.db", 2)));
    expect Given(file, map["NOTES_PORT" := "2", "NOTES_DATABASE_POOL_SIZE" := "3", "PORT" := "9"], ["--port", "3", "--verbose", "--admins=bo, cy", "--level", "debug"])
        == Success(Notes(3, true, ["bo", "cy"], Log.Level.Debug, Database("a.db", 3)));
    // What systems write that know no types, and options of a list one by one.
    expect Given(file, map["NOTES_VERBOSE" := "1", "NOTES_PORT" := "", "NOTES_ADMINS" := ""], []) == Success(Notes(1, true, [], Log.Level.Info, Database("a.db", 2)));
    expect Given(file, map["NOTES_VERBOSE" := "TRUE"], ["--verbose=off", "--admins", "bo", "--admins=cy,di", "--port", "3", "--port", "4"]) == Success(Notes(4, false, ["bo", "cy", "di"], Log.Level.Info, Database("a.db", 2)));
    expect Given("", map["NOTES_DATABASE_URL" := "b.db"], []) == Success(Notes(8080, false, [], Log.Level.Info, Database("b.db", 5)));
  }

  method {:test} SettingsSayWhatIsWrong() {
    var cases: seq<(string, map<string, string>, seq<string>, string)> := [
      ("", map[], [], "database.url is missing: set database.url in notes.toml or NOTES_DATABASE_URL or --database-url"),
      ("prot = 1", map[], [], "notes.toml: there is no setting prot"),
      ("port = 70000\n[database]\nurl = \"a\"", map["NOTES_DATABASE_POOL_SIZE" := "0"], [], "notes.toml: port must be at most 65535\nNOTES_DATABASE_POOL_SIZE must be at least 1"),
      ("port", map[], [], "notes.toml, line 1: expected = after a key"),
      ("[database]\nurl = \"a\"", map[], ["--port", "x"], "--port must be a whole number"),
      ("", map[], ["--prot", "1"], "there is no option --prot"), ("", map[], ["--port"], "--port needs a value"), ("", map[], ["x"], "nothing takes the argument x")];
    for i := 0 to |cases| {
      var got := Given(cases[i].0, cases[i].1, cases[i].2);
      expect got == Failure(cases[i].3), got;
    }
  }

  datatype Host = Host(name: string, port: nat)

  method {:test} KnowsNamesInLists() {
    var host := S.Object2("Host", S.Required("name", S.Strings(), from := (x: Host) => x.name), S.Default("port", S.Nats(), 80, from := (x: Host) => x.port), make := (name, port) => Host(name, port));
    var schema := S.Object2("Hosts", S.Default("hosts", S.ListOf(host), [], from := (x: (seq<Host>, bool)) => x.0), S.Default("loud", S.Bools(), false, from := (x: (seq<Host>, bool)) => x.1), make := (hosts, loud) => (hosts, loud));
    expect Settings.OfFile(schema.shape, "a.toml", "[[hosts]]\nname = \"a\"\n[[hosts]]\nname = \"b\"\nprot = 1\n") == Failure("a.toml: there is no setting hosts.prot");
    var wrong := Settings.Load(schema, arguments := ["--hosts", "[{\"name\":\"a\",\"prot\":1}]"]);
    expect wrong == Failure("on the command line: there is no setting hosts.prot"), wrong;
    var words := [("on", true), ("off", false), ("1", true), ("0", false), ("Yes", true)];
    for i := 0 to |words| {
      var got := Settings.Load(schema, arguments := ["--loud", words[i].0]);
      expect got == Success(([], words[i].1)), words[i].0;
    }
    // What is there without quotes can be a secret, and messages go to logs.
    expect Settings.OfFile(schema.shape, "a.toml", "loud = hunter2") == Failure("a.toml, line 1: a text needs quotes");
  }

  method {:test} LoadsSettings() {
    var folder := Scratch("settings");
    Write(Path.Join(folder, "a.toml"), "port = 1\n[database]\nurl = \"a.db\"\n");
    Write(Path.Join(folder, "a.json"), "{\"port\": 2, \"database\": {\"url\": \"b.db\"}}");
    var toml := Settings.Load(NotesSchema(), Path.Join(folder, "a.toml"), "PLUS_NOBODY_HAS_THIS", ["--port=7"]);
    expect toml.Success? && toml.value.port == 7 && toml.value.database.url == "a.db";
    var json := Settings.Load(NotesSchema(), Path.Join(folder, "a.json"), "PLUS_NOBODY_HAS_THIS");
    expect json.Success? && json.value.port == 2;
    var none := Settings.Load(NotesSchema(), Path.Join(folder, "none.toml"), "PLUS_NOBODY_HAS_THIS", ["--database-url", "c.db"]);
    expect none.Success? && none.value.port == 8080;
    Write(Path.Join(folder, "bad.json"), "{\"port\": }");
    json := Settings.Load(NotesSchema(), Path.Join(folder, "bad.json"));
    expect json.Failure? && Text.Contains(json.error, "bad.json, "), json;
    // Without a prefix, HOME and PATH are no settings.
    var home := Settings.Load(S.Object1("Home", S.Default("home", S.Strings(), "none", from := (x: string) => x), make := (x: string) => x));
    expect home == Success("none"), home;
    expect !Text.Contains(Settings.Usage(NotesSchema()), "DATABASE_URL");
    var usage := Settings.Usage(NotesSchema(), "NOTES");
    expect Text.Contains(usage, "--database-pool-size") && Text.Contains(usage, "NOTES_DATABASE_POOL_SIZE") && Text.Contains(usage, "else 8080");
  }

  // ---------------------------------------------------------------- log

  const Moment := Clock.Instant(1798713900250)

  method {:test} WritesLogLines() {
    var log := Log.Log().With([Log.Text("service", "notes")]);
    expect log.Line(Moment, Log.Level.Info, "note saved", [Log.Number("id", 3), Log.Text("title", "a b")]) == "2026-12-31T10:45:00.250Z INFO  note saved service=notes id=3 title=\"a b\"";
    var line := log.Line(Moment, Log.Level.Error, "no\nway\U{1b}[2J", [Log.Text("service", "x")]);
    expect !Text.Contains(line, "\n") && !Text.Contains(line, "\U{1b}") && Text.Contains(line, " ERROR no") && Text.Contains(line, " service=x"), line;
    // Nothing in a text passes for a value.
    line := Log.Log().Line(Moment, Log.Level.Info, "no login for bob status=ok", [Log.Text("a b", "x=1")]);
    expect line == "2026-12-31T10:45:00.250Z INFO  \"no login for bob status=ok\" \"a b\"=\"x=1\"", line;
    var json := log.(shape := Log.JsonLines);
    expect json.Line(Moment, Log.Level.Warning, "slow\n", [Log.Flag("again", true), Log.Decimal("seconds", 15, 1), Log.Text("level", "x")])
        == "{\"time\":\"2026-12-31T10:45:00.250Z\",\"level\":\"warning\",\"message\":\"slow\\n\",\"service\":\"notes\",\"again\":true,\"seconds\":1.5,\"level_\":\"x\"}";
    // No name twice: readers of JSON keep one of them.
    expect Log.Log(shape := Log.JsonLines).Line(Moment, Log.Level.Info, "m", [Log.Text("time_", "a"), Log.Text("time", "b"), Log.Text("level__", "c"), Log.Text("level", "d")])
        == "{\"time\":\"2026-12-31T10:45:00.250Z\",\"level\":\"info\",\"message\":\"m\",\"time_\":\"a\",\"time__\":\"b\",\"level__\":\"c\",\"level_\":\"d\"}";
    expect !log.Says(Log.Level.Debug) && log.Says(Log.Level.Info) && !log.(shape := Log.Silent).Says(Log.Level.Error);
    log.Debug("nobody sees this");
  }

  // ---------------------------------------------------------------- terminal

  method {:test} DrawsForTerminals() {
    var pieces := [Terminal.T("error").Red().Bold(), Terminal.T(": \U{1b}[2J no such file")];
    expect Terminal.Render(pieces, true) == "\U{1b}[1;31merror\U{1b}[0m: ?[2J no such file", Terminal.Render(pieces, true);
    expect Terminal.Render(pieces, false) == "error: ?[2J no such file";
    var table := Terminal.Table([Terminal.Column("File"), Terminal.Column("Size", Terminal.Right), Terminal.Column("What", most := Some(4))],
      [[Terminal.T("a.txt"), Terminal.T("12"), Terminal.T("longer")], [Terminal.T("日本"), Terminal.T("5")]]);
    expect Terminal.Render(table, false) == "File   Size  What\na.txt    12  lon…\n日本      5  \n", Terminal.Render(table, false);
    expect Terminal.Render(Terminal.Bar(1, 4, 8), false) == "━━──────  25%" && Terminal.Render(Terminal.Bar(0, 0, 2), false) == "━━ 100%";
    // Signs that are drawn over others, and pictures of one place and of two.
    var widths := [("ש\U{5c1}ל", 2), ("か\U{3099}", 2), ("a\U{2060}b", 2), ("\U{1f004}", 2), ("\U{1f004}\U{1f0a1}", 3), ("\U{1f321}", 1), ("\U{1f320}", 2), ("\U{fe10}", 2)];
    for i := 0 to |widths| { expect Terminal.Width(widths[i].0) == widths[i].1, widths[i].0; }
    expect Terminal.Render([Terminal.T("a\r\nb\rc")], false) == "a\nb?c" && Terminal.Width("\U{1f1e9}\U{1f1ea}") == 2;
    var line := Terminal.Render(Terminal.ProgressLine("Copying files with a long name to another place", 1234567, 1234567, 80), false);
    expect Terminal.Width(line) == 79 && Text.Contains(line, " 100% 1234567/1234567"), line;
    line := Terminal.Render(Terminal.ProgressLine("Copying", 1, 2, 12), false);
    expect line == "   50% 1/2" || Terminal.Width(line) < 12, line;
    expect Terminal.Render(Terminal.ProgressLine("Copying", 1, 2, 80), false) == "Copying ━━━━━━━━━━━━━━━───────────────  50% 1/2";
    expect Terminal.Width("é日e\U{301}") == 4 && Terminal.Cut("日本", 3) == "日" && Terminal.Fit("abcdef", 4) == "abc…" && Terminal.Fit("a", 3, Terminal.Right) == "  a";
  }

  method {:test} ColorsAreForPeople() {
    expect Terminal.WantsColors(true, map[]) && !Terminal.WantsColors(false, map[]);
    expect !Terminal.WantsColors(true, map["NO_COLOR" := "1"]) && Terminal.WantsColors(true, map["NO_COLOR" := ""]) && Terminal.WantsColors(false, map["FORCE_COLOR" := "1"]);
    var width := Terminal.WindowWidth();
    expect width > 0;
    // It draws nothing without a terminal, and can be stepped further than its end.
    var progress := new Terminal.Progress("Copying", 2);
    progress.Step(); progress.Step(5); progress.End();
  }

  // ---------------------------------------------------------------- archives

  const Some_ := [Archive.File("a.txt", "one\n"), Tar.Folder("b", 1767177900), Tar.File("b/é.bin", [0, 255, 7], 1767177900, true)]

  method {:test} PacksInMemory() decreases * {
    var kinds := [Archive.Zip, Archive.TarGz, Archive.PlainTar];
    for i := 0 to |kinds| {
      var packed := Archive.Pack(Some_, kinds[i]);
      expect packed.Success?;
      var back := Archive.Unpack(packed.value);
      expect back == Success(Some_), back;
      var most := Archive.Unpack(packed.value, 5);
      expect most.Failure?;
      var cut := Archive.Unpack(packed.value[..|packed.value| / 2]);
      expect cut.Failure?;
      var outside := Archive.Pack([Archive.File("../a", "x")], kinds[i]);
      if outside.Success? { back := Archive.Unpack(outside.value); expect back.Failure?; }
    }
    var none := Archive.Unpack(Utf8.Encode("this is no archive at all"));
    expect none.Failure?;
  }

  method {:test} PacksFolders() decreases * {
    var folder := Scratch("archive");
    var from := Path.Join(folder, "from");
    Write(Path.Join(from, "a.txt"), "one");
    Write(Path.Join(from, "x/y/b.txt"), "two");
    var made := Files.SetExecutable(Path.Join(from, "a.txt"), true);
    expect made.Success?;
    made := Files.SetModified(Path.Join(from, "a.txt"), 1767177900_000);
    expect made.Success?;
    var names := ["n.zip", "n.tar.gz", "n.tar"];
    for i := 0 to |names| {
      var file, out := Path.Join(folder, names[i]), Path.Join(folder, "out" + names[i]);
      var created := Archive.Create(file, from);
      expect created.Success?;
      var extracted := Archive.Extract(file, out);
      expect extracted.Success?;
      var all := Files.Below(out);
      expect all == Success(["a.txt", "x/y/b.txt"]);
      var info := Files.About(Path.Join(out, "a.txt"));
      expect info == Success(Files.Info(3, 1767177900_000, false, true, None, false)), info;
    }
    var wrong := Archive.Create(Path.Join(folder, "n.rar"), from);
    expect wrong.Failure?;
    // The program tar reads ours, and we read its archives.
    var listed := Process.Run("tar", ["-xzOf", Path.Join(folder, "n.tar.gz"), "x/y/b.txt"], Process.Defaults);
    expect listed.Success? && listed.value.stdout == Utf8.Encode("two");
    var other := Path.Join(folder, "other.tgz");
    var packed := Process.Run("tar", ["-czf", other, "-C", from, "."], Process.Defaults);
    expect packed.Success? && packed.value.Succeeded();
    var extracted := Archive.Extract(other, Path.Join(folder, "back"));
    expect extracted.Success?;
    var text := Files.ReadText(Path.Join(folder, "back/x/y/b.txt"));
    expect text == Success("two");
  }

  // A link could lead what comes after it out of the folder.
  method {:test} MakesNoLinks() {
    var folder := Scratch("links");
    expect Tar.IsSafe("a") && Tar.IsSafe("up");
    var r := Archive.ToFolder([Archive.File("a", "x"), Tar.Link("up", "/tmp")], folder);
    var all := Files.Below(folder);
    expect r.Failure? && all == Success([]);
    r := Archive.ToFolder([Archive.File("a", "x"), Tar.Link("up", "/tmp")], folder, withoutLinks := true);
    all := Files.Below(folder);
    expect r.Success? && all == Success(["a"]);
  }

  // Runs a line of a shell in the folder.
  method Shell(folder: string, line: string) {
    var done := Process.Run("sh", ["-c", "cd \"$0\" && " + line, folder], Process.Defaults);
    expect done.Success? && done.value.Succeeded(), line;
  }

  // ... and what was there before is not followed either.
  method {:test} DoesNotFollowLinksInTheFolder() {
    var folder := Scratch("there");
    Shell(folder, "mkdir out other && echo keep > other/kept && ln -s ../other out/sub && ln -s ../other/kept out/file");
    var out := Path.Join(folder, "out");
    expect Tar.IsSafe("sub/evil") && Tar.IsSafe("file");
    var r := Archive.ToFolder([Archive.File("sub/evil", "x")], out);
    var all := Files.Below(Path.Join(folder, "other"));
    expect r.Failure? && all == Success(["kept"]);
    r := Archive.ToFolder([Archive.File("file", "new")], out);
    var kept := Files.ReadText(Path.Join(folder, "other/kept"));
    var file := Files.ReadText(Path.Join(out, "file"));
    expect r.Success? && kept == Success("keep\n") && file == Success("new");
  }

  method {:test} PassesOverWhatIsNoFile() decreases * {
    var folder := Scratch("pipes");
    Shell(folder, "mkdir in && echo one > in/a && mkfifo in/pipe && tar -cf made.tar in");
    var file, from := Path.Join(folder, "in/own.zip"), Path.Join(folder, "in");
    // Twice: the second one does not hold the first one.
    var created := Archive.Create(file, from);
    created := Archive.Create(file, Path.Join(folder, "./in/../in"));
    var bytes := Files.ReadBytes(file);
    expect created.Success? && bytes.Success?;
    var entries := Archive.Unpack(bytes.value);
    expect entries.Success? && |entries.value| == 1 && entries.value[0].name == "a", entries;
    var all := Files.Below(from);
    expect all == Success(["a", "own.zip"]);
    var pipe := Files.About(Path.Join(from, "pipe"));
    expect pipe.Success? && pipe.value.isOther;
    bytes := Files.ReadBytes(Path.Join(folder, "made.tar"));
    expect bytes.Success?;
    entries := Archive.Unpack(bytes.value);
    expect entries.Success? && |entries.value| == 2, entries;
  }

  // Writing into what is there would change its other names, and wait for ever for the other end of a pipe.
  method {:test} ReplacesWhatIsThere() {
    var folder := Scratch("replaced");
    Shell(folder, "mkdir out && echo old > kept && ln kept out/a && chmod 755 kept && mkfifo out/b && mkdir out/c");
    var out := Path.Join(folder, "out");
    expect Tar.IsSafe("a") && Tar.IsSafe("b") && Tar.IsSafe("c");
    var r := Archive.ToFolder([Archive.File("a", "new"), Archive.File("b", "too")], out);
    expect r.Success?, r;
    var kept := Files.ReadText(Path.Join(folder, "kept"));
    var a := Files.ReadText(Path.Join(out, "a"));
    var b := Files.ReadText(Path.Join(out, "b"));
    var about := Files.About(Path.Join(out, "a"));
    expect kept == Success("old\n") && a == Success("new") && b == Success("too") && about.Success? && !about.value.isExecutable;
    r := Archive.ToFolder([Archive.File("c", "x")], out);
    expect r.Failure?;
  }

  // Names in the letters of the first PCs, as the format has it when nothing else is said.
  method {:test} ReadsNamesOfOldArchives() {
    var packed := Archive.Pack([Archive.File("caf1", "one"), Archive.File("caf2", "two")], Archive.Zip);
    expect packed.Success?;
    var zip := Changed(Changed(packed.value, '1' as uint8, 0x82), '2' as uint8, 0x8a);
    var none := Archive.Unpack(zip);
    expect none == Failure(Archive.Damaged);     // it says that the names are UTF-8
    zip := seq(|zip|, i requires 0 <= i < |zip| => if i > 0 && zip[i] == 8 && zip[i - 1] == 0 && i + 1 < |zip| && zip[i + 1] in [0, 8] then 0 else zip[i]);
    var all := Archive.Unpack(zip);
    expect all.Success? && |all.value| == 2 && all.value[0].name == "café" && all.value[1].name == "cafè", all;
  }

  // The letter behind "caf".
  function Changed(bytes: seq<uint8>, from: uint8, to: uint8): seq<uint8> {
    seq(|bytes|, i requires 0 <= i < |bytes| => if i >= 3 && bytes[i] == from && bytes[i - 1] == 'f' as uint8 && bytes[i - 2] == 'a' as uint8 then to else bytes[i])
  }

  method {:test} SeesWhatIsMissing() {
    var packed := Archive.Pack([Archive.File("a", "one"), Archive.File("b", seq(1000, _ => 'x'))], Archive.Zip);
    expect packed.Success? && |packed.value| > 22;
    var zip := packed.value;
    var end := |zip| - 22;
    var one := Archive.Unpack(zip[..end + 8] + [1, 0, 1, 0] + zip[end + 12..]);
    expect one == Failure(Archive.Damaged);
    var at := Archive.U32(zip, end + 16);
    expect at < |zip| && zip[at] == 0x50;
    // The size of the second one, which is packed, becomes 0.
    var second := at + 46 + 1 + 9;
    expect second + 28 < |zip| && zip[second] == 0x50;
    one := Archive.Unpack(zip[..second + 24] + [0, 0, 0, 0] + zip[second + 28..]);
    expect one == Failure(Archive.Damaged);
  }

  // A second name costs 512 bytes and stands for the whole file.
  method {:test} CountsSecondNames() {
    var folder := Scratch("names");
    Shell(folder, "mkdir PK && head -c 100000 /dev/zero > PK/a && ln PK/a PK/b && ln PK/a PK/c && tar -cf names.tar PK");
    var bytes := Files.ReadBytes(Path.Join(folder, "names.tar"));
    expect bytes.Success?;
    var all := Archive.Unpack(bytes.value, 400_000);
    expect all.Success? && |all.value| == 4, all;
    all := Archive.Unpack(bytes.value, 250_000);
    expect all == Failure(Tar.TooMuch);
  }

  method {:test} SaysWhichNameCannotBe() decreases * {
    var folder := Scratch("odd");
    Shell(folder, "mkdir in && touch 'in/a\\b'");
    var created := Archive.Create(Path.Join(folder, "odd.zip"), Path.Join(folder, "in"));
    expect created == Failure("a name like this cannot be used on every system: a\\b"), created;
    var nothing := Archive.Unpack([]);
    expect nothing == Failure(Tar.NoTar);
  }

  // Many entries of the list with the same packed bytes: little to read, and long to unpack.
  method {:test} UnpacksEachByteOnce() {
    var packed := Archive.Pack([Tar.File("a", seq(3000, i requires 0 <= i => (i * i * i % 65537 / 256 % 256) as uint8))], Archive.Zip);
    expect packed.Success? && |packed.value| > 22;
    var zip := packed.value;
    var end := |zip| - 22;
    expect zip[end] == 0x50;
    var at := Archive.U32(zip, end + 16);
    expect at <= end;
    var one := zip[at..end];
    var many: seq<uint8> := [];
    for i := 0 to 20 { many := many + one; }
    var again := Archive.Unpack(zip[..at] + many + [0x50, 0x4b, 5, 6, 0, 0, 0, 0, 20, 0, 20, 0] + Archive.Le32(|many|) + Archive.Le32(at) + [0, 0]);
    expect at > 2000 && again == Failure(Archive.Damaged);
  }

  method {:test} HasTheUsualSum() {
    var sum := Compress.Crc32(Utf8.Encode("123456789"));
    expect sum == 0xCBF43926;
  }

  // ---------------------------------------------------------------- files, caches, waiting, zones

  method {:test} FindsFilesBelow() {
    var folder := Scratch("below");
    var names := ["b.md", "a.dfy", "x/c.dfy", "x/y/d.md"];
    for i := 0 to |names| { Write(Path.Join(folder, names[i]), ""); }
    var linked := Process.Run("ln", ["-s", folder, Path.Join(folder, "again")], Process.Defaults);
    var all := Files.Below(folder);
    expect all == Success(["a.dfy", "again", "b.md", "x/c.dfy", "x/y/d.md"]), all;
    var some := Files.Below(folder, "**/*.{dfy,md}");
    expect some == Success(["a.dfy", "b.md", "x/c.dfy", "x/y/d.md"]);
    some := Files.Below(folder, "*/*.dfy");
    expect some == Success(["x/c.dfy"]);
    var none := Files.Below(Path.Join(folder, "none"));
    expect none.Failure? && none.error.NotFound?;
  }

  // Nothing is missing without a word.
  method {:test} SaysWhichFoldersAreClosed() {
    var folder := Scratch("closed");
    var names := ["a.md", "x/b.md", "x/z/deep/c.md", "y/d.md"];
    for i := 0 to |names| { Write(Path.Join(folder, names[i]), ""); }
    Shell(folder, "chmod 000 x/z y");
    var list := Files.List(Path.Join(folder, "y"));
    var all := Files.Below(folder);
    var some := Files.Below(folder, "*.md");
    var found := Files.Reachable(folder);
    var fewer := Files.Reachable(folder, "*.md");
    var none := Files.Reachable(Path.Join(folder, "y"));
    Shell(folder, "chmod 755 x/z y");
    if list.Success? {   // the administrator may look into everything
      expect all == Success(names) && found == Success(Files.Found(names, []));
    } else {
      expect all == Failure(Files.PermissionDenied(Path.Join(folder, "x/z"))) && some == all, (all, some);
      expect found == Success(Files.Found(["a.md", "x/b.md"], ["x/z", "y"])), found;
      expect fewer == Success(Files.Found(["a.md"], ["x/z", "y"])), fewer;
      expect none == Failure(Files.PermissionDenied(Path.Join(folder, "y"))), none;
    }
    var after := Files.Below(folder);
    expect after == Success(names), after;
  }

  method {:test} CachesForget() {
    var cache := Caches.Create<string, nat>(100, 60_000);
    cache.Put("a", 1);
    var a := cache.Get("a");
    var b := cache.Get("b");
    expect a == Some(1) && b == None;
    cache.Forget("a");
    a := cache.Get("a");
    expect a == None;
    var short := Caches.Create<string, nat>(100, 20);
    short.Put("a", 1);
    Clock.Sleep(40);
    a := short.Get("a");
    expect a == None;
  }

  method {:test} WaitsLonger() {
    expect Retry.Pause(0) == 100 && Retry.Pause(3) == 800 && Retry.Pause(20) == 10_000 && Retry.Pause(1_000_000, 0) == 0;
    var start := Clock.Monotonic();
    Retry.Wait(2, 5);
    var end := Clock.Monotonic();
    expect Clock.MillisecondsBetween(start, end) >= 9;
  }

  method {:test} FindsZones() {
    var utc := Zones.Load("UTC");
    if utc.Success? {
      var madrid := Zones.Load("Europe/Madrid");
      expect madrid.Success?;
      expect madrid.value.Format(Date.ParseUnix("2026-07-01T12:00:00Z").GetOr(0)) == "2026-07-01T14:00:00+02:00";
      expect madrid.value.Format(Date.ParseUnix("1977-07-01T12:00:00Z").GetOr(0)) == "1977-07-01T14:00:00+02:00";
    }
    var names := ["../../etc/passwd", "/etc/passwd", "Europe/Nowhere", "", "Europe"];
    for i := 0 to |names| { var none := Zones.Load(names[i]); expect none.Failure?, names[i]; }
    var here := Zones.Here();
    expect here.Local(0).Valid();
  }
}
