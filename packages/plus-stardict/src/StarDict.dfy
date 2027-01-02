// Plus.StarDict: dictionaries in the format of StarDict, as files. Nothing of a dictionary is held in memory: a search goes through the index from its beginning to its
// end, which takes well under a second for a million words, and an article is read from where it is.
//
//   var d :- StarDict.Open("/usr/share/stardict/dic/ana/ana.ifo");
//   var found :- StarDict.Find(d, StarDict.Is("house"), StarDict.IsWord("house"));      // the second one says what the first one does, and is there for the proof alone
//   if found != [] { var fields :- StarDict.Article(d, found[0]); }
//   var _ := StarDict.Close(d);
//
// A test says which words to find. It gets the bytes of a word where they are in a block of the file, so that a million words take no time to speak of.
// There is no code in C# here: what the files look like is in Plus.StarDictFormat and Plus.Dictzip.
module Plus.StarDict {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Compress
  import Dictzip
  import Files
  import F = StarDictFormat
  import Sort
  import Text
  import Utf8

  type Info = F.Info
  type Field = F.Field
  type Test = F.Test

  datatype Error =
    | File(error: Files.Error)
    // A file is not what it has to be. No words are found in it then, not even those before the damage.
    | NotValid(path: string, message: string)
    // The article has more bytes than the limit.
    | TooLarge(limit: nat)
    // The Watch wanted no more.
    | Stopped

  // For people.
  function Describe(error: Error): string {
    match error
    case File(e) => Files.Describe(e)
    case NotValid(path, message) => Text.Printable(path) + ": " + message
    case TooLarge(_) => "the article is too long"
    case Stopped => "stopped"
  }

  // ---------------------------------------------------------------- open and close

  // The chunks of a .dict.dz file. starts: where each one is, as Dictzip.Starts says it.
  datatype Chunks = Chunks(chunk: uint32, starts: seq<uint64>)

  // path: of the .ifo file without ".ifo". Several threads can use one at the same time.
  datatype Dictionary = Dictionary(path: string, info: Info, index: Files.PartReader, synonyms: Option<Files.PartReader>, articles: Files.PartReader, chunks: Option<Chunks>)
  {
    ghost predicate Valid() { chunks.Some? ==> chunks.value.chunk > 0 && 0 < |chunks.value.starts| <= 0x1_0000 }
  }

  const MostOfInfo: nat := 65536

  // path: of the .ifo file. Next to it are NAME.idx, NAME.dict or NAME.dict.dz, and NAME.syn when there are synonyms.
  method Open(path: string) returns (r: Result<Dictionary, Error>)
    ensures r.Success? ==> r.value.Valid()
  {
    if |path| < 4 || path[|path| - 4..] != ".ifo" { return Failure(NotValid(path, "the name does not end with .ifo")); }
    var base := path[..|path| - 4];
    var info :- OpenInfo(path);
    var index :- OpenFile(base + ".idx");
    var size := Files.LengthOf(index);
    if size != info.indexBytes {
      var _ := index.Close();
      return Failure(NotValid(base + ".idx", "it has another size than the .ifo file says"));
    }
    var synonyms: Option<Files.PartReader> := None;
    if info.synonyms > 0 {
      var file := OpenFile(base + ".syn");
      if file.Failure? { var _ := index.Close(); return Failure(file.error); }
      synonyms := Some(file.value);
    }
    var articles := OpenArticles(base);
    if articles.Failure? {
      var _ := index.Close();
      if synonyms.Some? { var _ := synonyms.value.Close(); }
      return Failure(articles.error);
    }
    return Success(Dictionary(base, info, index, synonyms, articles.value.0, articles.value.1));
  }

  method OpenFile(path: string) returns (r: Result<Files.PartReader, Error>) {
    var file := Files.OpenParts(path);
    return file.MapFailure(e => File(e));
  }

  method OpenInfo(path: string) returns (r: Result<Info, Error>) {
    var file :- OpenFile(path);
    var bytes := file.ReadAt(0, MostOfInfo + 1);
    var _ := file.Close();
    if bytes.Failure? { return Failure(File(bytes.error)); }
    if |bytes.value| > MostOfInfo { return Failure(NotValid(path, "it is too large for an .ifo file")); }
    var text := Utf8.Decode(bytes.value);
    if text.Failure? { return Failure(NotValid(path, "this is no text in UTF-8")); }
    return F.ReadInfo(text.value).MapFailure(message => NotValid(path, message));
  }

  method OpenArticles(base: string) returns (r: Result<(Files.PartReader, Option<Chunks>), Error>)
    ensures r.Success? && r.value.1.Some? ==> r.value.1.value.chunk > 0 && 0 < |r.value.1.value.starts| <= 0x1_0000
  {
    var plain := Files.OpenParts(base + ".dict");
    if plain.Success? { return Success((plain.value, None)); }
    if !plain.error.NotFound? { return Failure(File(plain.error)); }
    var path := base + ".dict.dz";
    var file :- OpenFile(path);
    var chunks := OpenChunks(file, path);
    if chunks.Failure? { var _ := file.Close(); return Failure(chunks.error); }
    return Success((file, Some(chunks.value)));
  }

  method OpenChunks(file: Files.PartReader, path: string) returns (r: Result<Chunks, Error>)
    ensures r.Success? ==> r.value.chunk > 0 && 0 < |r.value.starts| <= 0x1_0000
  {
    var bytes := file.ReadAt(0, Dictzip.MostOfHead as nat);
    if bytes.Failure? { return Failure(File(bytes.error)); }
    if |bytes.value| > Dictzip.MostOfHead as nat { return Failure(NotValid(path, Dictzip.NoDictzip)); }
    var read := Dictzip.ReadHead(bytes.value);
    if read.Failure? { return Failure(NotValid(path, read.error)); }
    var head := read.value;
    if head.sum.Some? && head.start >= 2 {
      var sum := Compress.Crc32(bytes.value[..head.start - 2]);
      if sum % 0x1_0000 != head.sum.value as uint32 { return Failure(NotValid(path, "its head is damaged")); }
    }
    var starts := Dictzip.Starts(head);
    var size := Files.LengthOf(file);
    if starts[|starts| - 1] as nat > size { return Failure(NotValid(path, "its end is missing")); }
    return Success(Chunks(head.chunk, starts));
  }

  // Closes all of its files. Closing twice is not an error.
  method Close(d: Dictionary) returns (r: Result<(), Error>) {
    var a := d.index.Close();
    var b: Result<(), Files.Error> := Success(());
    if d.synonyms.Some? { b := d.synonyms.value.Close(); }
    var c := d.articles.Close();
    return (if a.Failure? then a else if b.Failure? then b else c).MapFailure(e => File(e));
  }

  // ---------------------------------------------------------------- tests

  // Takes every word.
  function Every(): (test: Test)
    ensures F.Asks(test, EveryWord())
  { (block: seq<uint8>, from: uint32, to: uint32) => true }

  ghost function EveryWord(): seq<uint8> -> bool { _ => true }

  // Takes the words of which `means` is true. Each word is copied for it; a test that reads the block itself is faster, as Is does.
  function Those(means: seq<uint8> -> bool): (test: Test)
    ensures F.Asks(test, means)
  { (block: seq<uint8>, from: uint32, to: uint32) requires from <= to && to as int <= |block| <= Most => means(block[from..to]) }

  // Takes this word alone, letter by letter.
  function Is(word: string): (test: Test)
    ensures F.Asks(test, IsWord(word))
  {
    var bytes := Utf8.Encode(word);
    (block: seq<uint8>, from: uint32, to: uint32) requires from <= to && to as int <= |block| <= Most => IsAt(block, from, to, bytes)
  }

  ghost function IsWord(word: string): seq<uint8> -> bool { bytes => bytes == Utf8.Encode(word) }

  predicate IsAt(block: seq<uint8>, from: uint32, to: uint32, word: seq<uint8>)
    requires from <= to && to as int <= |block| <= Most
  { block[from..to] == word }
  by method {
    var n := Size(word);
    if to - from != n { return false; }
    var i := from;
    while i < to
      invariant from <= i <= to && block[from..i] == word[..i - from]
    {
      if block[i] != word[i - from] { assert block[from..to][i - from] != word[i - from]; return false; }
      i := i + 1;
    }
    return true;
  }

  // ---------------------------------------------------------------- searches

  // Asked many times during a search: GoesOn says false when nobody waits for the result any more, and the search ends with Stopped.
  trait {:termination false} Watch extends object {
    method GoesOn() returns (goesOn: bool)
  }

  // position: the number of the word in the index, from 0 on. isWord: the test took this word; otherwise it took a synonym of it only.
  datatype Entry = Entry(word: string, offset: uint64, size: uint32, position: uint32, isWord: bool)

  // So many bytes at a time. Arrays from 85,000 bytes on cost .NET more.
  const BlockSize: uint32 := 65536

  // All words of the index that the test takes, and those with a synonym that it takes, in the order of the index, each of them once.
  //
  // The whole index and all synonyms were read then, and are as they have to be: as many as the .ifo file says, all in UTF-8, and every synonym with a word. So damage anywhere is NotValid,
  // whatever is searched for. means: what the test says about a word alone; for tests of your own, see Asks in Plus.StarDictFormat.
  method Find(d: Dictionary, test: Test, ghost means: seq<uint8> -> bool, watch: Option<Watch> := None) returns (r: Result<seq<Entry>, Error>)
    requires F.Asks(test, means)
    ensures r.Success? ==> IsFound(d.info, means, r.value)
  {
    ghost var synonyms: seq<F.Raw> := [];
    var also: seq<uint32> := [];
    if d.synonyms.Some? {
      var hits, all := Scan(d.synonyms.value, d.path + ".syn", F.SynonymWidth, d.info.synonyms, Some(d.info.words), test, means, [], watch);
      if hits.Failure? { return Failure(hits.error); }
      synonyms := all;
      also := Targets(hits.value, synonyms, means);
    } else if d.info.synonyms != 0 { return Failure(NotValid(d.path + ".syn", "it is missing")); }
    var width := F.IndexWidth(d.info.isWide);
    var hits, index := Scan(d.index, d.path + ".idx", width, d.info.words, None, test, means, also, watch);
    if hits.Failure? { return Failure(hits.error); }
    var entries := EntriesOf(hits.value, index, means, also, width as nat);
    assert IsIndex(d.info, index) && AreSynonyms(d.info, synonyms) && IsSearch(index, synonyms, means, entries);
    return Success(entries);
  }

  // The words of the index that the test takes, in its order, and then the synonyms that it takes: for words that are like another one.
  // What Find says about the whole index goes for this too.
  method Words(d: Dictionary, test: Test, ghost means: seq<uint8> -> bool, watch: Option<Watch> := None) returns (r: Result<seq<string>, Error>)
    requires F.Asks(test, means)
    ensures r.Success? ==> AreWords(d.info, means, r.value)
  {
    var hits, index := Scan(d.index, d.path + ".idx", F.IndexWidth(d.info.isWide), d.info.words, None, test, means, [], watch);
    if hits.Failure? { return Failure(hits.error); }
    if d.synonyms.None? {
      if d.info.synonyms != 0 { return Failure(NotValid(d.path + ".syn", "it is missing")); }
      assert AreSynonyms(d.info, []) && F.Chosen([], means, []) == [] && TextsOf(hits.value) + [] == TextsOf(hits.value);
      return Success(TextsOf(hits.value));
    }
    var more, synonyms := Scan(d.synonyms.value, d.path + ".syn", F.SynonymWidth, d.info.synonyms, Some(d.info.words), test, means, [], watch);
    if more.Failure? { return Failure(more.error); }
    assert IsIndex(d.info, index) && AreSynonyms(d.info, synonyms);
    return Success(TextsOf(hits.value) + TextsOf(more.value));
  }

  // There is a whole index, and there are all its synonyms, in which a search finds these.
  ghost predicate IsFound(info: Info, means: seq<uint8> -> bool, entries: seq<Entry>) {
    exists index: seq<F.Raw>, synonyms: seq<F.Raw> :: IsIndex(info, index) && AreSynonyms(info, synonyms) && IsSearch(index, synonyms, means, entries)
  }

  ghost predicate AreWords(info: Info, means: seq<uint8> -> bool, words: seq<string>) {
    exists index: seq<F.Raw>, synonyms: seq<F.Raw> ::
      IsIndex(info, index) && AreSynonyms(info, synonyms) && words == TextsOf(F.Chosen(index, means, [])) + TextsOf(F.Chosen(synonyms, means, []))
  }

  ghost predicate IsIndex(info: Info, index: seq<F.Raw>) { |index| == info.words as nat && F.Fit(index, F.IndexWidth(info.isWide) as nat) }

  ghost predicate AreSynonyms(info: Info, synonyms: seq<F.Raw>) {
    |synonyms| == info.synonyms as nat && F.Fit(synonyms, F.SynonymWidth as nat) && forall s <- synonyms :: F.U32(s.numbers, 0) < info.words
  }

  // Number k of the index belongs to one of the synonyms that are meant.
  ghost predicate IsMeant(k: uint32, synonyms: seq<F.Raw>, means: seq<uint8> -> bool)
    requires F.Fit(synonyms, 4)
  { exists s <- synonyms :: means(s.word) && F.U32(s.numbers, 0) == k }

  ghost predicate IsSearch(index: seq<F.Raw>, synonyms: seq<F.Raw>, means: seq<uint8> -> bool, entries: seq<Entry>)
    requires |index| <= 0xFFFF_FFFF && F.Fit(synonyms, 4) && (F.Fit(index, 8) || F.Fit(index, 12))
  {
    exists also: seq<uint32> :: F.IsAscending(also) && (forall k: uint32 :: k in also <==> IsMeant(k, synonyms, means)) && AreEntries(F.Chosen(index, means, also), entries)
  }

  ghost predicate AreEntries(hits: seq<F.Hit>, entries: seq<Entry>) {
    |hits| == |entries| && forall i | 0 <= i < |hits| :: (|hits[i].raw.numbers| == 8 || |hits[i].raw.numbers| == 12) && entries[i] == EntryOf(hits[i])
  }

  function EntryOf(hit: F.Hit): Entry
    requires |hit.raw.numbers| == 8 || |hit.raw.numbers| == 12
  { var r := F.RecordOfRaw(hit.raw); Entry(r.word, r.offset, r.size, hit.position, hit.isWord) }

  function TextsOf(hits: seq<F.Hit>): seq<string> { seq(|hits|, i requires 0 <= i < |hits| => F.TextOf(hits[i].raw.word)) }

  // Goes through a whole file, block by block: block i begins where the records of those before it end. All that is read is the file of the records `all`, and no other records:
  // that is what the two ensures about `bytes` and ReadAll say.
  method Scan(file: Files.PartReader, path: string, width: uint32, expected: uint32, targets: Option<uint32>, test: Test, ghost means: seq<uint8> -> bool, also: seq<uint32>, watch: Option<Watch>)
    returns (r: Result<seq<F.Hit>, Error>, ghost all: seq<F.Raw>)
    requires 4 <= width <= 12 && (targets.Some? ==> width == 4) && F.Asks(test, means) && F.IsAscending(also)
    ensures r.Success? ==> |all| == expected as int && F.Fit(all, width as nat) && r.value == F.Chosen(all, means, also)
    ensures r.Success? ==> F.ReadAll(F.WriteAll(all), width as nat) == Success(all)
    ensures r.Success? && targets.Some? ==> forall x <- all :: F.U32(x.numbers, 0) < targets.value
  {
    var hits := new Buffer<F.Hit>();
    var position, next: uint32 := 0, 0;
    var offset: nat := 0;
    ghost var bytes: seq<uint8> := [];
    all := [];
    while true
      invariant |all| == position as int <= expected as int && F.IsBehind(also, next, position)
      invariant hits.Valid() && fresh(hits.Own()) && hits.all == F.Chosen(all, means, also)
      invariant bytes == F.WriteAll(all) && |bytes| == offset && F.Fit(all, width as nat)
      invariant targets.Some? ==> forall x <- all :: F.U32(x.numbers, 0) < targets.value
      decreases expected - position
    {
      if watch.Some? {
        var goesOn := watch.value.GoesOn();
        if !goesOn { return Failure(Stopped), all; }
      }
      var read := file.ReadAt(offset, BlockSize as nat);
      if read.Failure? { return Failure(File(read.error)), all; }
      var block := read.value;
      var size := Size(block);
      var problem, used, now, after, seen := F.ScanBlock(block, width, all, position, expected, targets, test, means, also, next, hits);
      if problem != "" { return Failure(NotValid(path, problem)), all; }
      if used == 0 && size >= BlockSize { return Failure(NotValid(path, F.NoWord)), all; }
      assert used > 0 ==> |seen| > 0;
      F.BlocksJoin(bytes, block[..used], all, seen, width as nat);
      bytes := bytes + block[..used];
      all := all + seen;
      position, next, offset := now, after, offset + used as nat;
      if size < BlockSize {
        if used != size { return Failure(NotValid(path, F.Cut)), all; }
        break;
      }
    }
    if position != expected { return Failure(NotValid(path, "it has fewer records than the .ifo file says")), all; }
    F.ReadWrite(all, width as nat);
    var found := hits.Contents();
    return Success(found), all;
  }

  // The numbers that these synonyms belong to, each of them once, the smallest first.
  method Targets(hits: seq<F.Hit>, ghost synonyms: seq<F.Raw>, ghost means: seq<uint8> -> bool) returns (also: seq<uint32>)
    requires |synonyms| <= 0xFFFF_FFFF && F.Fit(synonyms, 4) && hits == F.Chosen(synonyms, means, [])
    ensures F.IsAscending(also) && forall k: uint32 :: k in also <==> IsMeant(k, synonyms, means)
  {
    ChosenAre(synonyms, means);
    var all := seq(|hits|, i requires 0 <= i < |hits| => F.U32(hits[i].raw.numbers, 0));
    forall k: uint32 ensures k in all <==> IsMeant(k, synonyms, means) {
      if k in all { var i :| 0 <= i < |all| && all[i] == k; assert hits[i] in hits; }
      if IsMeant(k, synonyms, means) {
        var s :| s in synonyms && means(s.word) && F.U32(s.numbers, 0) == k;
        var hit :| hit in hits && hit.raw == s;
        var i :| 0 <= i < |hits| && hits[i] == hit;
        assert all[i] == k;
      }
    }
    also := Ascending(all);
  }

  // What was taken without numbers of its own are the records that are meant.
  lemma ChosenAre(rs: seq<F.Raw>, means: seq<uint8> -> bool)
    requires |rs| <= 0xFFFF_FFFF
    ensures forall hit <- F.Chosen(rs, means, []) :: hit.raw in rs && means(hit.raw.word)
    ensures forall x <- rs | means(x.word) :: exists hit <- F.Chosen(rs, means, []) :: hit.raw == x
  {
    if |rs| > 0 {
      var front, last := rs[..|rs| - 1], rs[|rs| - 1];
      assert rs == front + [last];
      ChosenAre(front, means);
      var hit := F.Hit((|rs| - 1) as uint32, last, true);
      if means(last.word) { assert F.Chosen(rs, means, []) == F.Chosen(front, means, []) + [hit]; assert hit in F.Chosen(rs, means, []); }
      forall x <- rs | means(x.word) ensures exists hit <- F.Chosen(rs, means, []) :: hit.raw == x {
        if x in front { var h :| h in F.Chosen(front, means, []) && h.raw == x; assert h in F.Chosen(rs, means, []); }
      }
    }
  }

  method Ascending(numbers: seq<uint32>) returns (r: seq<uint32>)
    ensures F.IsAscending(r) && forall k :: k in r <==> k in numbers
  {
    var order := (a: uint32, b: uint32) => a <= b;
    var sorted := Sort.Sorted(numbers, order);
    Sort.SortedIsSorted(numbers, order);
    Sort.SortedIsPermutation(numbers, order);
    var out := new Buffer<uint32>();
    var n := Size(sorted);
    var last: Option<uint32> := None;
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own()) && F.IsAscending(out.all)
      invariant last == (if i == 0 then None else Some(sorted[i - 1]))
      invariant i == 0 ==> out.all == []
      invariant i > 0 ==> |out.all| > 0 && out.all[|out.all| - 1] == sorted[i - 1]
      invariant forall k :: k in out.all <==> k in sorted[..i]
    {
      assert sorted[..i + 1] == sorted[..i] + [sorted[i]];
      var x := sorted[i];
      if last != Some(x) {
        assert i > 0 ==> order(sorted[i - 1], sorted[i]);
        assert forall k | 0 <= k < |out.all| :: out.all[k] <= out.all[|out.all| - 1] < x;
        out.Put(x);
      }
      last := Some(x);
    }
    assert sorted[..n] == sorted;
    r := out.Contents();
    forall k ensures k in r <==> k in numbers { assert multiset(sorted)[k] == multiset(numbers)[k]; }
  }

  method EntriesOf(hits: seq<F.Hit>, ghost index: seq<F.Raw>, ghost means: seq<uint8> -> bool, ghost also: seq<uint32>, ghost width: nat) returns (entries: seq<Entry>)
    requires |index| <= 0xFFFF_FFFF && (width == 8 || width == 12) && F.Fit(index, width) && hits == F.Chosen(index, means, also)
    ensures AreEntries(hits, entries)
  {
    HitsFit(index, means, also, width);
    assert forall i | 0 <= i < |hits| :: hits[i] in hits;
    entries := seq(|hits|, i requires 0 <= i < |hits| => EntryOf(hits[i]));
  }

  lemma HitsFit(rs: seq<F.Raw>, means: seq<uint8> -> bool, also: seq<uint32>, width: nat)
    requires |rs| <= 0xFFFF_FFFF && F.Fit(rs, width)
    ensures forall hit <- F.Chosen(rs, means, also) :: |hit.raw.numbers| == width
  { if |rs| > 0 { HitsFit(rs[..|rs| - 1], means, also, width); } }

  // ---------------------------------------------------------------- articles

  // The fields of an article. most: how many bytes it can have.
  method Article(d: Dictionary, entry: Entry, most: uint32 := 0x100_0000) returns (r: Result<seq<Field>, Error>)
    requires d.Valid() && most < 0x7FFF_FFFF
  {
    var bytes :- Bytes(d, entry.offset as nat, entry.size, most);
    return F.ReadArticle(bytes, d.info.types).MapFailure(message => NotValid(d.path + ".dict", message));
  }

  const Outside := "an article is not within the file"

  // The bytes from `offset` on, out of the chunks when the file is compressed.
  method Bytes(d: Dictionary, offset: nat, size: uint32, most: uint32) returns (r: Result<seq<uint8>, Error>)
    requires d.Valid()
    ensures r.Success? ==> |r.value| == size as int <= most as int
  {
    if size > most { return Failure(TooLarge(most as nat)); }
    if d.chunks.Some? {
      ghost var unpacked;
      r, unpacked := FromChunks(d.articles, d.path + ".dict.dz", d.chunks.value, offset, size as nat);
      return r;
    }
    var read := d.articles.ReadAt(offset, size as nat);
    if read.Failure? { return Failure(File(read.error)); }
    if |read.value| != size as int { return Failure(NotValid(d.path + ".dict", Outside)); }
    return Success(read.value);
  }

  // unpacked: the chunks that were needed. Whatever the others are, when together they are the whole text, this is the piece of it that was wanted.
  method FromChunks(file: Files.PartReader, path: string, chunks: Chunks, offset: nat, size: nat) returns (r: Result<seq<uint8>, Error>, ghost unpacked: seq<seq<uint8>>)
    requires chunks.chunk > 0 && 0 < |chunks.starts| <= 0x1_0000
    ensures r.Success? ==> |r.value| == size
    ensures r.Success? && size > 0 ==> IsPiece(r.value, unpacked, offset, size, chunks.chunk as nat)
  {
    unpacked := [];
    if size == 0 { return Success([]), unpacked; }
    var chunk, starts := chunks.chunk as nat, chunks.starts;
    var part := Dictzip.PartFor(offset, size, chunk);
    var end := part.first + part.count;
    if end >= |starts| { return Failure(NotValid(path, Outside)), unpacked; }
    var from := starts[part.first] as nat;
    if starts[end] as nat < from { return Failure(NotValid(path, Outside)), unpacked; }
    var length := starts[end] as nat - from;
    var read := file.ReadAt(from, length);
    if read.Failure? { return Failure(File(read.error)), unpacked; }
    var packed := read.value;
    if |packed| != length { return Failure(NotValid(path, "its end is missing")), unpacked; }
    var out := new Buffer<uint8>(8192);
    for i := part.first to end
      invariant out.Valid() && fresh(out.Own()) && out.all == Dictzip.Joined(unpacked) && |unpacked| == i - part.first
    {
      var a, b := starts[i] as nat, starts[i + 1] as nat;
      if !(from <= a <= b <= from + length) { return Failure(NotValid(path, Outside)), unpacked; }
      var one := Compress.Inflate(packed[a - from..b - from], chunk);
      if one.Failure? || (|one.value| != chunk && i + 2 < |starts|) { return Failure(NotValid(path, "a chunk of it is damaged")), unpacked; }
      out.PutAll(one.value);
      assert (unpacked + [one.value])[..|unpacked|] == unpacked;
      unpacked := unpacked + [one.value];
    }
    var all := out.Contents();
    if |all| < part.skip + size { return Failure(NotValid(path, Outside)), unpacked; }
    r := Success(all[part.skip..part.skip + size]);
    forall chunks | Dictzip.AreChunks(chunks, chunk) && offset + size <= |Dictzip.Joined(chunks)| && end <= |chunks| && chunks[part.first..end] == unpacked
      ensures r.value == Dictzip.Joined(chunks)[offset..offset + size]
    { Dictzip.PartIsRight(chunks, chunk, offset, size); }
  }

  ghost predicate IsPiece(piece: seq<uint8>, unpacked: seq<seq<uint8>>, offset: nat, size: nat, chunk: nat)
    requires chunk > 0 && size > 0
  {
    var part := Dictzip.PartFor(offset, size, chunk);
    forall chunks | Dictzip.AreChunks(chunks, chunk) && offset + size <= |Dictzip.Joined(chunks)| && part.first + part.count <= |chunks| && chunks[part.first..part.first + part.count] == unpacked ::
      piece == Dictzip.Joined(chunks)[offset..offset + size]
  }
}
