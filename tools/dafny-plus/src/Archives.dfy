// The file formats of installers, as bytes: tar and ar, of which a Debian package is made, icons for Windows, and what is read of
// programs for Linux and of pictures. Pure, so that what is written can be proved: see the ensures clauses.
//   https://pubs.opengroup.org/onlinepubs/9699919799/utilities/pax.html (ustar)   https://manpages.debian.org/deb.5
module ToolArchives {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.Format
  import Plus.Text
  import Plus.Utf8

  // ---------------------------------------------------------------- numbers and fields

  function Zeros(n: nat): (r: seq<uint8>)
    ensures |r| == n
  {
    seq(n, i => 0)
  }

  function Power(digits: nat): nat { if digits == 0 then 1 else 8 * Power(digits - 1) }

  // A number as tar writes it: in digits of base 8.
  function Octal(n: nat, digits: nat): (r: seq<uint8>)
    ensures |r| == digits
    ensures n < Power(digits) ==> FromOctal(r) == n
  {
    if digits == 0 then []
    else
      var before := Octal(n / 8, digits - 1);
      var r := before + [48 + (n % 8) as uint8];
      assert r[..digits - 1] == before;
      r
  }

  // The number that a program which unpacks reads.
  ghost function FromOctal(bytes: seq<uint8>): int {
    if |bytes| == 0 then 0 else 8 * FromOctal(bytes[..|bytes| - 1]) + bytes[|bytes| - 1] as int - 48
  }

  function Field(bytes: seq<uint8>, size: nat): (r: seq<uint8>)
    requires |bytes| <= size
    ensures |r| == size && r[..|bytes|] == bytes
  {
    bytes + Zeros(size - |bytes|)
  }

  function Sum(bytes: seq<uint8>): (r: nat)
    ensures r <= 255 * |bytes|
  {
    if |bytes| == 0 then 0 else bytes[0] as nat + Sum(bytes[1..])
  }

  lemma SumOfBoth(a: seq<uint8>, b: seq<uint8>)
    ensures Sum(a + b) == Sum(a) + Sum(b)
  {
    if |a| == 0 {
      assert a + b == b;
    } else {
      assert (a + b)[1..] == a[1..] + b;
      SumOfBoth(a[1..], b);
    }
  }

  // ---------------------------------------------------------------- tar

  datatype Kind = File | Program | Folder | Link(to: string)

  // `path` starts with "./", and that of a folder ends with "/".
  datatype Entry = Entry(path: string, kind: Kind, bytes: seq<uint8> := [])

  function Target(e: Entry): seq<uint8> { if e.kind.Link? then Utf8.Encode(e.kind.to) else [] }

  // What the format has room for.
  predicate Fits(e: Entry) {
    |Utf8.Encode(e.path)| <= 100 && |Target(e)| <= 100 && |e.bytes| < 8_589_934_592 && (e.kind.Folder? || e.kind.Link? ==> e.bytes == [])
  }

  const Block := 512

  function Before(e: Entry, time: nat): (r: seq<uint8>)
    requires Fits(e)
    ensures |r| == 148
    ensures r[124..135] == Octal(|e.bytes|, 11)
  {
    var name := Field(Utf8.Encode(e.path), 100)
      + Octal(if e.kind.File? then 0x1a4 else if e.kind.Link? then 0x1ff else 0x1ed, 7) + [0]   // 0644, 0777, 0755
      + Octal(0, 7) + [0] + Octal(0, 7) + [0];                                                  // of root
    var size, rest := Octal(|e.bytes|, 11), [0] + Octal(time, 11) + [0];
    Middle(name, size, rest);
    name + size + rest
  }

  lemma Middle(a: seq<uint8>, b: seq<uint8>, c: seq<uint8>)
    ensures (a + b + c)[|a|..|a| + |b|] == b
  {}

  lemma InTheStart(a: seq<uint8>, b: seq<uint8>, from: nat, to: nat)
    requires from <= to <= |a|
    ensures (a + b)[from..to] == a[from..to]
  {}

  function After(e: Entry): (r: seq<uint8>)
    requires Fits(e)
    ensures |r| == 356
  {
    [if e.kind.Folder? then 53 else if e.kind.Link? then 50 else 48] + Field(Target(e), 100)
    + [117, 115, 116, 97, 114, 0, 48, 48]                          // "ustar", version "00"
    + Field([114, 111, 111, 116], 32) + Field([114, 111, 111, 116], 32)   // "root", twice
    + Zeros(183)
  }

  // The number that has to be in a header: the sum of its bytes, where those of the number itself count as blanks.
  ghost function Checksum(header: seq<uint8>): nat
    requires |header| == Block
  {
    Sum(header[..148]) + 8 * 32 + Sum(header[156..])
  }

  function Header(e: Entry, time: nat): (r: seq<uint8>)
    requires Fits(e)
    ensures |r| == Block
    ensures FromOctal(r[148..154]) == Checksum(r)
    ensures FromOctal(r[124..135]) == |e.bytes|
  {
    var before, after := Before(e, time), After(e);
    var sum := Octal(Sum(before) + 8 * 32 + Sum(after), 6);
    Places(before, sum, after);
    SmallEnough(before, after);
    before + (sum + [0, 32] + after)
  }

  lemma Places(before: seq<uint8>, sum: seq<uint8>, after: seq<uint8>)
    requires |before| == 148 && |sum| == 6 && |after| == 356
    ensures var r := before + (sum + [0, 32] + after);
      r[..148] == before && r[124..135] == before[124..135] && r[148..154] == sum && r[156..] == after
  {
    InTheStart(before, sum + [0, 32] + after, 124, 135);
  }

  lemma SmallEnough(before: seq<uint8>, after: seq<uint8>)
    requires |before| == 148 && |after| == 356
    ensures Sum(before) + 8 * 32 + Sum(after) < Power(6) && Power(11) == 8_589_934_592
  {
    Powers();
  }

  lemma Powers()
    ensures Power(6) == 262144 && Power(11) == 8_589_934_592
  {
    assert Power(3) == 512;
    assert Power(6) == 512 * Power(3);
    assert Power(9) == 512 * Power(6);
    assert Power(11) == 64 * Power(9);
  }

  // Everything starts at a multiple of 512.
  function Padding(size: nat): (r: nat)
    ensures r < Block && (size + r) % Block == 0
  {
    (Block - size % Block) % Block
  }

  function Tar(entries: seq<Entry>, time: nat): (r: seq<uint8>)
    requires forall e <- entries :: Fits(e)
    ensures |r| % Block == 0
  {
    if |entries| == 0 then Zeros(2 * Block)
    else
      var one, rest := Part(entries[0], time), Tar(entries[1..], time);
      BlocksAddUp(|one|, |rest|);
      one + rest
  }

  function Part(e: Entry, time: nat): (r: seq<uint8>)
    requires Fits(e)
    ensures |r| % Block == 0
  {
    BlocksAddUp(Block, |e.bytes| + Padding(|e.bytes|));
    Header(e, time) + e.bytes + Zeros(Padding(|e.bytes|))
  }

  lemma BlocksAddUp(a: nat, b: nat)
    requires a % Block == 0 && b % Block == 0
    ensures (a + b) % Block == 0
  {
    var x, y := a / Block, b / Block;
    assert a == Block * x && b == Block * y;
    assert a + b == Block * (x + y);
  }

  // ---------------------------------------------------------------- ar

  function Blanks(text: string, size: nat): (r: seq<uint8>)
    ensures |r| == size
  {
    var bytes := Utf8.Encode(text);
    if |bytes| <= size then bytes + seq(size - |bytes|, i => 32) else bytes[..size]
  }

  // The files of an archive as ar(1) makes it, with their names; each starts at an even place.
  function Ar(files: seq<(string, seq<uint8>)>, time: nat): (r: seq<uint8>)
    ensures |r| % 2 == 0
  {
    [33, 60, 97, 114, 99, 104, 62, 10] + Members(files, time)   // "!<arch>\n"
  }

  function Members(files: seq<(string, seq<uint8>)>, time: nat): (r: seq<uint8>)
    ensures |r| % 2 == 0
  {
    if |files| == 0 then []
    else
      var one, rest := Member(files[0].0, files[0].1, time), Members(files[1..], time);
      EvenAddsUp(|one|, |rest|);
      one + rest
  }

  function Member(name: string, bytes: seq<uint8>, time: nat): (r: seq<uint8>)
    ensures |r| % 2 == 0
  {
    var header := Blanks(name, 16) + Blanks(Format.Nat(time), 12) + Blanks("0", 6) + Blanks("0", 6) + Blanks("100644", 8)
      + Blanks(Format.Nat(|bytes|), 10) + [96, 10];
    assert |header| == 60;
    var body := bytes + (if |bytes| % 2 == 0 then [] else [10]);
    EvenAddsUp(|header|, |body|);
    header + body
  }

  lemma EvenAddsUp(a: nat, b: nat)
    requires a % 2 == 0 && b % 2 == 0
    ensures (a + b) % 2 == 0
  {}

  // ---------------------------------------------------------------- pictures

  function Big(b: seq<uint8>): nat
    requires |b| == 4
  {
    b[0] as nat * 0x100_0000 + b[1] as nat * 0x1_0000 + b[2] as nat * 0x100 + b[3] as nat
  }

  // Width and height of a PNG.
  function SizeOfPng(png: seq<uint8>): Option<(nat, nat)> {
    if |png| < 24 || png[..8] != [137, 80, 78, 71, 13, 10, 26, 10] then None else Some((Big(png[16..20]), Big(png[20..24])))
  }

  function Little(n: nat): (r: seq<uint8>)
    requires n < 0x1_0000_0000
    ensures |r| == 4
  {
    [(n % 0x100) as uint8, (n / 0x100 % 0x100) as uint8, (n / 0x1_0000 % 0x100) as uint8, (n / 0x100_0000) as uint8]
  }

  // An icon for Windows with one picture. https://learn.microsoft.com/previous-versions/ms997538(v=msdn.10)
  function Ico(png: seq<uint8>): (r: seq<uint8>)
    requires |png| < 0x1_0000_0000
    ensures |r| >= 22 && r[22..] == png     // where the header says that it is
  {
    var (width, height) := SizeOfPng(png).GetOr((0, 0));
    var side := (n: nat) => if n < 256 then n as uint8 else 0;   // 0: 256 or more
    var header := [0, 0, 1, 0, 1, 0, side(width), side(height), 0, 0, 1, 0, 32, 0] + Little(|png|) + Little(22);
    assert |header| == 22;
    header + png
  }

  // ---------------------------------------------------------------- programs for Linux

  // The processor of a program, as Debian calls it.
  function Architecture(program: seq<uint8>): Option<string> {
    if |program| < 20 || program[..4] != [127, 69, 76, 70] then None
    else match (program[18], program[19])
      case (62, 0) => Some("amd64")
      case (183, 0) => Some("arm64")
      case _ => None
  }

  // The newest version 2.x of the C library that a program names; it does not start with an older one.
  method NewestLibc(program: seq<uint8>) returns (minor: nat) {
    minor := 0;
    var mark := Utf8.Encode("GLIBC_2.");
    if |mark| != 8 { return; }
    var i := 0;
    while i + 11 <= |program|
      decreases |program| - i
    {
      if program[i] == 71 && program[i..i + 8] == mark {
        var number := 0;
        for k := i + 8 to i + 11 {
          if 48 <= program[k] <= 57 { number := 10 * number + (program[k] - 48) as nat; } else { break; }
        }
        if number > minor { minor := number; }
      }
      i := i + 1;
    }
  }
}
