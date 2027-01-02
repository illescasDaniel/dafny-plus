module PlusStarDictTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Compress = Plus.Compress
  import Dictzip = Plus.Dictzip
  import F = Plus.StarDictFormat
  import Files = Plus.Files
  import Format = Plus.Format
  import StarDict = Plus.StarDict
  import Utf8 = Plus.Utf8

  method Folder() returns (folder: string) {
    var made := Files.MakeTemporary();
    expect made.Success?;
    return made.value;
  }

  method Save(path: string, bytes: seq<uint8>) {
    var saved := Files.WriteBytes(path, bytes);
    expect saved.Success?;
  }

  // ---------------------------------------------------------------- the formats

  const Ifo := "StarDict's dict ifo file\nversion=3.0.0\r\nbookname=Ana's words\nwordcount=2\nidxfilesize=30\nsametypesequence=h\nauthor=Ana\n"

  method {:test} InfoIsStrict() {
    expect F.ReadInfo(Ifo) == Success(F.Info("Ana's words", 2, 0, 30, "h", false, [("author", "Ana")]));
    var info := F.Info("x", 3, 4, 5, "", true, [("email", "a@example.com")]);
    expect F.ReadInfo(F.WriteInfo(info)) == Success(info);
    var start := "StarDict's dict ifo file\nversion=2.4.2\n";
    var rest := "bookname=x\nwordcount=1\nidxfilesize=5\n";
    expect F.ReadInfo(start + rest).Success?;
    var wrong := ["", "StarDict\n" + rest, "StarDict's dict ifo file\n" + rest, "StarDict's dict ifo file\nversion=4\n" + rest, start + "wordcount=1\nidxfilesize=5\n", start + rest + "wordcount=1\n",
                  start + rest + "nothing\n", start + rest + "idxoffsetbits=64\n", start + rest + "idxoffsetbits=16\n", start + rest + "sametypesequence=h1\n", start + rest + "synwordcount=-1\n",
                  start + rest + "synwordcount=4294967296\n", start + "bookname=x\nwordcount=many\nidxfilesize=5\n", start + rest + "=x\n"];
    for i := 0 to |wrong| { expect F.ReadInfo(wrong[i]).Failure?, Format.Nat(i); }
  }

  method {:test} RecordsAreBytes() {
    var ab: seq<uint8> := [97, 98, 0, 0, 0, 1, 2, 0, 0, 0, 7];
    expect F.WriteIndex([F.Record("ab", 258, 7)]) == ab;
    expect F.ReadIndex(ab) == Success([F.Record("ab", 258, 7)]);
    expect F.ReadIndex(ab[..|ab| - 1]).Failure? && F.ReadIndex(ab[..2]).Failure? && F.ReadIndex([0] + ab).Failure? && F.ReadIndex([0xFF] + ab).Failure?;
    var far := [F.Record("ñandú", 0x1_0000_0002, 9), F.Record("b", 3, 4)];
    expect F.ReadIndex(F.WriteIndex(far, true), true) == Success(far);
    var synonyms := [F.Synonym("x", 1), F.Synonym("日本", 0)];
    expect F.ReadSynonyms(F.WriteSynonyms(synonyms)) == Success(synonyms);
  }

  method {:test} ArticlesHaveFields() {
    var text, sound := F.Field('m', [104, 105]), F.Field('W', [1, 0, 2]);
    expect F.WriteArticle([text, sound], "") == [109, 104, 105, 0, 87, 0, 0, 0, 3, 1, 0, 2];
    expect F.ReadArticle([109, 104, 105, 0, 87, 0, 0, 0, 3, 1, 0, 2], "") == Success([text, sound]);
    expect F.WriteArticle([text, sound], "mW") == [104, 105, 0, 1, 0, 2];
    expect F.ReadArticle([104, 105, 0, 1, 0, 2], "mW") == Success([text, sound]);
    expect F.ReadArticle([0, 0, 0, 3, 1, 0, 2, 104, 105], "Wm") == Success([sound, text]);
    expect F.ReadArticle([104, 105, 0], "m") == Success([text]);      // as some programs write it
    expect F.ReadArticle([104, 105], "mm").Failure? && F.ReadArticle([0, 0, 0, 9, 1], "Wm").Failure? && F.ReadArticle([0, 0], "Wm").Failure?;
    expect F.ReadArticle([109, 104], "").Failure? && F.ReadArticle([200, 104, 0], "").Failure? && F.ReadArticle([], "") == Success([]);
  }

  method {:test} HeadsOfDictzip() {
    var head := Dictzip.WriteHead(1000, [300, 65535, 7]);
    expect Dictzip.ReadHead(head + [1, 2, 3]) == Success(Dictzip.Head(1000, [300, 65535, 7], |head| as uint32, None));
    // With another part in front, a name, a note and a sum, as RFC 1952 has them.
    var parts := [88, 89, 1, 0, 9] + head[12..];
    var all := [0x1f, 0x8b, 8, 4 + 8 + 16 + 2] + head[4..10] + [|parts| as uint8, 0] + parts + [97, 0, 98, 99, 0, 0x34, 0x12];
    expect Dictzip.ReadHead(all) == Success(Dictzip.Head(1000, [300, 65535, 7], |all| as uint32, Some(0x1234)));
    for i := 0 to |all| { expect Dictzip.ReadHead(all[..i]).Failure?, Format.Nat(i); }
    expect Dictzip.ReadHead(head[10 := 200]).Failure? && Dictzip.ReadHead(head[3 := 0]).Failure?;
    expect Dictzip.PartFor(2500, 600, 1000) == Dictzip.Part(2, 2, 500) && Dictzip.PartFor(1000, 1000, 1000) == Dictzip.Part(1, 1, 0);
  }

  // ---------------------------------------------------------------- files

  // Words of all lengths and of characters with one to four bytes, so that they lie across the ends of blocks in all ways.
  function WordOf(i: nat): string { ["a", "né", "日本語", "😀b"][i % 4] + Format.Nat(i) + seq(i % 37, _ => 'x') }

  function ArticleOf(i: nat): seq<uint8> { Utf8.Encode("<b>" + Format.Nat(i * i) + "</b>") }

  // A dictionary with so many words, and a synonym "s..." for every third one, with the last ones first.
  method Make(base: string, count: uint16, isWide: bool, isPacked: bool) returns (records: seq<F.Record>) {
    var articles: seq<uint8> := [];
    records := [];
    for i := 0 to count as nat {
      var article := ArticleOf(i);
      expect |articles| < 0xFFFF_FFFF && |article| < 100 && F.RecordFits(F.Record(WordOf(i), |articles| as uint64, |article| as uint32), isWide);
      records := records + [F.Record(WordOf(i), |articles| as uint64, |article| as uint32)];
      articles := articles + article;
    }
    var synonyms := seq(count as nat / 3, i requires 0 <= i < count as nat / 3 => F.Synonym("s" + Format.Nat(i), (count as nat - 1 - 3 * i) as uint32));
    expect (forall r <- records :: F.RecordFits(r, isWide)) && forall s <- synonyms :: F.SynonymFits(s);
    var index := F.WriteIndex(records, isWide);
    Save(base + ".idx", index);
    Save(base + ".syn", F.WriteSynonyms(synonyms));
    Save(base + ".ifo", Utf8.Encode(F.WriteInfo(F.Info("Test", count as uint32, |synonyms| as uint32, |index|, "h", isWide))));
    if isPacked { var packed := Pack(articles); Save(base + ".dict.dz", packed); } else { Save(base + ".dict", articles); }
  }

  const Chunk: uint16 := 1000

  method Pack(bytes: seq<uint8>) returns (packed: seq<uint8>) {
    packed := [];
    var sizes: seq<uint16> := [];
    var i := 0;
    while i < |bytes| {
      var end := if i + Chunk as nat < |bytes| then i + Chunk as nat else |bytes|;
      var zlib := Compress.Compress(bytes[i..end], Compress.Zlib);
      expect 6 < |zlib| < 5000;
      packed := packed + zlib[2..|zlib| - 4];      // between its head and its sum there is DEFLATE alone
      sizes := sizes + [(|zlib| - 6) as uint16];
      i := end;
    }
    expect |sizes| <= 32_762;
    packed := Dictzip.WriteHead(Chunk, sizes) + packed + [3, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  }

  method OpenIt(base: string) returns (d: StarDict.Dictionary)
    ensures d.Valid()
  {
    var file := StarDict.Open(base + ".ifo");
    expect file.Success?, StarDict.Describe(file.error);
    return file.value;
  }

  method {:test} FindsWordsAndSynonyms() {
    var folder := Folder();
    for kind := 0 to 2 {
      var base := folder + "/" + Format.Nat(kind);
      var records := Make(base, 8000, kind == 1, kind == 1);      // several blocks of .idx
      var d := OpenIt(base);
      var all := StarDict.Find(d, StarDict.Every(), StarDict.EveryWord());
      expect all.Success? && |all.value| == |records| == 8000;
      for i := 0 to |records| {
        var e := all.value[i];
        expect e == StarDict.Entry(records[i].word, records[i].offset, records[i].size, i as uint32, true), Format.Nat(i);
        if i % 97 == 0 || i > 7990 {
          var article := StarDict.Article(d, e);
          expect article == Success([F.Field('h', ArticleOf(i))]), Format.Nat(i);
        }
      }
      var word := StarDict.Find(d, StarDict.Is(WordOf(4321)), StarDict.IsWord(WordOf(4321)));
      expect word.Success? && |word.value| == 1 && word.value[0].position == 4321 && word.value[0].isWord;
      var synonym := StarDict.Find(d, StarDict.Is("s7"), StarDict.IsWord("s7"));
      expect synonym.Success? && |synonym.value| == 1 && synonym.value[0].word == WordOf(7999 - 21) && !synonym.value[0].isWord;
      var none := StarDict.Find(d, StarDict.Is("nothing"), StarDict.IsWord("nothing"));
      expect none == Success([]);
      var short := (bytes: seq<uint8>) => |bytes| <= 2;
      var few := StarDict.Words(d, StarDict.Those(short), short);
      expect few == Success(["a0", "s0", "s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9"]), Format.Nat(if few.Success? then |few.value| else 0);
      var words := StarDict.Words(d, StarDict.Every(), StarDict.EveryWord());
      expect words.Success? && |words.value| == 8000 + 2666 && words.value[0] == WordOf(0) && words.value[8000] == "s0";
      var wrong := StarDict.Article(d, StarDict.Entry("", 1_000_000, 5, 0, true));
      expect wrong.Failure? && wrong.error.NotValid?;
      var large := StarDict.Article(d, all.value[0], 3);
      expect large == Failure(StarDict.TooLarge(3));
      var closed := StarDict.Close(d);
      expect closed.Success?;
      var late := StarDict.Find(d, StarDict.Every(), StarDict.EveryWord());
      expect late.Failure? && late.error.File?;
    }
    var _ := Files.DeleteFolder(folder);
  }

  method Broken(d: StarDict.Dictionary, what: string) {
    var found := StarDict.Find(d, StarDict.Is("nothing"), StarDict.IsWord("nothing"));
    expect found.Failure? && found.error.NotValid?, what;
    var words := StarDict.Words(d, StarDict.Is("nothing"), StarDict.IsWord("nothing"));
    expect words.Failure? && words.error.NotValid?, what;
    var _ := StarDict.Close(d);
  }

  // Whatever is searched for: a damaged index has no words.
  method {:test} DamageIsFound() {
    var folder := Folder();
    var base := folder + "/a";
    var _ := Make(base, 30, false, true);
    var index := Files.ReadBytes(base + ".idx");
    var synonyms := Files.ReadBytes(base + ".syn");
    var articles := Files.ReadBytes(base + ".dict.dz");
    expect index.Success? && synonyms.Success? && articles.Success? && |synonyms.value| > 10 && |index.value| > 20 && |articles.value| > 60;

    Save(base + ".syn", synonyms.value[|synonyms.value| - 1 := 30]);
    var d := OpenIt(base); Broken(d, "target");
    Save(base + ".syn", synonyms.value[..|synonyms.value| - 1]);
    d := OpenIt(base); Broken(d, "cut");
    Save(base + ".syn", synonyms.value + synonyms.value);
    d := OpenIt(base); Broken(d, "too many");
    Save(base + ".syn", []);
    d := OpenIt(base); Broken(d, "too few");
    Save(base + ".syn", seq(70_000, _ => 97));
    d := OpenIt(base); Broken(d, "no end");
    Save(base + ".syn", seq(4097, _ => 97) + [0, 0, 0, 0, 1]);
    d := OpenIt(base); Broken(d, "too long");
    Save(base + ".syn", synonyms.value[0 := 0xC3]);
    d := OpenIt(base); Broken(d, "no text");
    Save(base + ".syn", synonyms.value);
    Save(base + ".idx", index.value[0 := 0]);
    d := OpenIt(base); Broken(d, "empty word");

    Save(base + ".idx", index.value[1..]);
    var file := StarDict.Open(base + ".ifo");
    expect file.Failure? && file.error.NotValid?;
    Save(base + ".idx", index.value);
    Save(base + ".dict.dz", articles.value[..|articles.value| - 30]);
    file := StarDict.Open(base + ".ifo");
    expect file.Failure? && file.error.NotValid?;
    Save(base + ".dict.dz", articles.value[26 := 7]);      // the first byte of a chunk: a block of a kind that there is not
    d := OpenIt(base);
    var article := StarDict.Article(d, StarDict.Entry("", 0, 5, 0, true));
    expect article.Failure? && article.error.NotValid?;
    var _ := StarDict.Close(d);
    var _ := Files.Delete(base + ".dict.dz");
    file := StarDict.Open(base + ".ifo");
    expect file.Failure? && file.error.File?;
    var _ := Files.DeleteFolder(folder);
  }

  class Never extends StarDict.Watch {
    constructor () {}
    method GoesOn() returns (goesOn: bool) { return false; }
  }

  method {:test} StopsWhenNobodyWaits() {
    var folder := Folder();
    var _ := Make(folder + "/a", 30, false, false);
    var d := OpenIt(folder + "/a");
    var never := new Never();
    var found := StarDict.Find(d, StarDict.Every(), StarDict.EveryWord(), Some(never));
    expect found == Failure(StarDict.Stopped);
    var _ := StarDict.Close(d);
    var _ := Files.DeleteFolder(folder);
  }
}
