// Plus.Tar: files and folders in one sequence of bytes, as `tar` writes them. Pure, and verified: Read gives back what Write was given
// (lemma ReadWrite), and names never lead out of the folder that an archive is unpacked in (Read ensures it).
//
// With gzip around it, and with files on disk: Plus.Archive in plus-sys.
module Plus.Tar {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Text
  import Utf8

  datatype Entry =
    // modified: seconds since 1970.
    | File(name: string, bytes: seq<uint8>, modified: nat := 0, isExecutable: bool := false)
    | Folder(name: string, modified: nat := 0)
    // Another name for what is at `target`, which can be anywhere: think before following it.
    | Link(name: string, target: string, modified: nat := 0)

  // ---------------------------------------------------------------- names

  // "notes/2026/a.txt": below the folder where it is unpacked, on every system. Names with \ or C: are none on Linux either.
  predicate IsSafe(name: string) {
    && (forall part <- Text.Split(name, '/') :: part != "" && part != "." && part != "..")
    && !(name != "" && name[|name| - 1] == '/')   // the parts say so already; the solver does not see it
    && (forall c <- name :: c >= ' ' && c != '\\')
    && !(|name| >= 2 && name[1] == ':')
  }

  // Without "./" in front and "/" behind. "" is the folder itself; None is a name that leads somewhere else.
  function Normal(name: string): (r: Option<string>)
    ensures r.Some? ==> r.value == "" || IsSafe(r.value)
  {
    if IsSafe(name) then Some(name)
    else if "/" <= name then None
    else
      var parts := Text.Split(name, '/');
      var kept := Text.Join(Kept(parts), "/");
      if kept == "" || IsSafe(kept) then Some(kept) else None
  }

  // For a name without a Normal one.
  function NotSafe(name: string): string {
    if "/" <= name || ".." in Text.Split(name, '/') then "a name in the archive leads out of its folder: " + Text.Printable(name)
    else "a name in the archive cannot be used on every system: " + Text.Printable(name)
  }

  function Kept(parts: seq<string>): seq<string>
    decreases |parts|
  { if parts == [] then [] else (if parts[0] == "" || parts[0] == "." then [] else [parts[0]]) + Kept(parts[1..]) }

  // ---------------------------------------------------------------- writing

  const Block := 512

  function Zeros(n: nat): (r: seq<uint8>)
    ensures |r| == n
  { seq(n, i => 0) }

  // `n` in eight digits' numbers, as wide as this.
  function Octal(n: nat, width: nat): (r: seq<uint8>)
    ensures |r| == width && forall b <- r :: '0' as uint8 <= b <= '7' as uint8
  { if width == 0 then [] else Octal(n / 8, width - 1) + [('0' as nat + n % 8) as uint8] }

  function Padded(bytes: seq<uint8>, width: nat): (r: seq<uint8>)
    ensures |r| == width
  { if |bytes| >= width then bytes[..width] else bytes + Zeros(width - |bytes|) }

  function Sum(bytes: seq<uint8>): (n: nat)
    ensures n <= 255 * |bytes|
  {
    if bytes == [] then 0 else Sum(bytes[..|bytes| - 1]) + bytes[|bytes| - 1] as nat
  } by method {
    var sum: nat := 0;
    if |bytes| <= 1000 {
      var n: uint32 := 0;
      var end := |bytes| as uint32;
      for i: uint32 := 0 to end
        invariant n as nat == Sum(bytes[..i]) && n <= 255 * i
      {
        assert bytes[..i + 1][..i] == bytes[..i];
        n := n + bytes[i] as uint32;
      }
      sum := n as nat;
    } else {
      for i := 0 to |bytes|
        invariant sum == Sum(bytes[..i])
      {
        assert bytes[..i + 1][..i] == bytes[..i];
        sum := sum + bytes[i] as nat;
      }
    }
    assert bytes[..|bytes|] == bytes;
    return sum;
  }

  // The kinds of header.
  const FileKind: uint8 := '0' as uint8
  const LinkKind: uint8 := '2' as uint8
  const FolderKind: uint8 := '5' as uint8
  const MoreKind: uint8 := 'x' as uint8

  const Magic: seq<uint8> := ['u' as uint8, 's' as uint8, 't' as uint8, 'a' as uint8, 'r' as uint8, 0, '0' as uint8, '0' as uint8]

  function Front(name: seq<uint8>, mode: nat, size: nat, modified: nat): (r: seq<uint8>)
    ensures |r| == 148
  { Padded(name, 100) + (Octal(mode, 7) + [0] + (Octal(0, 7) + [0] + (Octal(0, 7) + [0] + (Octal(size, 11) + [0] + (Octal(modified, 11) + [0]))))) }

  function Back(kind: uint8, target: seq<uint8>): (r: seq<uint8>)
    ensures |r| == 356
  { [kind] + (Padded(target, 100) + (Magic + Zeros(247))) }

  // The sum of all bytes in it, with spaces where the sum goes.
  function Header(name: seq<uint8>, mode: nat, size: nat, modified: nat, kind: uint8, target: seq<uint8>): (r: seq<uint8>)
    ensures |r| == Block
  {
    var front, back := Front(name, mode, size, modified), Back(kind, target);
    front + (Octal(Sum(front) + 8 * 32 + Sum(back), 6) + [0, 32] + back)
  }

  function Fill(size: nat): (n: nat)
    ensures (size + n) % Block == 0 && n < Block
  { (Block - size % Block) % Block }

  function Most(modified: nat): nat { if modified < 0x2_0000_0000 then modified else 0 }

  function WriteEntry(entry: Entry): seq<uint8> {
    var name := Utf8.Encode(entry.name);
    var target := if entry.Link? then Utf8.Encode(entry.target) else [];
    var records := (if |name| > 100 then Record("path", name) else []) + (if |target| > 100 then Record("linkpath", target) else []);
    var long := if records == [] then [] else Header(Utf8.Encode("PaxHeader"), 420, |records|, 0, MoreKind, []) + (records + Zeros(Fill(|records|)));
    long + Plain(entry, name, target)
  }

  function Plain(entry: Entry, name: seq<uint8>, target: seq<uint8>): seq<uint8> {
    match entry
    case File(_, bytes, modified, isExecutable) => Header(name, if isExecutable then 493 else 420, |bytes|, Most(modified), FileKind, []) + (bytes + Zeros(Fill(|bytes|)))
    case Folder(_, modified) => Header(name, 493, 0, Most(modified), FolderKind, [])
    case Link(_, _, modified) => Header(name, 511, 0, Most(modified), LinkKind, target)
  }

  // "27 path=...\n", where 27 is the length of all of it.
  function Record(key: string, value: seq<uint8>): seq<uint8> {
    var body := Utf8.Encode(" " + key + "=") + value + [10];
    var digits := |Format.Nat(|body|)|;
    var all := if |Format.Nat(|body| + digits)| == digits then |body| + digits else |body| + digits + 1;
    Utf8.Encode(Format.Nat(all)) + body
  }

  function WriteAll(entries: seq<Entry>): seq<uint8>
    decreases |entries|
  { if entries == [] then Zeros(2 * Block) else WriteEntry(entries[0]) + WriteAll(entries[1..]) }

  // The bytes of a .tar file. Names of any length; a file can have 8 GB.
  function Write(entries: seq<Entry>): seq<uint8> {
    WriteAll(entries)
  } by method {
    var out := new Buffer<uint8>(1024);
    for i := 0 to |entries|
      invariant out.Valid() && fresh(out.Own())
      invariant out.all + WriteAll(entries[i..]) == WriteAll(entries)
    {
      assert entries[i..][0] == entries[i] && entries[i..][1..] == entries[i + 1..];
      out.PutAll(WriteEntry(entries[i]));
    }
    assert entries[|entries|..] == [];
    out.PutAll(Zeros(2 * Block));
    var bytes := out.Contents();
    return bytes;
  }

  // ---------------------------------------------------------------- reading

  const Short := "the archive ends in the middle of a file"
  const NoTar := "this is no tar archive"
  const TooMuch := "there is more in the archive than the limit"

  // Up to the first 0.
  function Text0(bytes: seq<uint8>): (r: seq<uint8>)
    decreases |bytes|
  { if bytes == [] || bytes[0] == 0 then [] else [bytes[0]] + Text0(bytes[1..]) }

  // Spaces in front, then digits up to a space or a 0.
  function ReadOctal(field: seq<uint8>): Option<nat>
    decreases |field|
  { if field != [] && field[0] == 32 then ReadOctal(field[1..]) else OctalIn(field, 0) }

  function OctalIn(field: seq<uint8>, n: nat): Option<nat>
    decreases |field|
  {
    if field == [] || field[0] == 32 || field[0] == 0 then Some(n)
    else if '0' as uint8 <= field[0] <= '7' as uint8 then OctalIn(field[1..], 8 * n + (field[0] - '0' as uint8) as nat)
    else None
  }

  datatype Head = Head(name: seq<uint8>, mode: nat, size: nat, modified: nat, kind: uint8, target: seq<uint8>)

  function HeadOf(h: seq<uint8>): Result<Head, string>
    requires |h| == Block
  {
    var mode, size, modified, sum := ReadOctal(h[100..108]), ReadOctal(h[124..136]), ReadOctal(h[136..148]), ReadOctal(h[148..156]);
    if sum != Some(Sum(h[..148]) + 8 * 32 + Sum(h[156..])) then Failure(NoTar)
    else if size.None? then Failure("a file in the archive is larger than 8 GB")
    else
      var name, front := Text0(h[..100]), Text0(h[345..500]);
      // The second half of a long name, as POSIX has it; GNU uses this place for something else.
      var whole := if h[257..263] == Magic[..6] && front != [] then front + ['/' as uint8] + name else name;
      Success(Head(whole, mode.GetOr(420), size.value, modified.GetOr(0), h[156], Text0(h[157..257])))
  }

  // What the entries before one say about it, as its header has no room for that.
  datatype More = More(name: Option<string> := None, target: Option<string> := None, size: Option<nat> := None)

  // Another text in its place would make one name of two, and lose a file.
  function NameOf(bytes: seq<uint8>): Result<string, string> {
    match Utf8.Decode(bytes) case Success(name) => Success(name) case Failure(_) => Failure("a name in the archive is not UTF-8: " + Text.Printable(Utf8.DecodeAll(bytes)))
  }

  // Records of "27 path=...\n". Those that are not known say nothing here.
  function ReadRecords(bytes: seq<uint8>, more: More): Result<More, string>
    decreases |bytes|
  {
    if bytes == [] || bytes[0] == 0 then Success(more)
    else
      match Digits(bytes, 0, 0)
      case None => Failure(NoTar)
      case Some((length, at)) =>
        if length > |bytes| || length < at + 3 then Failure(NoTar)
        else
          var key := Until(bytes[at + 1..length - 1], '=' as uint8);
          if at + 1 + |key| >= length - 1 then Failure(NoTar)
          else
            var value := bytes[at + 1 + |key| + 1..length - 1];
            var next :- if key == Utf8.Encode("path") then (var name :- NameOf(value); Success(more.(name := Some(name))))
                        else if key == Utf8.Encode("linkpath") then (var name :- NameOf(value); Success(more.(target := Some(name))))
                        // A file with holes, of which only the rest is in the archive.
                        else if Utf8.Encode("GNU.sparse.") <= key then Failure("the archive has a file with holes, which is not read here")
                        else if key == Utf8.Encode("size") then Success(match Digits(value + [32], 0, 0) case Some((n, _)) => more.(size := Some(n)) case None => more)
                        else Success(more);
            ReadRecords(bytes[length..], next)
  }

  // Digits and then a space: the number, and where the space is.
  function Digits(bytes: seq<uint8>, i: nat, n: nat): (r: Option<(nat, nat)>)
    ensures r.Some? ==> r.value.1 < |bytes|
    decreases |bytes| - i
  {
    if i >= |bytes| || i > 18 then None
    else if bytes[i] == 32 then Some((n, i))
    else if '0' as uint8 <= bytes[i] <= '9' as uint8 then Digits(bytes, i + 1, 10 * n + (bytes[i] - '0' as uint8) as nat)
    else None
  }

  function Until(bytes: seq<uint8>, b: uint8): (r: seq<uint8>)
    ensures |r| <= |bytes|
  {
    if bytes == [] || bytes[0] == b then [] else [bytes[0]] + Until(bytes[1..], b)
  } by method {
    for i := 0 to |bytes|
      invariant bytes[..i] + Until(bytes[i..], b) == Until(bytes, b)
    {
      if bytes[i] == b { assert Until(bytes[i..], b) == []; return bytes[..i]; }
      assert bytes[i..][1..] == bytes[i + 1..];
    }
    assert bytes[|bytes|..] == [] && bytes[..|bytes|] == bytes;
    return bytes;
  }

  datatype Step = Then(more: More) | Found(entry: Entry) | Nothing

  predicate HasData(kind: uint8) { kind !in ['1' as uint8, LinkKind, FolderKind] + Devices }

  // Entries that only say something about the one behind them.
  predicate IsAbout(kind: uint8) { kind in [MoreKind, 'g' as uint8, 'L' as uint8, 'K' as uint8] }

  // How many bytes come behind a header, without the zeros that fill the last block.
  function SizeOf(head: Head, more: More): nat { if HasData(head.kind) then (if IsAbout(head.kind) then head.size else more.size.GetOr(head.size)) else 0 }

  // files: those from before, by name. left: how many bytes there can still be under second names.
  function StepOf(head: Head, more: More, data: seq<uint8>, files: map<string, Entry>, left: nat): (r: Result<Step, string>)
    ensures r.Success? && r.value.Found? ==> IsSafe(r.value.entry.name)
  {
    if head.kind == MoreKind then var next :- ReadRecords(data, more); Success(Then(next))
    else if head.kind == 'g' as uint8 then Success(Then(more))
    else if head.kind == 'L' as uint8 then (var name :- NameOf(Text0(data)); Success(Then(more.(name := Some(name)))))
    else if head.kind == 'K' as uint8 then (var name :- NameOf(Text0(data)); Success(Then(more.(target := Some(name)))))
    else
      // When there is a longer one, that in the header can be cut anywhere.
      var said :- if more.name.Some? then Success(more.name.value) else NameOf(head.name);
      match Normal(said)
      case None => Failure(NotSafe(said))
      case Some(name) =>
        var target :- if more.target.Some? then Success(more.target.value) else if head.kind in [LinkKind, '1' as uint8] then NameOf(head.target) else Success("");
        if name == "" then Success(Nothing)
        else if head.kind == FolderKind then Success(Found(Folder(name, head.modified)))
        else if head.kind == LinkKind then Success(Found(Link(name, target, head.modified)))
        // A second name for a file from before: the same bytes again.
        else if head.kind == '1' as uint8 then
          var first := Normal(target).GetOr("");
          if first !in files || !files[first].File? then Failure("a file in the archive is the same as one that is not there: " + Text.Printable(name))
          else if |files[first].bytes| > left then Failure(TooMuch)
          else Success(Found(files[first].(name := name)))
        else if head.kind in [0, FileKind, '7' as uint8] then
          Success(Found(if |said| > 0 && said[|said| - 1] == '/' then Folder(name, head.modified) else File(name, data, head.modified, head.mode / 64 % 2 == 1)))
        else if head.kind in Devices then Success(Nothing)
        // A file with holes, or a part of one: its bytes are not simply there.
        else Failure("the archive has something of a kind that is not known here: " + Text.Printable(name))
  }

  // Two kinds of device, and pipes.
  const Devices: seq<uint8> := ['3' as uint8, '4' as uint8, '6' as uint8]

  function {:tailrecursion} ReadFrom(bytes: seq<uint8>, i: nat, more: More, done: seq<Entry>, files: map<string, Entry>, left: nat): (r: Result<seq<Entry>, string>)
    requires i <= |bytes| && forall e <- done :: IsSafe(e.name)
    ensures r.Success? ==> forall e <- r.value :: IsSafe(e.name)
    decreases |bytes| - i
  {
    if i + Block > |bytes| then Failure(if i == 0 then NoTar else Short)
    // Two blocks of zeros are the end, and one is enough here.
    else if bytes[i] == 0 && bytes[i + 148] == 0 then Success(done)
    else
      match HeadOf(bytes[i..i + Block])
      case Failure(message) => Failure(message)
      case Success(head) =>
        var size := SizeOf(head, more);
        var start := i + Block;
        if start + size > |bytes| then Failure(Short)
        else
          var next := if start + size + Fill(size) > |bytes| then |bytes| else start + size + Fill(size);
          match StepOf(head, more, bytes[start..start + size], files, left)
          case Failure(message) => Failure(message)
          case Success(Then(m)) => ReadFrom(bytes, next, m, done, files, left)
          case Success(Nothing) => ReadFrom(bytes, next, More(), done, files, left)
          case Success(Found(entry)) =>
            ReadFrom(bytes, next, More(), done + [entry], if entry.File? then files[entry.name := entry] else files, if head.kind == '1' as uint8 && entry.File? && |entry.bytes| <= left then left - |entry.bytes| else left)
  }

  // What is in a .tar file. Failure says what is wrong with it. A file can have more names, each for 512 bytes: with them, all files together
  // have no more than `limit` bytes, or as many as the archive has when that is more.
  function Read(bytes: seq<uint8>, limit: nat := 1_000_000_000): (r: Result<seq<Entry>, string>)
    ensures r.Success? ==> forall e <- r.value :: IsSafe(e.name)
  { ReadFrom(bytes, 0, More(), [], map[], if limit > |bytes| then limit - |bytes| else 0) }

  // ---------------------------------------------------------------- block by block
  //
  // For archives that are larger than the memory, as in Plus.Archive.ExtractSome: whoever has the blocks goes through them with these two, and adds what they find to
  // `done`. Each step keeps Follows, and at the end it says that Read finds the same in the whole archive. Only folders and files with bytes of their own; a second name for
  // another file, a link and a device are Failure.

  // The end: two blocks of zeros, of which one is looked at.
  predicate IsEnd(block: seq<uint8>)
    requires |block| == Block
  { block[0] == 0 && block[148] == 0 }

  // What is there behind this header. data: the SizeOf bytes when IsAbout says so. Otherwise, they are not needed: the entry is Found without them.
  function BlockStep(head: Head, more: More, data: seq<uint8>): (r: Result<Step, string>)
    ensures r.Success? && r.value.Found? ==> IsSafe(r.value.entry.name) && (r.value.entry.File? || r.value.entry.Folder?)
  {
    if head.kind in ['1' as uint8, LinkKind] + Devices then Failure("the archive has something that is no file and no folder: " + Text.Printable(Utf8.DecodeAll(head.name)))
    else StepOf(head, more, if IsAbout(head.kind) then data else [], map[], 0)
  }

  function FullStep(step: Step, data: seq<uint8>): Step { if step.Found? && step.entry.File? then Found(step.entry.(bytes := data)) else step }

  // What there is after a step.
  function MoreAfter(step: Step): More { if step.Then? then step.more else More() }
  function DoneAfter(done: seq<Entry>, step: Step): seq<Entry> { if step.Found? then done + [step.entry] else done }
  ghost function FilesAfter(files: map<string, Entry>, step: Step): map<string, Entry> { if step.Found? then With(files, step.entry) else files }

  // `bytes` is how an archive begins, and its next block is a header. `done` is in them, and `more` is about the next entry.
  ghost predicate Follows(bytes: seq<uint8>, more: More, done: seq<Entry>, files: map<string, Entry>) {
    (forall e <- done :: IsSafe(e.name)) &&
    forall rest: seq<uint8>, left: nat :: ReadFrom(bytes + rest, 0, More(), [], map[], left) == ReadFrom(bytes + rest, |bytes|, more, done, files, left)
  }

  lemma FollowsAtFirst()
    ensures Follows([], More(), [], map[])
  {}

  lemma FollowsStep(bytes: seq<uint8>, more: More, done: seq<Entry>, files: map<string, Entry>, block: seq<uint8>, data: seq<uint8>, zeros: seq<uint8>)
    requires Follows(bytes, more, done, files) && |block| == Block && !IsEnd(block) && HeadOf(block).Success?
    requires var head := HeadOf(block).value; |data| == SizeOf(head, more) && |zeros| == Fill(|data|) && BlockStep(head, more, data).Success?
    ensures var step := FullStep(BlockStep(HeadOf(block).value, more, data).value, data);
      Follows(bytes + block + data + zeros, MoreAfter(step), DoneAfter(done, step), FilesAfter(files, step))
  {
    var head := HeadOf(block).value;
    var step := FullStep(BlockStep(head, more, data).value, data);
    var now := bytes + block + data + zeros;
    assert step.Found? ==> IsSafe(step.entry.name);
    forall rest: seq<uint8>, left: nat
      ensures ReadFrom(now + rest, 0, More(), [], map[], left) == ReadFrom(now + rest, |now|, MoreAfter(step), DoneAfter(done, step), FilesAfter(files, step), left)
    {
      var all, i := now + rest, |bytes|;
      assert all == bytes + (block + data + zeros + rest);
      assert all[i..i + Block] == block && all[i + Block..i + Block + |data|] == data && all[i] == block[0] && all[i + 148] == block[148];
      StepIs(head, more, data, files, left);
      OneRound(all, i, head, data, step, more, done, files, left);
    }
  }

  lemma StepIs(head: Head, more: More, data: seq<uint8>, files: map<string, Entry>, left: nat)
    requires BlockStep(head, more, data).Success?
    ensures StepOf(head, more, data, files, left) == Success(FullStep(BlockStep(head, more, data).value, data)) && head.kind != '1' as uint8
  { hide ReadRecords, NameOf, Normal, NotSafe, IsSafe; }

  lemma OneRound(all: seq<uint8>, i: nat, head: Head, data: seq<uint8>, step: Step, more: More, done: seq<Entry>, files: map<string, Entry>, left: nat)
    requires i + Block + |data| + Fill(|data|) <= |all| && !(all[i] == 0 && all[i + 148] == 0) && all[i + Block..i + Block + |data|] == data
    requires HeadOf(all[i..i + Block]) == Success(head) && |data| == SizeOf(head, more) && head.kind != '1' as uint8
    requires StepOf(head, more, data, files, left) == Success(step) && forall e <- done :: IsSafe(e.name)
    ensures step.Found? ==> IsSafe(step.entry.name)
    ensures var next := i + Block + |data| + Fill(|data|);
      ReadFrom(all, i, more, done, files, left) == ReadFrom(all, next, MoreAfter(step), DoneAfter(done, step), FilesAfter(files, step), left)
  { hide HeadOf, StepOf, Fill, IsSafe, SizeOf; }

  // At the end: Read finds exactly `done`, whatever comes behind the end.
  lemma FollowsToTheEnd(bytes: seq<uint8>, more: More, done: seq<Entry>, files: map<string, Entry>, block: seq<uint8>, rest: seq<uint8>, limit: nat)
    requires Follows(bytes, more, done, files) && |block| == Block && IsEnd(block)
    ensures Read(bytes + block + rest, limit) == Success(done)
  {
    var all := bytes + (block + rest);
    assert all == bytes + block + rest && all[|bytes|] == block[0] && all[|bytes| + 148] == block[148];
  }

  // ---------------------------------------------------------------- proofs

  // Entries whose names fit in a header, which is nearly every entry.
  ghost predicate Fits(entry: Entry) {
    && IsSafe(entry.name) && IsShort(entry.name) && entry.name != ""
    && entry.modified < 0x2_0000_0000
    && (entry.File? ==> |entry.bytes| < 0x2_0000_0000)
    && (entry.Link? ==> IsShort(entry.target))
  }

  ghost predicate IsShort(text: string) { |Utf8.Encode(text)| <= 100 && 0 !in Utf8.Encode(text) }

  // Read gives back what was written: names, bytes, times, all of it.
  lemma ReadWrite(entries: seq<Entry>, limit: nat := 1_000_000_000)
    requires forall e <- entries :: Fits(e)
    ensures Read(Write(entries), limit) == Success(entries)
  {
    var all := Write(entries);
    assert all[0..] == all;
    ReadsFrom(all, 0, entries, [], map[], if limit > |all| then limit - |all| else 0);
    assert [] + entries == entries;
  }

  lemma ReadsFrom(all: seq<uint8>, i: nat, entries: seq<Entry>, done: seq<Entry>, files: map<string, Entry>, left: nat)
    requires i <= |all| && all[i..] == WriteAll(entries)
    requires (forall e <- entries :: Fits(e)) && (forall e <- done :: IsSafe(e.name))
    ensures ReadFrom(all, i, More(), done, files, left) == Success(done + entries)
    decreases |entries|
  {
    if entries == [] {
      TheEnd(all, i, done, files, left);
      assert done + entries == done;
    } else {
      hide *;
      var entry, rest := entries[0], entries[1..];
      FirstWritten(entries);
      OneEntry(all, i, entry, WriteAll(rest), done, files, left);
      Behind(all, i, WriteEntry(entry), WriteAll(rest));
      StillSafe(done, entry);
      ReadsFrom(all, i + |WriteEntry(entry)|, rest, done + [entry], With(files, entry), left);
      OneMoved(done, entries);
    }
  }

  lemma FirstWritten(entries: seq<Entry>)
    requires entries != []
    ensures WriteAll(entries) == WriteEntry(entries[0]) + WriteAll(entries[1..])
  { hide WriteEntry; }

  lemma StillSafe(done: seq<Entry>, entry: Entry)
    requires Fits(entry) && forall e <- done :: IsSafe(e.name)
    ensures forall e <- done + [entry] :: IsSafe(e.name)
  { hide IsSafe, IsShort; }

  lemma OneMoved(done: seq<Entry>, entries: seq<Entry>)
    requires entries != []
    ensures done + [entries[0]] + entries[1..] == done + entries
  {}

  lemma TheEnd(all: seq<uint8>, i: nat, done: seq<Entry>, files: map<string, Entry>, left: nat)
    requires i <= |all| && all[i..] == Zeros(2 * Block) && forall e <- done :: IsSafe(e.name)
    ensures ReadFrom(all, i, More(), done, files, left) == Success(done)
  { assert all[i] == all[i..][0] && all[i + 148] == all[i..][148]; }

  lemma Behind(all: seq<uint8>, i: nat, first: seq<uint8>, rest: seq<uint8>)
    requires i <= |all| && all[i..] == first + rest
    ensures i + |first| <= |all| && all[i + |first|..] == rest
  { assert all[i + |first|..] == all[i..][|first|..]; }

  ghost function With(files: map<string, Entry>, entry: Entry): map<string, Entry> { if entry.File? then files[entry.name := entry] else files }

  ghost function DataOf(entry: Entry): seq<uint8> { if entry.File? then entry.bytes else [] }

  ghost function HeadFor(entry: Entry): Head {
    Head(Utf8.Encode(entry.name), match entry case File(_, _, _, x) => (if x then 493 else 420) case Folder(_, _) => 493 case Link(_, _, _) => 511, |DataOf(entry)|, entry.modified,
         match entry case File(_, _, _, _) => FileKind case Folder(_, _) => FolderKind case Link(_, _, _) => LinkKind, if entry.Link? then Utf8.Encode(entry.target) else [])
  }

  ghost function Written(h: Head): seq<uint8> { Header(h.name, h.mode, h.size, h.modified, h.kind, h.target) }

  lemma OneEntry(all: seq<uint8>, i: nat, entry: Entry, rest: seq<uint8>, done: seq<Entry>, files: map<string, Entry>, left: nat)
    requires i <= |all| && all[i..] == WriteEntry(entry) + rest && Fits(entry) && forall e <- done :: IsSafe(e.name)
    ensures i + |WriteEntry(entry)| <= |all|
    ensures ReadFrom(all, i, More(), done, files, left) == ReadFrom(all, i + |WriteEntry(entry)|, More(), done + [entry], With(files, entry), left)
  {
    hide *; reveal With, Block, Zeros;
    var head, data := HeadFor(entry), DataOf(entry);
    KindIs(entry);
    WrittenIs(entry);
    Slices(all, i, Written(head), data, Zeros(Fill(|data|)), rest);
    assert HeadOf(Written(head)) == Success(head) && Written(head)[0] != 0 by { HeadIsRead(entry); }
    IsFound(entry, files, left);
    FillIs(|data|);
    assert IsSafe(entry.name) by { reveal Fits; }
    OneStep(all, i, head, data, entry, done, files, left);
  }

  lemma KindIs(entry: Entry)
    ensures var head := HeadFor(entry);
      && head.size == |DataOf(entry)| && (HasData(head.kind) || head.size == 0) && (entry.File? <==> head.kind == FileKind)
      && head.kind !in [MoreKind, 'g' as uint8, 'L' as uint8, 'K' as uint8, '1' as uint8]
  { hide Utf8.Encode; }

  // One round of ReadFrom, for an entry that needs nothing in front of it.
  lemma OneStep(all: seq<uint8>, i: nat, head: Head, data: seq<uint8>, entry: Entry, done: seq<Entry>, files: map<string, Entry>, left: nat)
    requires i + Block + |data| + Fill(|data|) <= |all| && all[i] != 0 && all[i + Block..i + Block + |data|] == data
    requires HeadOf(all[i..i + Block]) == Success(head) && head.size == |data| && (HasData(head.kind) || head.size == 0)
    requires head.kind !in [MoreKind, 'g' as uint8, 'L' as uint8, 'K' as uint8, '1' as uint8]
    requires StepOf(head, More(), data, files, left) == Success(Found(entry)) && IsSafe(entry.name) && forall e <- done :: IsSafe(e.name)
    ensures ReadFrom(all, i, More(), done, files, left) == ReadFrom(all, i + Block + |data| + Fill(|data|), More(), done + [entry], With(files, entry), left)
  { hide HeadOf, StepOf, Fill, IsSafe; }

  lemma FillIs(size: nat)
    ensures |Zeros(Fill(size))| == Fill(size)
  {}

  lemma WrittenIs(entry: Entry)
    requires Fits(entry)
    ensures WriteEntry(entry) == Written(HeadFor(entry)) + (DataOf(entry) + Zeros(Fill(|DataOf(entry)|)))
    ensures |Written(HeadFor(entry))| == Block
  {
    hide Header, Record, Fill;
    assert WriteEntry(entry) == Plain(entry, HeadFor(entry).name, HeadFor(entry).target);
    if !entry.File? { assert Fill(0) == 0 by { reveal Fill; } }
  }

  lemma Slices(all: seq<uint8>, i: nat, h: seq<uint8>, data: seq<uint8>, zeros: seq<uint8>, rest: seq<uint8>)
    requires i <= |all| && |h| == Block && all[i..] == h + (data + zeros) + rest
    ensures i + Block + |data| + |zeros| <= |all|
    ensures all[i..i + Block] == h && all[i + Block..i + Block + |data|] == data && all[i] == h[0]
  {
    assert all[i..][..Block] == h;
    SliceOf(all, i, Block, |data|);
    assert (h + (data + zeros) + rest)[Block..Block + |data|] == data;
  }

  lemma HeadIsRead(entry: Entry)
    requires Fits(entry)
    ensures HeadOf(Written(HeadFor(entry))) == Success(HeadFor(entry)) && Written(HeadFor(entry))[0] != 0
  {
    hide Header, HeadOf;
    var h := HeadFor(entry);
    HeadIs(h.name, h.mode, h.size, h.modified, h.kind, h.target);
    NameIsNotEmpty(entry.name);
    assert Written(h)[0] == h.name[0] by { reveal Header; }
  }

  lemma IsFound(entry: Entry, files: map<string, Entry>, left: nat)
    requires Fits(entry)
    ensures StepOf(HeadFor(entry), More(), DataOf(entry), files, left) == Success(Found(entry))
  {
    Decoded(entry.name);
    if entry.Link? { Decoded(entry.target); }
  }

  lemma SliceOf(all: seq<uint8>, i: nat, from: nat, n: nat)
    requires i + from + n <= |all|
    ensures all[i..][from..from + n] == all[i + from..i + from + n]
  {}

  lemma FrontParts(name: seq<uint8>, mode: nat, size: nat, modified: nat)
    ensures var front := Front(name, mode, size, modified);
      front[..100] == Padded(name, 100) && front[100..108] == Octal(mode, 7) + [0] && front[124..136] == Octal(size, 11) + [0] && front[136..148] == Octal(modified, 11) + [0]
  {
    var a, b, z, s, m := Padded(name, 100), Octal(mode, 7) + [0], Octal(0, 7) + [0], Octal(size, 11) + [0], Octal(modified, 11) + [0];
    var front := Front(name, mode, size, modified);
    assert front == a + (b + (z + (z + (s + m))));
    assert front[100..] == b + (z + (z + (s + m)));
    assert front[124..] == s + m by { assert front == (a + b + z + z) + (s + m); assert |a + b + z + z| == 124; }
    assert front[136..] == m by { assert front == (a + b + z + z + s) + m; assert |a + b + z + z + s| == 136; }
    assert front[124..136] == front[124..][..12];
    assert front[136..148] == front[136..][..12];
  }

  lemma BackParts(kind: uint8, target: seq<uint8>)
    ensures var back := Back(kind, target); back[0] == kind && back[1..101] == Padded(target, 100) && back[189..344] == Zeros(155)
  {
    var back := Back(kind, target);
    assert back == ([kind] + Padded(target, 100) + Magic) + Zeros(247);
    assert |[kind] + Padded(target, 100) + Magic| == 109;
  }

  lemma NameIsNotEmpty(name: string)
    requires name != ""
    ensures Utf8.Encode(name) != []
  { if Utf8.Encode(name) == [] { Utf8.DecodeEncode(name); assert Utf8.Encode("") == []; Utf8.DecodeEncode(""); } }

  lemma Decoded(text: string)
    ensures Utf8.DecodeAll(Utf8.Encode(text)) == text && NameOf(Utf8.Encode(text)) == Success(text)
  { Utf8.DecodeEncode(text); Utf8.DecodeAllOfText(Utf8.Encode(text)); }

  lemma HeadIs(name: seq<uint8>, mode: nat, size: nat, modified: nat, kind: uint8, target: seq<uint8>)
    requires |name| <= 100 && 0 !in name && |target| <= 100 && 0 !in target
    requires mode < 0x20_0000 && size < 0x2_0000_0000 && modified < 0x2_0000_0000
    ensures HeadOf(Header(name, mode, size, modified, kind, target)) == Success(Head(name, mode, size, modified, kind, target))
  {
    var front, back := Front(name, mode, size, modified), Back(kind, target);
    var sum := Sum(front) + 8 * 32 + Sum(back);
    var h := Header(name, mode, size, modified, kind, target);
    assert h[..148] == front && h[156..] == back;
    assert h[148..156] == Octal(sum, 6) + [0] + [32];
    OctalBack(sum, 6, [32]);
    FrontParts(name, mode, size, modified);
    BackParts(kind, target);
    assert h[100..108] == front[100..108] == Octal(mode, 7) + [0] + [];
    OctalBack(mode, 7, []);
    assert h[124..136] == front[124..136] == Octal(size, 11) + [0] + [];
    OctalBack(size, 11, []);
    assert h[136..148] == front[136..148] == Octal(modified, 11) + [0] + [];
    OctalBack(modified, 11, []);
    assert h[..100] == front[..100] == name + Zeros(100 - |name|);
    Text0Is(name, Zeros(100 - |name|));
    assert h[157..257] == h[156..][1..101] == target + Zeros(100 - |target|);
    Text0Is(target, Zeros(100 - |target|));
    assert h[345..500] == h[156..][189..344];
    assert h[156] == h[156..][0];
    assert Text0(h[345..500]) == [];
    assert Text0(h[..100]) == name && Text0(h[157..257]) == target;
    assert ReadOctal(h[148..156]) == Some(sum);
  }

  lemma Text0Is(text: seq<uint8>, zeros: seq<uint8>)
    requires 0 !in text && (zeros == [] || zeros[0] == 0)
    ensures Text0(text + zeros) == text
    decreases |text|
  {
    if text == [] { assert text + zeros == zeros; }
    else { assert (text + zeros)[1..] == text[1..] + zeros; Text0Is(text[1..], zeros); }
  }

  ghost function PowerOf8(n: nat): nat { if n == 0 then 1 else 8 * PowerOf8(n - 1) }

  lemma OctalBack(n: nat, width: nat, rest: seq<uint8>)
    requires (width == 6 && n < 0x4_0000) || (width == 7 && n < 0x20_0000) || (width == 11 && n < 0x2_0000_0000)
    ensures ReadOctal(Octal(n, width) + [0] + rest) == Some(n)
  {
    assert n < PowerOf8(width) by { assert PowerOf8(6) == 0x4_0000; assert PowerOf8(7) == 0x20_0000; assert PowerOf8(11) == 0x2_0000_0000; }
    OctalWithin(n, width, [0] + rest, 0);
    assert Octal(n, width) + [0] + rest == Octal(n, width) + ([0] + rest);
    assert (Octal(n, width) + [0] + rest)[0] != 32;
  }

  lemma OctalWithin(n: nat, width: nat, rest: seq<uint8>, before: nat)
    requires n < PowerOf8(width)
    ensures OctalIn(Octal(n, width) + rest, before) == OctalIn(rest, before * PowerOf8(width) + n)
    decreases width
  {
    if width == 0 { assert Octal(n, width) + rest == rest; }
    else {
      var last := [('0' as nat + n % 8) as uint8];
      assert Octal(n, width) + rest == Octal(n / 8, width - 1) + (last + rest);
      OctalWithin(n / 8, width - 1, last + rest, before);
      assert (last + rest)[1..] == rest;
      var high := before * PowerOf8(width - 1) + n / 8;
      assert 8 * high + n % 8 == before * PowerOf8(width) + n;
    }
  }
}
