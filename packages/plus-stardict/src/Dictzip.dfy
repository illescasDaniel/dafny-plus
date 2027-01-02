// Plus.Dictzip: .dz files, which are .gz files that can be read from any place. Pure, and verified: the head of such a file, and which of its chunks have the bytes that
// somebody wants. Each chunk was packed so that it can be unpacked without those before it (Compress.Inflate); the head says how large each one is.
module Plus.Dictzip {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers

  // chunk: how many bytes are in each one, unpacked; the last one can have fewer. sizes: how many it takes in the file. start: where the first one begins.
  // sum: what the head says about itself, when it does: the lower half of the CRC-32 of the bytes before the last two.
  datatype Head = Head(chunk: uint32, sizes: seq<uint16>, start: uint32, sum: Option<uint16>)
  {
    ghost predicate Valid() { 0 < chunk <= 0xFFFF && |sizes| <= 0xFFFF }
  }

  // A head has 12 bytes, up to 65,535 of an extra field, and two names. So with this many bytes of a file the head is there, if the names are as short as they usually are.
  const MostOfHead: uint32 := 0x2_0000

  const NoDictzip := "this is no dictzip file"

  function U16(bytes: seq<uint8>, i: uint32): uint16
    requires i as int + 2 <= |bytes| <= Most
  { bytes[i] as uint16 + bytes[i + 1] as uint16 * 0x100 }

  function Le16(n: uint16): (r: seq<uint8>)
    ensures |r| == 2
  { [(n % 0x100) as uint8, (n / 0x100) as uint8] }

  // From the first bytes of the file. RFC 1952 has the format, and `man dictzip` the extra field "RA".
  function ReadHead(bytes: seq<uint8>): (r: Result<Head, string>)
    requires |bytes| <= Most
    ensures r.Success? ==> r.value.Valid() && r.value.start as int <= |bytes|
  {
    if |bytes| < 12 || bytes[0] != 0x1f || bytes[1] != 0x8b || bytes[2] != 8 || bytes[3] / 4 % 2 == 0 then Failure(NoDictzip)
    else
      var flags, end := bytes[3], 12 + U16(bytes, 10) as uint32;
      if end as int > |bytes| then Failure(NoDictzip)
      else
        var at :- FindChunks(bytes, 12, end);
        var chunk, count := U16(bytes, at + 6) as uint32, U16(bytes, at + 8) as uint32;
        // Of the field: two letters, its length, a version, and then these two.
        if U16(bytes, at + 4) != 1 || chunk == 0 || U16(bytes, at + 2) as uint32 != 6 + 2 * count then Failure(NoDictzip)
        else
          var afterName :- if flags / 8 % 2 == 1 then AfterZero(bytes, end) else Success(end);
          var afterNote :- if flags / 16 % 2 == 1 then AfterZero(bytes, afterName) else Success(afterName);
          var hasSum := flags / 2 % 2 == 1;
          if hasSum && afterNote as int + 2 > |bytes| then Failure(NoDictzip)
          else Success(Head(chunk, SizesAt(bytes, at + 10, count), if hasSum then afterNote + 2 else afterNote, if hasSum then Some(U16(bytes, afterNote)) else None))
  }

  // The extra field has parts: two letters, a length, and so many bytes. That of dictzip is called RA.
  function {:tailrecursion} FindChunks(bytes: seq<uint8>, i: uint32, end: uint32): (r: Result<uint32, string>)
    requires i <= end && end as int <= |bytes| <= Most
    ensures r.Success? ==> r.value as int + 10 <= end as int && r.value as int + 4 + U16(bytes, r.value + 2) as int <= end as int
    decreases end - i
  {
    if end - i < 4 then Failure(NoDictzip)
    else
      var size := U16(bytes, i + 2) as uint32;
      if end - i - 4 < size then Failure(NoDictzip)
      else if bytes[i] == 'R' as uint8 && bytes[i + 1] == 'A' as uint8 then (if size < 6 then Failure(NoDictzip) else Success(i))
      else FindChunks(bytes, i + 4 + size, end)
  }

  function {:tailrecursion} AfterZero(bytes: seq<uint8>, i: uint32): (r: Result<uint32, string>)
    requires i as int <= |bytes| <= Most
    ensures r.Success? ==> i < r.value && r.value as int <= |bytes|
    decreases |bytes| - i as int
  { if i as int == |bytes| then Failure(NoDictzip) else if bytes[i] == 0 then Success(i + 1) else AfterZero(bytes, i + 1) }

  function SizesAt(bytes: seq<uint8>, i: uint32, count: uint32): (r: seq<uint16>)
    requires i as int + 2 * count as int <= |bytes| <= Most
    ensures |r| == count as int
  {
    if count == 0 then [] else SizesAt(bytes, i, count - 1) + [U16(bytes, i + 2 * (count - 1))]
  } by method {
    var out := new Buffer<uint16>(1024);
    for k: uint32 := 0 to count
      invariant out.Valid() && fresh(out.Own()) && out.all == SizesAt(bytes, i, k)
    { out.Put(U16(bytes, i + 2 * k)); }
    var all := out.Contents();
    return all;
  }

  // The head of a new file, without a name. An extra field has room for 32,762 chunks.
  function WriteHead(chunk: uint16, sizes: seq<uint16>): (r: seq<uint8>)
    requires |sizes| <= 32_762
  {
    [0x1f, 0x8b, 8, 4, 0, 0, 0, 0, 2, 3] + Le16((2 * |sizes| + 10) as uint16) + ['R' as uint8, 'A' as uint8] + Le16((2 * |sizes| + 6) as uint16) + [1, 0] + Le16(chunk) + Le16(|sizes| as uint16) + WriteSizes(sizes)
  }

  function WriteSizes(sizes: seq<uint16>): (r: seq<uint8>)
    ensures |r| == 2 * |sizes|
  {
    if |sizes| == 0 then [] else WriteSizes(sizes[..|sizes| - 1]) + Le16(sizes[|sizes| - 1])
  } by method {
    var out := new Buffer<uint8>(1024);
    for i := 0 to |sizes|
      invariant out.Valid() && fresh(out.Own()) && out.all == WriteSizes(sizes[..i])
    {
      assert sizes[..i + 1][..i] == sizes[..i];
      out.PutAll(Le16(sizes[i]));
    }
    assert sizes[..|sizes|] == sizes;
    var all := out.Contents();
    return all;
  }

  // The head is read as it was written, whatever is behind it.
  lemma HeadBack(chunk: uint16, sizes: seq<uint16>, rest: seq<uint8>)
    requires 0 < chunk && |sizes| <= 32_762 && |WriteHead(chunk, sizes) + rest| <= Most
    ensures ReadHead(WriteHead(chunk, sizes) + rest) == Success(Head(chunk as uint32, sizes, |WriteHead(chunk, sizes)| as uint32, None))
  {
    var n, front := |sizes|, Front(chunk, |sizes|);
    var bytes := WriteHead(chunk, sizes) + rest;
    assert bytes == front + WriteSizes(sizes) + rest;
    FrontBack(chunk, n, bytes);
    SizesBack(front, sizes, rest);
    assert FindChunks(bytes, 12, 22 + 2 * n as uint32) == Success(12);
  }

  // What is before the sizes.
  ghost function Front(chunk: uint16, n: nat): (r: seq<uint8>)
    requires n <= 32_762
    ensures |r| == 22
  {
    [0x1f, 0x8b, 8, 4, 0, 0, 0, 0, 2, 3] + Le16((2 * n + 10) as uint16) + ['R' as uint8, 'A' as uint8] + Le16((2 * n + 6) as uint16) + [1, 0] + Le16(chunk) + Le16(n as uint16)
  }

  lemma FrontBack(chunk: uint16, n: nat, bytes: seq<uint8>)
    requires n <= 32_762 && Front(chunk, n) <= bytes && |bytes| <= Most
    ensures bytes[..4] == [0x1f, 0x8b, 8, 4] && bytes[12..14] == ['R' as uint8, 'A' as uint8]
    ensures U16(bytes, 10) as int == 10 + 2 * n && U16(bytes, 14) as int == 6 + 2 * n && U16(bytes, 16) == 1 && U16(bytes, 18) == chunk && U16(bytes, 20) as int == n
  {
    var front := Front(chunk, n);
    assert forall i | 0 <= i < 22 :: bytes[i] == front[i];
  }

  lemma SizesBack(before: seq<uint8>, sizes: seq<uint16>, rest: seq<uint8>)
    requires |before + WriteSizes(sizes) + rest| <= Most
    ensures SizesAt(before + WriteSizes(sizes) + rest, |before| as uint32, |sizes| as uint32) == sizes
    decreases |sizes|
  {
    if |sizes| > 0 {
      var front, last := sizes[..|sizes| - 1], sizes[|sizes| - 1];
      var bytes := before + WriteSizes(sizes) + rest;
      assert bytes == before + WriteSizes(front) + (Le16(last) + rest);
      SizesBack(before, front, Le16(last) + rest);
      var at := |before| + 2 * (|sizes| - 1);
      assert bytes[at] == Le16(last)[0] && bytes[at + 1] == Le16(last)[1];
      assert U16(bytes, at as uint32) == last;
      assert sizes == front + [last];
    }
  }

  // ---------------------------------------------------------------- where the chunks are in the file

  ghost function Total(sizes: seq<uint16>): nat { if |sizes| == 0 then 0 else Total(sizes[..|sizes| - 1]) + sizes[|sizes| - 1] as nat }

  // starts[i]: where chunk i begins in the file; the last number is where the chunks end.
  method Starts(head: Head) returns (starts: seq<uint64>)
    requires head.Valid()
    ensures |starts| == |head.sizes| + 1 && forall i | 0 <= i < |starts| :: starts[i] as nat == head.start as nat + Total(head.sizes[..i])
  {
    var out := new Buffer<uint64>(1024);
    var n := Size(head.sizes);
    var at: uint64 := head.start as uint64;
    out.Put(at);
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own()) && |out.all| == i as int + 1 && at as nat == head.start as nat + Total(head.sizes[..i]) <= 0xFFFF_FFFF + i as nat * 0xFFFF
      invariant forall k | 0 <= k <= i as int :: out.all[k] as nat == head.start as nat + Total(head.sizes[..k])
    {
      assert head.sizes[..i + 1][..i] == head.sizes[..i];
      at := at + head.sizes[i] as uint64;
      out.Put(at);
    }
    starts := out.Contents();
  }

  // ---------------------------------------------------------------- which chunks have these bytes

  // `count` chunks from number `first` on. What is wanted begins after `skip` bytes of what they give together.
  datatype Part = Part(first: nat, count: nat, skip: nat)

  function PartFor(offset: nat, size: nat, chunk: nat): Part
    requires 0 < chunk
  {
    if size == 0 then Part(offset / chunk, 0, 0)
    else
      assert offset / chunk <= (offset + size - 1) / chunk by { Quotients(offset, size, chunk); }
      Part(offset / chunk, (offset + size - 1) / chunk - offset / chunk + 1, offset % chunk)
  }

  function Joined(chunks: seq<seq<uint8>>): seq<uint8> { if |chunks| == 0 then [] else Joined(chunks[..|chunks| - 1]) + chunks[|chunks| - 1] }

  // Every chunk is full, but for the last one.
  ghost predicate AreChunks(chunks: seq<seq<uint8>>, chunk: nat) { forall i | 0 <= i < |chunks| :: |chunks[i]| <= chunk && (i < |chunks| - 1 ==> |chunks[i]| == chunk) }

  // Chunk number i has some of the bytes that are wanted.
  ghost predicate HasSome(i: nat, offset: nat, size: nat, chunk: nat) { i * chunk < offset + size && offset < (i + 1) * chunk }

  // These chunks have exactly the bytes that are wanted, and each of them has some.
  lemma PartIsRight(chunks: seq<seq<uint8>>, chunk: nat, offset: nat, size: nat)
    requires 0 < chunk && 0 < size && AreChunks(chunks, chunk) && offset + size <= |Joined(chunks)|
    ensures var p := PartFor(offset, size, chunk);
      && p.first + p.count <= |chunks|
      && p.skip + size <= |Joined(chunks[p.first..p.first + p.count])|
      && Joined(chunks[p.first..p.first + p.count])[p.skip..p.skip + size] == Joined(chunks)[offset..offset + size]
      && forall i | p.first <= i < p.first + p.count :: HasSome(i, offset, size, chunk)
  {
    var p := PartFor(offset, size, chunk);
    var end := p.first + p.count;
    LengthOfJoined(chunks, chunk);
    Within(offset + size - 1, |chunks|, chunk);
    Quotients(offset, size, chunk);
    assert end == (offset + size - 1) / chunk + 1 <= |chunks|;
    var before, mine, rest := chunks[..p.first], chunks[p.first..end], chunks[end..];
    assert chunks == (before + mine) + rest;
    JoinedOfTwo(before + mine, rest);
    JoinedOfTwo(before, mine);
    FullLength(chunks, chunk, p.first);
    forall i | p.first <= i < end ensures HasSome(i, offset, size, chunk) { Between(offset, size, chunk, i); }
    if end == |chunks| { assert rest == []; } else { FullLength(chunks, chunk, end); assert chunks[..end] == before + mine; }
    Middle(Joined(before), Joined(mine), Joined(rest), p.skip, size, offset);
  }

  lemma Middle(a: seq<uint8>, b: seq<uint8>, c: seq<uint8>, skip: nat, size: nat, offset: nat)
    requires |a| + skip == offset && skip + size <= |b|
    ensures b[skip..skip + size] == (a + b + c)[offset..offset + size]
  {}

  lemma Quotients(offset: nat, size: nat, chunk: nat)
    requires 0 < chunk && 0 < size
    ensures offset / chunk <= (offset + size - 1) / chunk
    ensures offset / chunk * chunk + offset % chunk == offset && offset + size <= ((offset + size - 1) / chunk + 1) * chunk
  {
    DivMod(offset, chunk);
    DivMod(offset + size - 1, chunk);
    if (offset + size - 1) / chunk < offset / chunk { Times((offset + size - 1) / chunk + 1, offset / chunk, chunk); }
  }

  lemma DivMod(n: nat, chunk: nat)
    requires 0 < chunk
    ensures n / chunk * chunk + n % chunk == n && n < (n / chunk + 1) * chunk
  {}

  lemma Times(a: nat, b: nat, chunk: nat)
    requires a <= b
    ensures a * chunk <= b * chunk
  {}

  lemma Between(offset: nat, size: nat, chunk: nat, i: nat)
    requires 0 < chunk && 0 < size && offset / chunk <= i <= (offset + size - 1) / chunk
    ensures HasSome(i, offset, size, chunk)
  {
    DivMod(offset, chunk);
    DivMod(offset + size - 1, chunk);
    Times(offset / chunk + 1, i + 1, chunk);
    Times(i, (offset + size - 1) / chunk, chunk);
  }

  lemma Within(n: nat, count: nat, chunk: nat)
    requires 0 < chunk && n <= count * chunk
    ensures n / chunk <= count && (n < count * chunk ==> n / chunk < count)
  {
    DivMod(n, chunk);
    if n / chunk > count { Times(count + 1, n / chunk, chunk); }
  }

  lemma LengthOfJoined(chunks: seq<seq<uint8>>, chunk: nat)
    requires AreChunks(chunks, chunk)
    ensures |Joined(chunks)| <= |chunks| * chunk
  {
    if |chunks| > 0 {
      FullLength(chunks, chunk, |chunks| - 1);
      assert |chunks| * chunk == (|chunks| - 1) * chunk + chunk;
    }
  }

  lemma FullLength(chunks: seq<seq<uint8>>, chunk: nat, n: nat)
    requires AreChunks(chunks, chunk) && n < |chunks|
    ensures |Joined(chunks[..n])| == n * chunk
    decreases n
  {
    if n > 0 {
      assert chunks[..n][..n - 1] == chunks[..n - 1];
      FullLength(chunks, chunk, n - 1);
      assert n * chunk == (n - 1) * chunk + chunk;
    }
  }

  lemma JoinedOfTwo(a: seq<seq<uint8>>, b: seq<seq<uint8>>)
    ensures Joined(a + b) == Joined(a) + Joined(b)
    decreases |b|
  {
    if |b| == 0 { assert a + b == a; }
    else { assert (a + b)[..|a + b| - 1] == a + b[..|b| - 1]; JoinedOfTwo(a, b[..|b| - 1]); }
  }
}
