// Plus.Archive: .zip, .tar and .tar.gz files.
//
//   Archive.Create("notes.zip", "notes");                      // from a folder, or from one file
//   Archive.Extract("notes.zip", "out");                       // below a folder
//   var entries := Archive.Unpack(bytes);                      // in memory: the names, the bytes, the times
//   var bytes := Archive.Pack([Archive.File("a.txt", text)], Archive.Zip);
//
// Archives from strangers are safe to unpack: no name leads out of the folder (Unpack ensures it), links are not made, and there is a limit
// for how large the content can get. All of it is in memory at once, so this is for hundreds of megabytes and not for more.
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
        var there := Files.About(path);
        // What is there goes away, as writing into it would also change its other names, and wait for ever if it is a pipe.
        if there.Success? && (there.value.link.Some? || !there.value.isDirectory) {
          var gone := Files.Delete(path);
          if gone.Failure? { return Failure(path + " cannot be replaced"); }
        }
        var written := Files.WriteBytes(path, entry.bytes);
        if written.Failure? { return Failure(path + " cannot be written"); }
        if entry.isExecutable { var _ := Files.SetExecutable(path, true); }
        if entry.modified > 0 { var _ := Files.SetModified(path, entry.modified * 1000); }
      }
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
