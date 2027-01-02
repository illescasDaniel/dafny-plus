// Plus.Archive: .zip, .tar and .tar.gz files.
//
//   Archive.Create("notes.zip", "notes");                      // from a folder, or from one file
//   Archive.Extract("notes.zip", "out");                       // below a folder
//   var entries := Archive.Unpack(bytes);                      // in memory: the names, the bytes, the times
//   var bytes := Archive.Pack([Archive.File("a.txt", text)], Archive.Zip);
//
//   var zip := Archive.CreateZip("big.zip");                   // piece by piece, of any size: see AddEntry
//
// Archives from strangers are safe to unpack: no name leads out of the folder (Unpack ensures it), links are not made, and there is a limit
// for how large the content can get. All of it is in memory at once, so this is for hundreds of megabytes and not for more; but for ExtractSome, which takes single files
// out of a .tar of any size, also a compressed one, and ZipWriter, which writes a .zip of any size (ArchiveExterns.cs).
module Plus.Archive {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Clock
  import Compress
  import Date
  import Files
  import Path
  import Env
  import Tar
  import Text
  import Utf8

  datatype Kind = Zip | TarGz | PlainTar

  type Entry = Tar.Entry

  // A file with this text.
  function File(name: string, text: string): Entry { Tar.File(name, Utf8.Encode(text)) }

  const UsualLimit: nat := 1_000_000_000

  // By the name of the file.
  function KindOf(path: string): Option<Kind> {
    var name := Text.ToLowerAscii(path);
    if EndsWith(name, ".zip") then Some(Zip) else if EndsWith(name, ".tar.gz") || EndsWith(name, ".tgz") then Some(TarGz) else if EndsWith(name, ".tar") then Some(PlainTar) else None
  }

  predicate EndsWith(text: string, end: string) { |text| >= |end| && text[|text| - |end|..] == end }

  // ---------------------------------------------------------------- in memory

  method Pack(entries: seq<Entry>, kind: Kind) returns (r: Result<seq<uint8>, string>) {
    match kind
    case PlainTar => return Success(Tar.Write(entries));
    case TarGz => var bytes := Compress.Compress(Tar.Write(entries), Compress.Gzip); return Success(bytes);
    case Zip => r := WriteZip(entries);
  }

  // Which kind it is can be seen at its first bytes. `limit`: how much there can be in it, unpacked.
  method Unpack(bytes: seq<uint8>, limit: nat := UsualLimit) returns (r: Result<seq<Entry>, string>)
    ensures r.Success? ==> forall e <- r.value :: Tar.IsSafe(e.name)
  {
    // "PK" alone can also begin the name of a file in a tar.
    if |bytes| >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b && (bytes[2], bytes[3]) in [(3, 4), (5, 6), (7, 8)] { r := ReadZip(bytes, limit); return; }
    if |bytes| >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b {
      var tar := Compress.Decompress(bytes, Compress.Gzip, limit);
      match tar
      case Success(all) => return Tar.Read(all, limit);
      case Failure(error) => return Failure(Why(error));
    }
    if |bytes| > limit { return Failure(Why(Compress.TooLarge(limit))); }
    return Tar.Read(bytes, limit);
  }

  function Why(error: Compress.Error): string {
    match error case TooLarge(_) => Tar.TooMuch case NotValid(_) => "the archive is damaged"
  }

  // ---------------------------------------------------------------- files

  // All that is in the folder, with names that begin inside of it. Links are kept as links; pipes, sockets and devices are passed over, and
  // so is the file `without`. For one file: that one.
  method OfFolder(folder: string, without: string := "") returns (r: Result<seq<Entry>, string>)
    ensures r.Success? ==> forall e <- r.value :: Tar.IsSafe(e.name)
    decreases *
  {
    var about := Files.About(folder);
    if about.Failure? { return Failure(folder + " is not there"); }
    if about.value.isOther { return Failure(folder + " is no file and no folder"); }
    if !about.value.isDirectory { var entry :- OfFile(folder, Path.FileName(folder), about.value); return Success([entry]); }
    var here := Env.CurrentDirectory();
    var skipped := if without == "" then "" else Whole(here.GetOr("/"), without);
    var entries: seq<Entry> := [];
    var left := [""];
    while left != []
      invariant forall e <- entries :: Tar.IsSafe(e.name)
      decreases *
    {
      var inside := left[0];
      left := left[1..];
      var names := Files.List(Path.Join(folder, inside));
      if names.Failure? { return Failure(Path.Join(folder, inside) + " cannot be read"); }
      for i := 0 to |names.value|
        invariant forall e <- entries :: Tar.IsSafe(e.name)
      {
        var name := Path.Join(inside, names.value[i]);
        var path := Path.Join(folder, name);
        var info := Files.About(path);
        if info.Failure? { return Failure(path + " cannot be read"); }
        if info.value.isOther || (skipped != "" && !info.value.isDirectory && Whole(here.GetOr("/"), path) == skipped) { continue; }
        if !Tar.IsSafe(name) { return Failure(NotUsable(name)); }
        if info.value.link.None? && info.value.isDirectory { entries := entries + [Tar.Folder(name, Seconds(info.value.modified))]; left := left + [name]; }
        else { var entry :- OfFile(path, name, info.value); entries := entries + [entry]; }
      }
    }
    return Success(entries);
  }

  function NotUsable(name: string): string { "a name like this cannot be used on every system: " + Text.Printable(name) }

  // The path from the root, without "." and "..".
  function Whole(here: string, path: string): string { Resolved(Text.Split(Path.Join(here, path), '/'), []) }

  function Resolved(parts: seq<string>, done: seq<string>): string
    decreases |parts|
  {
    if parts == [] then Text.Join(done, "/")
    else Resolved(parts[1..], if parts[0] == "" || parts[0] == "." then done else if parts[0] == ".." then (if done == [] then [] else done[..|done| - 1]) else done + [parts[0]])
  }

  function Seconds(milliseconds: int): nat { if milliseconds < 0 then 0 else milliseconds / 1000 }

  method OfFile(path: string, name: string, info: Files.Info) returns (r: Result<Entry, string>)
    ensures r.Success? ==> Tar.IsSafe(r.value.name)
  {
    if !Tar.IsSafe(name) { return Failure(NotUsable(name)); }
    if info.link.Some? { return Success(Tar.Link(name, info.link.value, Seconds(info.modified))); }
    var bytes := Files.ReadBytes(path);
    if bytes.Failure? { return Failure(path + " cannot be read"); }
    return Success(Tar.File(name, bytes.value, Seconds(info.modified), info.isExecutable));
  }

  // Writes all of it below the folder, which is made when it is missing. Files that are there already are replaced. A link in the archive can
  // lead anywhere, so it is refused, before anything is written, or passed over with withoutLinks. Links that are in the folder already are not
  // followed: a file replaces them, and nothing is written below them.
  method ToFolder(entries: seq<Entry>, folder: string, withoutLinks: bool := false) returns (r: Result<(), string>)
    requires forall e <- entries :: Tar.IsSafe(e.name)
  {
    for i := 0 to |entries| {
      if entries[i].Link? && !withoutLinks { return Failure("the archive has a link, which can lead anywhere: " + Text.Printable(entries[i].name)); }
    }
    var made := Files.CreateDirectory(folder);
    if made.Failure? { return Failure(folder + " cannot be made"); }
    var last := "";
    for i := 0 to |entries| {
      var entry := entries[i];
      if entry.Link? { continue; }
      var path := Path.Join(folder, entry.name);
      var inside := if entry.Folder? then entry.name else Path.Parent(entry.name).GetOr("");
      if inside != last {
        var _ :- MakeFolders(folder, Text.Split(inside, '/'));
        last := inside;
      }
      if entry.File? {
        var _ :- WithoutOld(path);
        var written := Files.WriteBytes(path, entry.bytes);
        if written.Failure? { return Failure(path + " cannot be written"); }
        if entry.isExecutable { var _ := Files.SetExecutable(path, true); }
        if entry.modified > 0 { var _ := Files.SetModified(path, entry.modified * 1000); }
      }
    }
    return Success(());
  }

  method ReadyFor(folder: string, file: string) returns (r: Result<(), string>) {
    var made := Files.CreateDirectory(folder);
    if made.Failure? { return Failure(folder + " cannot be made"); }
    var inside := Path.Parent(file).GetOr("");
    if inside != "" { var _ :- MakeFolders(folder, Text.Split(inside, '/')); }
    r := WithoutOld(Path.Join(folder, file));
  }

  // What is there goes away, as writing into it would also change its other names, and wait for ever if it is a pipe.
  method WithoutOld(path: string) returns (r: Result<(), string>) {
    var there := Files.About(path);
    if there.Success? && (there.value.link.Some? || !there.value.isDirectory) {
      var gone := Files.Delete(path);
      if gone.Failure? { return Failure(path + " cannot be replaced"); }
    }
    return Success(());
  }

  method MakeFolders(folder: string, parts: seq<string>) returns (r: Result<(), string>) {
    var path := folder;
    for i := 0 to |parts| {
      path := Path.Join(path, parts[i]);
      var there := Files.About(path);
      if there.Success? && there.value.link.Some? { return Failure(path + " is a link, which can lead out of the folder"); }
      if there.Success? && there.value.isDirectory { continue; }
      var made := Files.CreateDirectory(path);
      if made.Failure? { return Failure(path + " cannot be made"); }
    }
    return Success(());
  }

  // `path` ends with .zip, .tar.gz, .tgz or .tar.
  method Create(path: string, folder: string) returns (r: Result<(), string>)
    decreases *
  {
    var kind := KindOf(path);
    if kind.None? { return Failure("the name of an archive ends with .zip, .tar.gz, .tgz or .tar: " + path); }
    var entries :- OfFolder(folder, path);   // an archive from before can be in there
    var bytes :- Pack(entries, kind.value);
    var written := Files.WriteBytes(path, bytes);
    return if written.Success? then Success(()) else Failure(path + " cannot be written");
  }

  method Extract(path: string, folder: string, limit: nat := UsualLimit, withoutLinks: bool := false) returns (r: Result<(), string>) {
    var bytes := Files.ReadBytes(path);
    if bytes.Failure? { return Failure(path + " cannot be read"); }
    var entries :- Unpack(bytes.value, limit);
    r := ToFolder(entries, folder, withoutLinks);
  }

  // ---------------------------------------------------------------- a .zip written piece by piece

  // A .zip file on the disk that grows entry by entry, of any size and with any number of entries (zip64). Obtained from CreateZip. Use it from one thread at a time.
  // Close or Discard it: the file of one that the program forgets is no zip.
  class {:extern "ZipWriter"} ZipWriter {
    method {:extern "Begin"} BeginRaw(name: string, hasTime: bool, milliseconds: int, compressed: bool) returns (r: Result<Files.Writer, Files.Error>)

    // Writes what is still missing, and closes the file. When that fails, or an entry could not be written, the file is deleted. Closing twice is not an error.
    method {:extern "Close"} Close() returns (r: Result<(), Files.Error>)

    // Gives up: the file is deleted. Nothing happens after Close.
    method {:extern "Discard"} Discard()
  }

  // AlreadyExists when something is at `path`: nothing is replaced.
  method {:extern "Plus.ArchiveExterns", "CreateZip"} CreateZip(path: string) returns (r: Result<ZipWriter, Files.Error>)

  // Begins the next file in the zip, and gives the writer for what is in it: Files.Pump, Write or WriteBytes, and then Close. The entry before it ends here at the latest.
  // modified: milliseconds since 1970, as Files.About says; None: now. compressed: deflate, or else the bytes as they are, for what is compressed already.
  // A name that Tar.IsSafe refuses, such as "../a" or "/a", is InvalidPath. The same name twice makes two entries.
  method AddEntry(zip: ZipWriter, name: string, modified: Option<int> := None, compressed: bool := true) returns (r: Result<Files.Writer, Files.Error>)
    ensures r.Success? ==> Tar.IsSafe(name)
  {
    if !Tar.IsSafe(name) { return Failure(Files.InvalidPath(name)); }
    r := zip.BeginRaw(name, modified.Some?, modified.GetOr(0), compressed);
  }

  // ---------------------------------------------------------------- single files of large archives

  // name: in the archive. file: below the folder.
  datatype Written = Written(name: string, file: string, size: nat)

  // The names and other things that stand in front of a file take so many bytes at most.
  const MostAbout: nat := 0x1_0000

  // Goes through a .tar from its beginning to its end, and writes only the files that are wanted. No more than a piece of it is in memory at any time. The bytes come from Files.OpenBytes,
  // or unpacked from Compress.Open and Zstd.Open; the caller closes that.
  //
  // wanted: for the name of a file in the archive, such as "notes/a.txt", its name below the folder; or None, and it is passed over. limit: how many bytes the whole archive has at most,
  // unpacked, with all that is passed over. mostOfFile: how many one wanted file has at most.
  //
  // It is a Failure when the archive has anything but files and folders, or a name that is not safe, also among what nobody wants; when it is damaged at any place, also behind the last file that
  // is wanted; and when two files are for the same place. What it has written is deleted then, but for new folders. What is there already is replaced, as in ToFolder.
  method ExtractSome(from: Files.ByteReader, folder: string, wanted: string -> Option<string>, limit: nat := UsualLimit, mostOfFile: nat := UsualLimit)
    returns (r: Result<seq<Written>, string>)
    ensures r.Success? ==> IsExtracted(r.value, wanted, limit)
    ensures r.Success? ==> forall w <- r.value :: Tar.IsSafe(w.name) && Tar.IsSafe(w.file) && w.size <= mostOfFile
    decreases *
  {
    var source := new Source(from, limit);
    var written;
    ghost var entries;
    r, written, entries := GoThrough(source, folder, wanted, mostOfFile);
    if r.Success? { assert IsRead(source.all, entries, limit); return; }
    for i := 0 to |written| { var _ := Files.Delete(Path.Join(folder, written[i].file)); }
  }

  // There is an archive of this size in which Tar.Read finds entries, and these are those of them that are wanted, in this order.
  ghost predicate IsExtracted(written: seq<Written>, wanted: string -> Option<string>, limit: nat) {
    exists bytes: seq<uint8>, entries: seq<Entry> :: IsRead(bytes, entries, limit) && written == Taken(entries, wanted)
  }

  ghost predicate IsRead(bytes: seq<uint8>, entries: seq<Entry>, limit: nat) { |bytes| <= limit && Tar.Read(bytes, limit) == Success(entries) }

  ghost function Taken(entries: seq<Entry>, wanted: string -> Option<string>): seq<Written> {
    if |entries| == 0 then []
    else
      var last := entries[|entries| - 1];
      Taken(entries[..|entries| - 1], wanted) + if last.File? && wanted(last.name).Some? then [Written(last.name, wanted(last.name).value, |last.bytes|)] else []
  }

  // The bytes of a reader, in pieces as they are needed.
  class Source {
    const from: Files.ByteReader
    const limit: nat
    var have: seq<uint8>       // read, and not taken yet
    var count: nat             // how many were read
    ghost var all: seq<uint8>  // those that were taken

    ghost predicate Valid()
      reads this
    { count == |all| + |have| <= limit }

    constructor (from: Files.ByteReader, limit: nat)
      ensures Valid() && all == [] && this.limit == limit
    { this.from, this.limit, have, count, all := from, limit, [], 0, []; }

    // The next bytes: at least one, and at most `most`. [] at the end.
    method Some(most: nat) returns (r: Result<seq<uint8>, string>)
      requires Valid() && most > 0
      modifies this
      ensures Valid() && (r.Success? ==> |r.value| <= most && all == old(all) + r.value)
      ensures r.Failure? ==> all == old(all)
    {
      if |have| == 0 {
        var read := from.Read();
        if read.Failure? { return Failure(Files.Describe(read.error)); }
        if |read.value| > limit - count { return Failure(Tar.TooMuch); }
        have, count := read.value, count + |read.value|;
      }
      var n := if |have| < most then |have| else most;
      assert have == have[..n] + have[n..];
      r := Success(have[..n]);
      all, have := all + have[..n], have[n..];
    }

    // So many bytes, or Tar.Short.
    method Exactly(n: nat) returns (r: Result<seq<uint8>, string>)
      requires Valid()
      modifies this
      ensures Valid() && (r.Success? ==> |r.value| == n && all == old(all) + r.value)
    {
      var bytes: seq<uint8> := [];
      while |bytes| < n
        invariant Valid() && |bytes| <= n && all == old(all) + bytes
        decreases n - |bytes|
      {
        var more :- Some(n - |bytes|);
        if |more| == 0 { return Failure(Tar.Short); }
        bytes := bytes + more;
      }
      return Success(bytes);
    }

    // So many bytes to the end of this file, or to nowhere.
    method Copy(n: nat, to: Option<Files.Writer>) returns (r: Result<(), string>, ghost bytes: seq<uint8>)
      requires Valid()
      modifies this
      ensures Valid() && (r.Success? ==> |bytes| == n && all == old(all) + bytes)
    {
      bytes := [];
      var left: nat := n;
      while left > 0
        invariant Valid() && |bytes| + left == n && all == old(all) + bytes
      {
        var more := Some(left);
        if more.Failure? { return Failure(more.error), bytes; }
        if |more.value| == 0 { return Failure(Tar.Short), bytes; }
        if to.Some? {
          var put := to.value.WriteBytes(more.value);
          if put.Failure? { return Failure(Files.Describe(put.error)), bytes; }
        }
        bytes := bytes + more.value;
        left := left - |more.value|;
      }
      return Success(()), bytes;
    }
  }

  // written: what there is on the disk, also when this fails.
  method GoThrough(source: Source, folder: string, wanted: string -> Option<string>, mostOfFile: nat)
    returns (r: Result<seq<Written>, string>, written: seq<Written>, ghost entries: seq<Entry>)
    requires source.Valid() && source.all == []
    modifies source
    ensures source.Valid()
    ensures r.Success? ==> Tar.Read(source.all, source.limit) == Success(entries) && r.value == written == Taken(entries, wanted)
    ensures AreSafe(written, mostOfFile)
    decreases *
  {
    written, entries := [], [];
    var more := Tar.More();
    var places: set<string> := {};
    ghost var files: map<string, Entry> := map[];
    Tar.FollowsAtFirst();
    while true
      invariant source.Valid() && Tar.Follows(source.all, more, entries, files)
      invariant written == Taken(entries, wanted) && AreSafe(written, mostOfFile)
      decreases *
    {
      ghost var before := source.all;
      var first := source.count == 0;
      var block := source.Exactly(Tar.Block);
      if block.Failure? { return Failure(if first && block.error == Tar.Short then Tar.NoTar else block.error), written, entries; }
      if Tar.IsEnd(block.value) {
        ghost var rest;
        r, rest := ToItsEnd(source);
        if r.Failure? { return r, written, entries; }
        Tar.FollowsToTheEnd(before, more, entries, files, block.value, rest, source.limit);
        return Success(written), written, entries;
      }
      var head := Tar.HeadOf(block.value);
      if head.Failure? { return Failure(head.error), written, entries; }
      var step, saved, data, zeros := OneStep(source, folder, wanted, mostOfFile, head.value, more, places);
      written := written + saved;
      if step.Failure? { return Failure(step.error), written, entries; }
      assert source.all == before + block.value + data + zeros;
      Tar.FollowsStep(before, more, entries, files, block.value, data, zeros);
      ghost var full := Tar.FullStep(step.value, data);
      TakenAfter(entries, full, wanted);
      entries, files, more := Tar.DoneAfter(entries, full), Tar.FilesAfter(files, full), Tar.MoreAfter(step.value);
      if |saved| > 0 { places := places + {saved[0].file}; }
    }
  }

  ghost predicate AreSafe(written: seq<Written>, mostOfFile: nat) { forall w <- written :: Tar.IsSafe(w.name) && Tar.IsSafe(w.file) && w.size <= mostOfFile }

  // What is behind this head, to the next one: said about the next file, written, or passed over. saved: what is on the disk of it, also when this fails.
  method OneStep(source: Source, folder: string, wanted: string -> Option<string>, mostOfFile: nat, head: Tar.Head, more: Tar.More, places: set<string>)
    returns (step: Result<Tar.Step, string>, saved: seq<Written>, ghost data: seq<uint8>, ghost zeros: seq<uint8>)
    requires source.Valid()
    modifies source
    ensures source.Valid() && AreSafe(saved, mostOfFile)
    ensures step.Success? ==> |data| == Tar.SizeOf(head, more) && |zeros| == Tar.Fill(|data|) && source.all == old(source.all) + data + zeros
    ensures step.Success? ==> Tar.BlockStep(head, more, data) == step && saved == OfStep(step.value, wanted, |data|)
  {
    saved, data, zeros := [], [], [];
    var size := Tar.SizeOf(head, more);
    if Tar.IsAbout(head.kind) {
      if size > MostAbout { return Failure("the archive says too much about a file"), saved, data, zeros; }
      var about := source.Exactly(size);
      if about.Failure? { return Failure(about.error), saved, data, zeros; }
      data := about.value;
      step := Tar.BlockStep(head, more, about.value);
      if step.Failure? { return; }
    } else {
      step := Tar.BlockStep(head, more, []);
      if step.Failure? { return; }
      var place := if step.value.Found? && step.value.entry.File? then wanted(step.value.entry.name) else None;
      var done;
      if place.None? { done, data := source.Copy(size, None); }
      else { done, saved, data := Keep(source, folder, mostOfFile, step.value.entry, place.value, size, places); }
      if done.Failure? { return Failure(done.error), saved, data, zeros; }
    }
    var fill := source.Exactly(Tar.Fill(size));
    if fill.Failure? { return Failure(fill.error), saved, data, zeros; }
    zeros := fill.value;
  }

  // Writes the next `size` bytes as this file.
  method Keep(source: Source, folder: string, mostOfFile: nat, entry: Entry, file: string, size: nat, places: set<string>)
    returns (r: Result<(), string>, saved: seq<Written>, ghost data: seq<uint8>)
    requires source.Valid() && entry.File? && Tar.IsSafe(entry.name)
    modifies source
    ensures source.Valid() && AreSafe(saved, mostOfFile)
    ensures r.Success? ==> |data| == size && source.all == old(source.all) + data && saved == [Written(entry.name, file, size)]
  {
    saved, data := [], [];
    if !Tar.IsSafe(file) { return Failure(NotUsable(file)), saved, data; }
    if file in places { return Failure("the archive has a file twice: " + Text.Printable(entry.name)), saved, data; }
    if size > mostOfFile { return Failure("a file in the archive is larger than the limit: " + Text.Printable(entry.name)), saved, data; }
    var isThere;
    r, isThere, data := Save(source, folder, file, size, entry);
    if r.Success? || isThere { saved := [Written(entry.name, file, size)]; }
  }

  // What is written of it.
  ghost function OfStep(step: Tar.Step, wanted: string -> Option<string>, size: nat): seq<Written> {
    if step.Found? && step.entry.File? && wanted(step.entry.name).Some? then [Written(step.entry.name, wanted(step.entry.name).value, size)] else []
  }

  lemma TakenAfter(entries: seq<Entry>, full: Tar.Step, wanted: string -> Option<string>)
    ensures Taken(Tar.DoneAfter(entries, full), wanted) == Taken(entries, wanted) + OfStep(full, wanted, if full.Found? && full.entry.File? then |full.entry.bytes| else 0)
  {
    if full.Found? { assert (entries + [full.entry])[..|entries|] == entries; }
  }

  // What is behind the end of an archive counts too, and the sums of the compressed formats are there.
  method ToItsEnd(source: Source) returns (r: Result<seq<Written>, string>, ghost rest: seq<uint8>)
    requires source.Valid()
    modifies source
    ensures source.Valid() && (r.Success? ==> source.all == old(source.all) + rest)
    decreases *
  {
    rest := [];
    while true
      invariant source.Valid() && source.all == old(source.all) + rest
      decreases *
    {
      var more := source.Some(0x1_0000);
      if more.Failure? { return Failure(more.error), rest; }
      if |more.value| == 0 { return Success([]), rest; }
      rest := rest + more.value;
    }
  }

  // isThere: whether it made the file, which then has to be deleted when something fails.
  method Save(source: Source, folder: string, file: string, size: nat, entry: Entry) returns (r: Result<(), string>, isThere: bool, ghost bytes: seq<uint8>)
    requires source.Valid() && Tar.IsSafe(file) && entry.File?
    modifies source
    ensures source.Valid() && (r.Success? ==> |bytes| == size && source.all == old(source.all) + bytes)
  {
    bytes, isThere := [], false;
    var path := Path.Join(folder, file);
    r := ReadyFor(folder, file);
    if r.Failure? { return; }
    var out := Files.OpenWrite(path);
    if out.Failure? { return Failure(path + " cannot be written"), false, bytes; }
    isThere := true;
    r, bytes := source.Copy(size, Some(out.value));
    var closed := out.value.Close();
    if r.Failure? { return; }
    if closed.Failure? { return Failure(path + " cannot be written"), true, bytes; }
    if entry.isExecutable { var _ := Files.SetExecutable(path, true); }
    if entry.modified > 0 { var _ := Files.SetModified(path, entry.modified * 1000); }
  }

  // ---------------------------------------------------------------- zip: writing

  function Le16(n: nat): (r: seq<uint8>)
    ensures |r| == 2
  { [(n % 256) as uint8, (n / 256 % 256) as uint8] }

  function Le32(n: nat): (r: seq<uint8>)
    ensures |r| == 4
  { Le16(n % 0x1_0000) + Le16(n / 0x1_0000) }

  function U16(bytes: seq<uint8>, i: nat): nat
    requires i + 2 <= |bytes|
  { bytes[i] as nat + 256 * bytes[i + 1] as nat }

  function U32(bytes: seq<uint8>, i: nat): nat
    requires i + 4 <= |bytes|
  { U16(bytes, i) + 0x1_0000 * U16(bytes, i + 2) }

  lemma U32OfLe32(n: nat)
    requires n < 0x1_0000_0000
    ensures U32(Le32(n), 0) == n
  {}

  // The day and the time of day in two times 16 bits, as DOS had them: from 1980 to 2107, in steps of two seconds.
  function DosTime(seconds: nat): nat {
    var t := Date.OfUnixMilliseconds(seconds * 1000);
    if !(1980 <= t.date.year <= 2107) then 0x21_0000
    else ((t.date.year - 1980) * 512 + t.date.month * 32 + t.date.day) * 0x1_0000 + (t.hour * 2048 + t.minute * 32 + t.second / 2)
  }

  function OfDosTime(day: nat, time: nat): nat {
    var t := Date.DateTime(Date.Date(1980 + day / 512, day / 32 % 16, day % 32), time / 2048, time / 32 % 64, time % 32 * 2, 0);
    if t.Valid() then (var ms := Date.ToUnixMilliseconds(t); if ms < 0 then 0 else ms / 1000) else 0
  }

  // What both headers of an entry say: how it is packed, when it was changed, its sum, and its sizes.
  function Common(method_: nat, modified: nat, sum: seq<uint8>, packed: nat, size: nat, name: nat): seq<uint8> {
    // 20: what it takes to unpack it. 0x800: names are UTF-8.
    Le16(20) + Le16(0x800) + Le16(method_) + Le32(DosTime(modified)) + sum + Le32(packed) + Le32(size) + Le16(name)
  }

  // The time once more, in seconds since 1970.
  function TimeField(modified: nat): seq<uint8> { [0x55, 0x54, 5, 0, 1] + Le32(modified) }

  method WriteZip(entries: seq<Entry>) returns (r: Result<seq<uint8>, string>) {
    if |entries| >= 0xffff { return Failure("a zip archive has at most 65,534 entries"); }
    var out := new Buffer<uint8>(4096);
    var list := new Buffer<uint8>(4096);
    var at: nat := 0;
    for i := 0 to |entries|
      invariant out.Valid() && list.Valid() && fresh(out.Own()) && fresh(list.Own()) && out.Own() !! list.Own()
    {
      var entry := entries[i];
      var name := Utf8.Encode(if entry.Folder? then entry.name + "/" else entry.name);
      var data := match entry case File(_, bytes, _, _) => bytes case Link(_, target, _) => Utf8.Encode(target) case Folder(_, _) => [];
      var modified := if entry.modified < 0x8000_0000 then entry.modified else 0;
      if |name| > 0xffff || |data| >= 0xffff_ffff || at >= 0xffff_ffff { return Failure("this is too large for a zip archive: " + entry.name); }
      var packed, sum := Deflated(data);
      var isPacked := |packed| < |data|;
      var body := if isPacked then packed else data;
      var both := Common(if isPacked then 8 else 0, modified, sum, |body|, |data|, |name|);
      var head := [0x50, 0x4b, 3, 4] + both + Le16(9) + name + TimeField(modified);
      out.PutAll(head);
      out.PutAll(body);
      // Unix writes what kind of file it is, and who may do what with it, in the upper half of 32 bits.
      var mode := match entry case File(_, _, _, isExecutable) => if isExecutable then 0x81ed else 0x81a4 case Folder(_, _) => 0x41ed case Link(_, _, _) => 0xa1ff;
      list.PutAll([0x50, 0x4b, 1, 2] + Le16(3 * 256 + 20) + both + Le16(9) + Le16(0) + Le16(0) + Le16(0) + (Le16(if entry.Folder? then 16 else 0) + Le16(mode)) + Le32(at) + name + TimeField(modified));
      at := at + |head| + |body|;
    }
    var directory := list.Contents();
    if at >= 0xffff_ffff { return Failure("this is too large for a zip archive"); }
    out.PutAll(directory);
    out.PutAll([0x50, 0x4b, 5, 6] + Le16(0) + Le16(0) + Le16(|entries|) + Le16(|entries|) + Le32(|directory|) + Le32(at) + Le16(0));
    var all := out.Contents();
    return Success(all);
  }

  // A .gz file is ten bytes, what zip wants, the sum of the content, and its length.
  method Deflated(data: seq<uint8>) returns (packed: seq<uint8>, sum: seq<uint8>) {
    if data == [] { return [], Le32(0); }
    var gz := Compress.Compress(data, Compress.Gzip);
    if |gz| < 18 { return data, Le32(0); }   // does not happen
    return gz[10..|gz| - 8], gz[|gz| - 8..|gz| - 4];
  }

  // ---------------------------------------------------------------- zip: reading

  const Damaged := "the archive is damaged"

  // An archive ends with where its list of entries is, and a comment of up to 65,535 bytes.
  function EndOf(bytes: seq<uint8>, i: nat, left: nat): (r: Option<nat>)
    requires i + 22 <= |bytes|
    ensures r.Some? ==> r.value + 22 <= |bytes|
    decreases i
  {
    if bytes[i] == 0x50 && bytes[i + 1] == 0x4b && bytes[i + 2] == 5 && bytes[i + 3] == 6 then Some(i)
    else if i == 0 || left == 0 then None else EndOf(bytes, i - 1, left - 1)
  }

  method ReadZip(bytes: seq<uint8>, limit: nat) returns (r: Result<seq<Entry>, string>)
    ensures r.Success? ==> forall e <- r.value :: Tar.IsSafe(e.name)
  {
    if |bytes| < 22 { return Failure(Damaged); }
    var end := EndOf(bytes, |bytes| - 22, 0xffff);
    if end.None? { return Failure(Damaged); }
    var count, at: nat := U16(bytes, end.value + 10), U32(bytes, end.value + 16);
    if count == 0xffff || at == 0xffff_ffff { return Failure("the archive is in the format for more than 4 GB, which is not read here"); }
    if at + U32(bytes, end.value + 12) > |bytes| { return Failure(Damaged); }
    var until := at + U32(bytes, end.value + 12);
    var entries: seq<Entry> := [];
    // Each byte of the archive is unpacked for one entry only; small archives take long otherwise.
    var left, packed := limit, |bytes|;
    for i := 0 to count
      invariant forall e <- entries :: Tar.IsSafe(e.name)
    {
      if at + 46 > |bytes| || U32(bytes, at) != 0x0201_4b50 { return Failure(Damaged); }
      var name, extra, comment := U16(bytes, at + 28), U16(bytes, at + 30), U16(bytes, at + 32);
      var next := at + 46 + name + extra + comment;
      if next > |bytes| { return Failure(Damaged); }
      var said :- NameIn(bytes[at + 46..at + 46 + name], bytes[at + 9] as nat / 8 % 2 == 1);
      var safe := Tar.Normal(said);
      if safe.None? { return Failure(Tar.NotSafe(said)); }
      var mode := if bytes[at + 5] == 3 then U16(bytes, at + 40) else 0;
      var time := TimeIn(bytes[at + 46 + name..at + 46 + name + extra]);
      var modified := match time case Some(t) => t case None => OfDosTime(U16(bytes, at + 14), U16(bytes, at + 12));
      if safe.value != "" {
        if (said != "" && said[|said| - 1] == '/') || mode / 0x1000 == 4 { entries := entries + [Tar.Folder(safe.value, modified)]; }
        else {
          if U32(bytes, at + 20) > packed { return Failure(Damaged); }
          packed := packed - U32(bytes, at + 20);
          var data :- DataAt(bytes, at, left);
          left := left - |data|;
          entries := entries + [if mode / 0x1000 == 10 then Tar.Link(safe.value, Utf8.DecodeAll(data), modified) else Tar.File(safe.value, data, modified, mode / 64 % 2 == 1)];
        }
      }
      at := next;
    }
    return if at == until then Success(entries) else Failure(Damaged);
  }

  // A name is UTF-8 when the archive says so. Many programs write UTF-8 and do not say it; what is none is in the letters of the first PCs, code page 437, as the format has it.
  function NameIn(bytes: seq<uint8>, isUtf8: bool): Result<string, string> {
    match Utf8.Decode(bytes)
    case Success(name) => Success(name)
    case Failure(_) => if isUtf8 then Failure(Damaged) else Success(seq(|bytes|, i requires 0 <= i < |bytes| => if bytes[i] < 128 then bytes[i] as char else CodePage437[bytes[i] - 128]))
  }

  const CodePage437: string := "ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■\U{A0}"

  // The time that Unix programs add to an entry.
  function TimeIn(extra: seq<uint8>): Option<nat>
    decreases |extra|
  {
    if |extra| < 4 then None
    else
      var size := U16(extra, 2);
      if 4 + size > |extra| then None
      else if U16(extra, 0) == 0x5455 && size >= 5 && extra[4] % 2 == 1 then (var t := U32(extra, 5); if t < 0x8000_0000 then Some(t) else None)
      else TimeIn(extra[4 + size..])
  }

  // `at`: where the entry is in the list.
  method DataAt(bytes: seq<uint8>, at: nat, limit: nat) returns (r: Result<seq<uint8>, string>)
    requires at + 46 <= |bytes|
    ensures r.Success? ==> |r.value| <= limit
  {
    var flags, how, sum := U16(bytes, at + 8), U16(bytes, at + 10), bytes[at + 16..at + 20];
    var packed, size, start := U32(bytes, at + 20), U32(bytes, at + 24), U32(bytes, at + 42);
    if flags % 2 == 1 { return Failure("the archive is encrypted"); }
    if start + 30 > |bytes| || U32(bytes, start) != 0x0403_4b50 { return Failure(Damaged); }
    var from := start + 30 + U16(bytes, start + 26) + U16(bytes, start + 28);
    if from + packed > |bytes| { return Failure(Damaged); }
    if size > limit { return Failure(Why(Compress.TooLarge(limit))); }
    var body := bytes[from..from + packed];
    if how == 0 {
      if packed != size { return Failure(Damaged); }
      var real_ := Compress.Crc32(body);
      return if Le32(real_ as nat) == sum then Success(body) else Failure(Damaged);
    }
    if how != 8 { return Failure("the archive is packed in a way that is not known here"); }
    if packed == 0 && size == 0 { return if sum == Le32(0) then Success([]) else Failure(Damaged); }
    var data := Compress.Decompress([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 3] + body + sum + Le32(size), Compress.Gzip, size);
    match data
    case Success(all) => return if |all| == size then Success(all) else Failure(Damaged);
    case Failure(_) => return Failure(Damaged);
  }
}
