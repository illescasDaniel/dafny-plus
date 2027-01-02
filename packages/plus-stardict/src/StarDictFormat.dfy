// Plus.StarDictFormat: the files of a dictionary of StarDict as bytes, without files. Pure, and verified. Plus.StarDict opens real ones.
//
//   NAME.ifo        what it is: lines "name=value"                                    ReadInfo
//   NAME.idx        for each word, where its article is: word 0 offset size           WriteIndex, ReadIndex
//   NAME.syn        other forms of these words: word 0 number of a record of .idx     WriteSynonyms, ReadSynonyms
//   NAME.dict[.dz]  the articles, one behind the other                                WriteArticle, ReadArticle
//
// .idx and .syn have millions of records. ScanBlock goes through a piece of such a file without making a text of each: a test looks at the bytes of a word
// where they are, and only the words that it takes are kept.
module Plus.StarDictFormat {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Parse
  import Text
  import Utf8

  // ---------------------------------------------------------------- .ifo

  // types: the kinds of the fields that each article has, "h"; "" when the articles say it themselves. isWide: offsets have 64 bits.
  // more: the other lines, such as ("author", "Ana").
  datatype Info = Info(name: string, words: uint32, synonyms: uint32, indexBytes: nat, types: string, isWide: bool := false, more: seq<(string, string)> := [])

  const FirstLine := "StarDict's dict ifo file"

  // "version=3.0.0" has to be the first line after that. Everything that the other files are read with is checked; other names are kept as they are.
  function ReadInfo(text: string): Result<Info, string> {
    var lines := Text.Lines(text);
    if |lines| == 0 || lines[0] != FirstLine then Failure("this is no .ifo file of StarDict")
    else
      var fields :- FieldsOf(lines, 1, []);
      if |fields| == 0 || fields[0].0 != "version" then Failure("the .ifo file does not begin with its version")
      else if fields[0].1 != "2.4.2" && fields[0].1 != "3.0.0" then Failure("version " + Text.Printable(fields[0].1) + " of the .ifo file is not known")
      else
        var name :- ValueOf(fields, "bookname");
        var words :- NumberOf(fields, "wordcount", None, 0xFFFF_FFFF);
        var synonyms :- NumberOf(fields, "synwordcount", Some(0), 0xFFFF_FFFF);
        var indexBytes :- NumberOf(fields, "idxfilesize", None, 0x7FFF_FFFF_FFFF_FFFF);
        var bits :- NumberOf(fields, "idxoffsetbits", Some(32), 64);
        var types := Lookup(fields, "sametypesequence").GetOr("");
        if name == "" then Failure("the .ifo file has no bookname")
        else if bits != 32 && bits != 64 then Failure("idxoffsetbits in the .ifo file is not 32 or 64")
        else if bits == 64 && fields[0].1 != "3.0.0" then Failure("idxoffsetbits=64 needs version 3.0.0")
        else if !AreKinds(types) then Failure("sametypesequence in the .ifo file has a kind that is not known: " + Text.Printable(types))
        else Success(Info(name, words as uint32, synonyms as uint32, indexBytes, types, bits == 64, Others(fields, 0, [])))
  }

  // Each name once: with two values, two programs would read two dictionaries.
  function {:tailrecursion} FieldsOf(lines: seq<string>, i: nat, done: seq<(string, string)>): Result<seq<(string, string)>, string>
    decreases |lines| - i
  {
    if i >= |lines| then Success(done)
    else if Text.Trim(lines[i]) == "" then FieldsOf(lines, i + 1, done)
    else
      match Text.IndexOf(lines[i], '=')
      case None => Failure("a line of the .ifo file has no =: " + Text.Printable(lines[i]))
      case Some(at) =>
        var name, value := Text.TrimEnd(lines[i][..at]), Text.TrimStart(lines[i][at + 1..]);
        if !IsName(name) then Failure("the .ifo file has a wrong name: " + Text.Printable(name))
        else if Lookup(done, name).Some? then Failure("the .ifo file says " + name + " twice")
        else FieldsOf(lines, i + 1, done + [(name, value)])
  }

  predicate IsName(name: string) { name != "" && Text.CountWhere(name, (c: char) => 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-' || c == '_') == |name| }

  function Lookup(fields: seq<(string, string)>, name: string): Option<string>
    decreases |fields|
  { if |fields| == 0 then None else if fields[|fields| - 1].0 == name then Some(fields[|fields| - 1].1) else Lookup(fields[..|fields| - 1], name) }

  function ValueOf(fields: seq<(string, string)>, name: string): Result<string, string> {
    match Lookup(fields, name) case Some(value) => Success(value) case None => Failure("the .ifo file has no " + name)
  }

  function NumberOf(fields: seq<(string, string)>, name: string, otherwise: Option<nat>, most: nat): (r: Result<nat, string>)
    requires otherwise.Some? ==> otherwise.value <= most
    ensures r.Success? ==> r.value <= most
  {
    match Lookup(fields, name)
    case None => if otherwise.Some? then Success(otherwise.value) else Failure("the .ifo file has no " + name)
    case Some(value) =>
      match Parse.Nat(value)
      case Success(n) => if n <= most then Success(n) else Failure(name + " in the .ifo file is too large")
      case Failure(_) => Failure(name + " in the .ifo file is no number: " + Text.Printable(value))
  }

  const Known := ["version", "bookname", "wordcount", "synwordcount", "idxfilesize", "idxoffsetbits", "sametypesequence"]

  function {:tailrecursion} Others(fields: seq<(string, string)>, i: nat, done: seq<(string, string)>): seq<(string, string)>
    decreases |fields| - i
  { if i >= |fields| then done else Others(fields, i + 1, if fields[i].0 in Known then done else done + [fields[i]]) }

  // For programs that make a dictionary. Names and values are lines of their own, so they have no line breaks.
  function WriteInfo(info: Info): string {
    FirstLine + "\nversion=3.0.0\nbookname=" + info.name + "\nwordcount=" + Format.Nat(info.words as nat) +
    (if info.synonyms > 0 then "\nsynwordcount=" + Format.Nat(info.synonyms as nat) else "") + "\nidxfilesize=" + Format.Nat(info.indexBytes) +
    (if info.isWide then "\nidxoffsetbits=64" else "") + (if info.types != "" then "\nsametypesequence=" + info.types else "") + "\n" +
    Text.Join(seq(|info.more|, i requires 0 <= i < |info.more| => info.more[i].0 + "=" + info.more[i].1 + "\n"), "")
  }

  // ---------------------------------------------------------------- numbers, as the format has them

  function Be32(n: uint32): (r: seq<uint8>)
    ensures |r| == 4
  { [(n / 0x100_0000) as uint8, (n / 0x1_0000 % 0x100) as uint8, (n / 0x100 % 0x100) as uint8, (n % 0x100) as uint8] }

  function U32(bytes: seq<uint8>, i: uint32): uint32
    requires i as int + 4 <= |bytes| <= Most
  { bytes[i] as uint32 * 0x100_0000 + bytes[i + 1] as uint32 * 0x1_0000 + bytes[i + 2] as uint32 * 0x100 + bytes[i + 3] as uint32 }

  lemma U32OfBe32(before: seq<uint8>, n: uint32, rest: seq<uint8>)
    requires |before| + 4 + |rest| <= Most
    ensures U32(before + Be32(n) + rest, |before| as uint32) == n
  {
    var bytes, i, digits := before + Be32(n) + rest, |before| as uint32, Be32(n);
    assert bytes[i] == digits[0] && bytes[i + 1] == digits[1] && bytes[i + 2] == digits[2] && bytes[i + 3] == digits[3];
    FourDigits(n);
  }

  lemma FourDigits(n: uint32)
    ensures n == n / 0x100_0000 * 0x100_0000 + n / 0x1_0000 % 0x100 * 0x1_0000 + n / 0x100 % 0x100 * 0x100 + n % 0x100
  {
    var high, middle := n / 0x1_0000, n / 0x100;
    assert n == middle * 0x100 + n % 0x100;
    assert middle == high * 0x100 + middle % 0x100;
    assert high == n / 0x100_0000 * 0x100 + high % 0x100;
  }

  // ---------------------------------------------------------------- .idx and .syn: records of a word and numbers

  // As it is in the file: the word, a zero, and `width` bytes for the numbers.
  datatype Raw = Raw(word: seq<uint8>, numbers: seq<uint8>)

  const MostOfWord: uint32 := 4096

  predicate IsWord(word: seq<uint8>) { 1 <= |word| <= MostOfWord as int && 0 !in word && Utf8.IsText(word) }

  ghost predicate Fit(rs: seq<Raw>, width: nat) { forall r <- rs :: IsWord(r.word) && |r.numbers| == width }

  function Bytes(r: Raw): seq<uint8> { r.word + [0] + r.numbers }

  // A file with these records.
  function WriteAll(rs: seq<Raw>): seq<uint8> {
    if |rs| == 0 then [] else WriteAll(rs[..|rs| - 1]) + Bytes(rs[|rs| - 1])
  } by method {
    var out := new Buffer<uint8>(1024);
    for i := 0 to |rs|
      invariant out.Valid() && fresh(out.Own()) && out.all == WriteAll(rs[..i])
    {
      assert rs[..i + 1][..i] == rs[..i];
      out.PutAll(Bytes(rs[i]));
    }
    assert rs[..|rs|] == rs;
    var bytes := out.Contents();
    return bytes;
  }

  // The first zero from `i` on, or the end.
  function ZeroAt(bytes: seq<uint8>, i: nat): (r: nat)
    requires i <= |bytes|
    ensures i <= r <= |bytes| && 0 !in bytes[i..r] && (r < |bytes| ==> bytes[r] == 0)
    decreases |bytes| - i
  {
    if i == |bytes| || bytes[i] == 0 then i
    else
      assert bytes[i..ZeroAt(bytes, i + 1)] == [bytes[i]] + bytes[i + 1..ZeroAt(bytes, i + 1)];
      ZeroAt(bytes, i + 1)
  } by method {
    var n := Size(bytes);
    var at := i as uint32;
    while at < n && bytes[at] != 0
      invariant i <= at as nat <= |bytes| && ZeroAt(bytes, i) == ZeroAt(bytes, at as nat)
    { at := at + 1; }
    return at as nat;
  }

  const Cut := "the index ends in the middle of a record"
  const NoWord := "the index has a word that is empty, longer than 4096 bytes, or not UTF-8"

  // The records of a whole file, one after the other. This is what the rest is measured by: see ScanBlock.
  function ReadAll(bytes: seq<uint8>, width: nat, i: nat := 0): (r: Result<seq<Raw>, string>)
    requires i <= |bytes|
    decreases |bytes| - i
  {
    if i == |bytes| then Success([])
    else
      var end := ZeroAt(bytes, i);
      if end + 1 + width > |bytes| then Failure(Cut)
      else if !IsWord(bytes[i..end]) then Failure(NoWord)
      else
        var rest :- ReadAll(bytes, width, end + 1 + width);
        Success([Raw(bytes[i..end], bytes[end + 1..end + 1 + width])] + rest)
  } by method {
    var out := new Buffer<Raw>();
    var at := i;
    assert Before([], ReadAll(bytes, width, i)) == ReadAll(bytes, width, i) by { BeforeTwice([], [], ReadAll(bytes, width, i)); }
    while at < |bytes|
      invariant i <= at <= |bytes| && out.Valid() && fresh(out.Own())
      invariant ReadAll(bytes, width, i) == Before(out.all, ReadAll(bytes, width, at))
      decreases |bytes| - at
    {
      var end := ZeroAt(bytes, at);
      if end + 1 + width > |bytes| { return Failure(Cut); }
      if !IsWord(bytes[at..end]) { return Failure(NoWord); }
      ghost var done := out.all;
      var one := Raw(bytes[at..end], bytes[end + 1..end + 1 + width]);
      out.Put(one);
      BeforeTwice(done, [one], ReadAll(bytes, width, end + 1 + width));
      at := end + 1 + width;
    }
    var all := out.Contents();
    assert all + [] == all;
    return Success(all);
  }

  ghost function Before(done: seq<Raw>, r: Result<seq<Raw>, string>): Result<seq<Raw>, string> {
    match r case Success(rest) => Success(done + rest) case Failure(message) => r
  }

  lemma BeforeTwice(a: seq<Raw>, b: seq<Raw>, r: Result<seq<Raw>, string>)
    ensures Before(a, Before(b, r)) == Before(a + b, r)
    ensures Before([], r) == r
  { if r.Success? { assert a + (b + r.value) == (a + b) + r.value; assert [] + r.value == r.value; } }

  // ---- what is written is read back

  lemma WriteAllOfTwo(a: seq<Raw>, b: seq<Raw>)
    ensures WriteAll(a + b) == WriteAll(a) + WriteAll(b)
    decreases |b|
  {
    if |b| == 0 { assert a + b == a; }
    else {
      assert (a + b)[..|a + b| - 1] == a + b[..|b| - 1];
      WriteAllOfTwo(a, b[..|b| - 1]);
    }
  }

  lemma ZeroIs(bytes: seq<uint8>, i: nat, word: seq<uint8>)
    requires i + |word| < |bytes| && bytes[i..i + |word|] == word && 0 !in word && bytes[i + |word|] == 0
    ensures ZeroAt(bytes, i) == i + |word|
    decreases |word|
  {
    if |word| > 0 {
      assert bytes[i] == word[0];
      assert bytes[i + 1..i + |word|] == word[1..];
      assert i + 1 + |word[1..]| == i + |word|;
      ZeroIs(bytes, i + 1, word[1..]);
    }
  }

  // The bytes of records that fit are read as exactly these records. So no file has two meanings, and whoever knows that the bytes are WriteAll(rs)
  // knows what ReadAll finds in them.
  lemma ReadWrite(rs: seq<Raw>, width: nat)
    requires Fit(rs, width)
    ensures ReadAll(WriteAll(rs), width) == Success(rs)
  {
    assert WriteAll(rs) == [] + WriteAll(rs);
    ReadsRest(WriteAll(rs), [], rs, width);
  }

  // One by one: all at once, the solver loses its way with some seeds.
  lemma {:isolate_assertions} ReadsRest(bytes: seq<uint8>, before: seq<uint8>, rs: seq<Raw>, width: nat)
    requires bytes == before + WriteAll(rs) && Fit(rs, width)
    ensures ReadAll(bytes, width, |before|) == Success(rs)
    decreases |rs|
  {
    if |rs| > 0 {
      hide ReadAll, WriteAll, ZeroAt, IsWord;      // what the lemmas say about them is enough
      var first, rest := rs[0], rs[1..];
      assert |Bytes(first)| == |first.word| + 1 + width;
      FirstApart(rs);
      assert bytes == before + Bytes(first) + WriteAll(rest);
      OneRead(before, first, WriteAll(rest), width);
      ReadsRest(bytes, before + Bytes(first), rest, width);
      OneBefore(bytes, width, |before|, first, rest);
      assert [first] + rest == rs;
    }
  }

  lemma FirstApart(rs: seq<Raw>)
    requires |rs| > 0
    ensures WriteAll(rs) == Bytes(rs[0]) + WriteAll(rs[1..])
  {
    assert rs == [rs[0]] + rs[1..];
    WriteAllOfTwo([rs[0]], rs[1..]);
    assert WriteAll([rs[0]]) == Bytes(rs[0]) by { assert [rs[0]][..0] == []; }
  }

  lemma OneBefore(bytes: seq<uint8>, width: nat, i: nat, first: Raw, rest: seq<Raw>)
    requires i + |first.word| + 1 + width <= |bytes| && IsWord(first.word)
    requires ZeroAt(bytes, i) == i + |first.word| && bytes[i..i + |first.word|] == first.word
    requires bytes[i + |first.word| + 1..i + |first.word| + 1 + width] == first.numbers
    requires ReadAll(bytes, width, i + |first.word| + 1 + width) == Success(rest)
    ensures ReadAll(bytes, width, i) == Success([first] + rest)
  {
  }

  lemma ReadsWhatFits(bytes: seq<uint8>, width: nat, i: nat)
    requires i <= |bytes|
    ensures ReadAll(bytes, width, i).Success? ==> Fit(ReadAll(bytes, width, i).value, width)
    decreases |bytes| - i
  {
    if i < |bytes| && ZeroAt(bytes, i) + 1 + width <= |bytes| { ReadsWhatFits(bytes, width, ZeroAt(bytes, i) + 1 + width); }
  }

  lemma OneRead(before: seq<uint8>, r: Raw, after: seq<uint8>, width: nat)
    requires IsWord(r.word) && |r.numbers| == width
    ensures var bytes, i := before + Bytes(r) + after, |before|;
      && ZeroAt(bytes, i) == i + |r.word| && bytes[i..i + |r.word|] == r.word
      && i + |r.word| + 1 + width <= |bytes| && bytes[i + |r.word| + 1..i + |r.word| + 1 + width] == r.numbers
  {
    var bytes, i := before + Bytes(r) + after, |before|;
    assert bytes[i..i + |r.word|] == r.word;
    assert bytes[i + |r.word|] == 0;
    ZeroIs(bytes, i, r.word);
  }

  // ---------------------------------------------------------------- the records with their meaning

  datatype Record = Record(word: string, offset: uint64, size: uint32)
  datatype Synonym = Synonym(word: string, target: uint32)   // target: the number of a record of .idx, from 0 on

  const SynonymWidth: uint32 := 4
  function IndexWidth(isWide: bool): uint32 { if isWide then 12 else 8 }

  predicate RecordFits(r: Record, isWide: bool) { IsWord(Utf8.Encode(r.word)) && (isWide || r.offset < 0x1_0000_0000) }
  predicate SynonymFits(s: Synonym) { IsWord(Utf8.Encode(s.word)) }

  function RawOfRecord(r: Record, isWide: bool): Raw {
    Raw(Utf8.Encode(r.word), (if isWide then Be32((r.offset / 0x1_0000_0000) as uint32) else []) + Be32((r.offset % 0x1_0000_0000) as uint32) + Be32(r.size))
  }

  function RecordOfRaw(r: Raw): Record
    requires |r.numbers| == 8 || |r.numbers| == 12
  {
    var n := r.numbers;
    if |n| == 8 then Record(TextOf(r.word), U32(n, 0) as uint64, U32(n, 4))
    else Record(TextOf(r.word), U32(n, 0) as uint64 * 0x1_0000_0000 + U32(n, 4) as uint64, U32(n, 8))
  }

  function RawOfSynonym(s: Synonym): Raw { Raw(Utf8.Encode(s.word), Be32(s.target)) }

  function SynonymOfRaw(r: Raw): Synonym
    requires |r.numbers| == 4
  { Synonym(TextOf(r.word), U32(r.numbers, 0)) }

  function TextOf(word: seq<uint8>): string { Utf8.DecodeAll(word) }

  lemma RecordBack(r: Record, isWide: bool)
    requires RecordFits(r, isWide)
    ensures RecordOfRaw(RawOfRecord(r, isWide)) == r
  {
    hide Be32, U32, IsWord;
    TextBack(r.word);
    var high, low := (r.offset / 0x1_0000_0000) as uint32, (r.offset % 0x1_0000_0000) as uint32;
    var n := RawOfRecord(r, isWide).numbers;
    if isWide {
      U32OfBe32([], high, Be32(low) + Be32(r.size));
      U32OfBe32(Be32(high), low, Be32(r.size));
      U32OfBe32(Be32(high) + Be32(low), r.size, []);
      assert n == [] + Be32(high) + (Be32(low) + Be32(r.size)) == Be32(high) + Be32(low) + Be32(r.size) + [];
    } else {
      U32OfBe32([], low, Be32(r.size));
      U32OfBe32(Be32(low), r.size, []);
      assert n == [] + Be32(low) + Be32(r.size) == Be32(low) + Be32(r.size) + [];
    }
  }

  lemma SynonymBack(s: Synonym)
    ensures SynonymOfRaw(RawOfSynonym(s)) == s
  { TextBack(s.word); U32OfBe32([], s.target, []); assert [] + Be32(s.target) + [] == Be32(s.target); }

  lemma TextBack(text: string)
    ensures TextOf(Utf8.Encode(text)) == text
  { Utf8.DecodeEncode(text); Utf8.DecodeAllOfText(Utf8.Encode(text)); }

  function RawsOfRecords(records: seq<Record>, isWide: bool): (rs: seq<Raw>)
    requires forall r <- records :: RecordFits(r, isWide)
    ensures Fit(rs, IndexWidth(isWide) as nat) && |rs| == |records| && forall i | 0 <= i < |rs| :: rs[i] == RawOfRecord(records[i], isWide)
  {
    var rs := seq(|records|, i requires 0 <= i < |records| => (assert records[i] in records; RawOfRecord(records[i], isWide)));
    assert forall i | 0 <= i < |rs| :: IsWord(rs[i].word) by { assert forall i | 0 <= i < |records| :: records[i] in records && RecordFits(records[i], isWide); }
    rs
  }

  function RawsOfSynonyms(synonyms: seq<Synonym>): (rs: seq<Raw>)
    requires forall s <- synonyms :: SynonymFits(s)
    ensures Fit(rs, SynonymWidth as nat) && |rs| == |synonyms| && forall i | 0 <= i < |rs| :: rs[i] == RawOfSynonym(synonyms[i])
  {
    var rs := seq(|synonyms|, i requires 0 <= i < |synonyms| => RawOfSynonym(synonyms[i]));
    assert forall i | 0 <= i < |rs| :: IsWord(rs[i].word) by { assert forall i | 0 <= i < |synonyms| :: synonyms[i] in synonyms && SynonymFits(synonyms[i]); }
    rs
  }

  function WriteIndex(records: seq<Record>, isWide: bool := false): seq<uint8>
    requires forall r <- records :: RecordFits(r, isWide)
  { WriteAll(RawsOfRecords(records, isWide)) }

  function ReadIndex(bytes: seq<uint8>, isWide: bool := false): Result<seq<Record>, string> {
    var all :- ReadAll(bytes, IndexWidth(isWide) as nat);
    assert Fit(all, IndexWidth(isWide) as nat) by { ReadsWhatFits(bytes, IndexWidth(isWide) as nat, 0); }
    Success(seq(|all|, i requires 0 <= i < |all| => (assert all[i] in all; RecordOfRaw(all[i]))))
  }

  lemma IndexBack(records: seq<Record>, isWide: bool := false)
    requires forall r <- records :: RecordFits(r, isWide)
    ensures ReadIndex(WriteIndex(records, isWide), isWide) == Success(records)
  {
    var all := RawsOfRecords(records, isWide);
    ReadWrite(all, IndexWidth(isWide) as nat);
    var back := ReadIndex(WriteIndex(records, isWide), isWide).value;
    forall i | 0 <= i < |records| ensures back[i] == records[i] { assert records[i] in records; RecordBack(records[i], isWide); }
    assert back == records;
  }

  function WriteSynonyms(synonyms: seq<Synonym>): seq<uint8>
    requires forall s <- synonyms :: SynonymFits(s)
  { WriteAll(RawsOfSynonyms(synonyms)) }

  function ReadSynonyms(bytes: seq<uint8>): Result<seq<Synonym>, string> {
    var all :- ReadAll(bytes, SynonymWidth as nat);
    assert Fit(all, SynonymWidth as nat) by { ReadsWhatFits(bytes, SynonymWidth as nat, 0); }
    Success(seq(|all|, i requires 0 <= i < |all| => (assert all[i] in all; SynonymOfRaw(all[i]))))
  }

  lemma SynonymsBack(synonyms: seq<Synonym>)
    requires forall s <- synonyms :: SynonymFits(s)
    ensures ReadSynonyms(WriteSynonyms(synonyms)) == Success(synonyms)
  {
    var all := RawsOfSynonyms(synonyms);
    ReadWrite(all, 4);
    var back := ReadSynonyms(WriteSynonyms(synonyms)).value;
    forall i | 0 <= i < |synonyms| ensures back[i] == synonyms[i] { SynonymBack(synonyms[i]); }
    assert back == synonyms;
  }

  // ---------------------------------------------------------------- a piece of .idx or .syn at a time

  // A test for words, which looks at block[from..to]. It can index these bytes without a check of its own.
  type Test = (seq<uint8>, uint32, uint32) --> bool

  // What the test says depends on the word, and not on where it is: `means` says the same of the word alone. It may take for granted that it gets words.
  ghost predicate Asks(test: Test, means: seq<uint8> -> bool) {
    forall block: seq<uint8>, from: uint32, to: uint32 {:trigger test.requires(block, from, to)} {:trigger test(block, from, to)}
      | |block| <= Most && from <= to && to as int <= |block| && IsWord(block[from..to]) :: test.requires(block, from, to) && test(block, from, to) == means(block[from..to])
  }

  // position: the number of the record, from 0 on. isWord: the test took its word; otherwise it was asked for by its number.
  datatype Hit = Hit(position: uint32, raw: Raw, isWord: bool)

  // The records whose word the test takes, and those with a number in `also`, in the order of the file.
  ghost function Chosen(rs: seq<Raw>, means: seq<uint8> -> bool, also: seq<uint32>): seq<Hit>
    requires |rs| <= 0xFFFF_FFFF
  {
    if |rs| == 0 then []
    else
      var at, last := (|rs| - 1) as uint32, rs[|rs| - 1];
      Chosen(rs[..|rs| - 1], means, also) + (if means(last.word) || at in also then [Hit(at, last, means(last.word))] else [])
  }

  ghost predicate IsAscending(xs: seq<uint32>) { forall i, j | 0 <= i < j < |xs| :: xs[i] < xs[j] }

  const TooMany := "the index has more records than the .ifo file says"
  const NoTarget := "a synonym belongs to a word that is not there"

  // Where the word that begins at `i` ends: at a zero. n: the block ends before that. isText: whether it is UTF-8, as far as it is there.
  method WordEnd(block: seq<uint8>, i: uint32, n: uint32) returns (end: uint32, isText: bool)
    requires i <= n && n as int == |block| <= Most
    ensures i <= end <= n
    ensures isText && end < n ==> block[end] == 0 && 0 !in block[i..end] && Utf8.IsText(block[i..end])
  {
    var j := i;
    assert block[i..i] == [] && Utf8.IsText([]);
    while j < n
      invariant i <= j <= n && 0 !in block[i..j] && Utf8.IsText(block[i..j])
    {
      var b := block[j];
      if b < 0x80 {
        if b == 0 { return j, true; }
        TextGrows(block, i as nat, j as nat, 1);
        j := j + 1;
      } else if 0xC2 <= b < 0xE0 && n - j >= 2 && Utf8.IsContinuation(block[j + 1]) {
        TextGrows(block, i as nat, j as nat, 2);
        j := j + 2;
      } else if n - j < 4 {
        return n, true;   // the rest of this character can be in the next block, and a whole record has more bytes than these
      } else {
        var _, length := Utf8.DecodeLong(block, j, n);
        if length == 0 { return j, false; }
        TextGrows(block, i as nat, j as nat, length as nat);
        j := j + length;
      }
    }
    return n, true;
  }

  // One character more, and it is a text as before.
  lemma TextGrows(block: seq<uint8>, i: nat, j: nat, length: nat)
    requires i <= j < |block| && Utf8.IsText(block[i..j]) && 0 !in block[i..j] && block[j] != 0
    requires Utf8.DecodeAt(block, j).Some? && Utf8.DecodeAt(block, j).value.1 == length
    ensures j + length <= |block| && Utf8.IsText(block[i..j + length]) && 0 !in block[i..j + length]
  {
    var before, all := block[i..j], block[i..j + length];
    SameCharacter(block, i, j);
    assert all[..|before|] == before;
    Utf8.SameFurther(before, all, 0);
    assert Utf8.DecodeFrom(all, |all|) == Success("");
    forall k | 0 <= k < |all| ensures all[k] != 0 { if k < |before| { assert all[k] == before[k]; } else { assert all[k] == block[i + k]; } }
  }

  // Read alone it is the same character, and no byte of it is 0.
  lemma SameCharacter(block: seq<uint8>, i: nat, j: nat)
    requires i <= j < |block| && block[j] != 0 && Utf8.DecodeAt(block, j).Some?
    ensures var end := j + Utf8.DecodeAt(block, j).value.1; Utf8.DecodeAt(block[i..end], j - i) == Utf8.DecodeAt(block, j) && forall k | j <= k < end :: block[k] != 0
  {
    var length := Utf8.DecodeAt(block, j).value.1;
    var all := block[i..j + length];
    assert |all| - (j - i) == length;
    assert forall k | 0 <= k < length :: all[j - i + k] == block[j + k];
  }

  // Goes through the whole records of this block, which begins with one, and puts those that Chosen says into `hits`. `used`: where the first record begins that is not
  // whole in this block, so the next block has to begin there. problem: what is wrong with the file, or "".
  //
  // before: the records of the blocks before this one; `first`: how many. expected: how many records there have to be in all. targets: for synonyms, the number of words
  // in the index, where each of them has to be; not for the index itself, which has other numbers. also: in ascending order, those up to `next` are behind us.
  method ScanBlock(block: seq<uint8>, width: uint32, ghost before: seq<Raw>, first: uint32, expected: uint32, targets: Option<uint32>,
                   test: Test, ghost means: seq<uint8> -> bool, also: seq<uint32>, next: uint32, hits: Buffer<Hit>)
    returns (problem: string, used: uint32, position: uint32, after: uint32, ghost seen: seq<Raw>)
    requires |block| <= Most && 4 <= width <= 12 && (targets.Some? ==> width == 4)
    requires |before| == first as int <= expected as int && Asks(test, means) && IsAscending(also) && IsBehind(also, next, first)
    requires hits.Valid() && hits.all == Chosen(before, means, also)
    modifies hits.Own()
    ensures hits.Valid() && fresh(hits.Own() - old(hits.Own()))
    ensures used as int <= |block|
    ensures problem == "" ==> block[..used] == WriteAll(seen) && Fit(seen, width as nat)
    ensures problem == "" ==> |before + seen| == position as int <= expected as int && IsBehind(also, after, position)
    ensures problem == "" ==> hits.all == Chosen(before + seen, means, also)
    ensures problem == "" && targets.Some? ==> forall r <- seen :: U32(r.numbers, 0) < targets.value
  {
    var n := Size(block);
    var count := Size(also);
    var i: uint32 := 0;
    var bound := targets.GetOr(0);
    position, after, seen := first, next, [];
    assert before + [] == before;
    while true
      invariant i <= n && hits.Valid() && fresh(hits.Own() - old(hits.Own()))
      invariant block[..i] == WriteAll(seen) && Fit(seen, width as nat)
      invariant |before + seen| == position as int <= expected as int && IsBehind(also, after, position)
      invariant hits.all == Chosen(before + seen, means, also)
      invariant targets.Some? ==> forall r <- seen :: U32(r.numbers, 0) < targets.value
      decreases n - i
    {
      var end, isText := WordEnd(block, i, n);
      if !isText { return NoWord, i, position, after, seen; }
      if n - end <= width { return "", i, position, after, seen; }
      if end == i || end - i > MostOfWord { return NoWord, i, position, after, seen; }
      if position == expected { return TooMany, i, position, after, seen; }
      if targets.Some? && U32(block, end + 1) >= bound { return NoTarget, i, position, after, seen; }
      ghost var r := Raw(block[i..end], block[end + 1..end + 1 + width]);
      assert targets.Some? ==> U32(r.numbers, 0) < targets.value by { SamePlace(block, end + 1, width); }
      var isWord := test(block, i, end);
      var isAlso := after < count && also[after] == position;
      if isWord || isAlso {
        var raw := Raw(block[i..end], block[end + 1..end + 1 + width]);
        hits.Put(Hit(position, raw, isWord));
      }
      OneMore(before, seen, r, means, also, after, position);
      OneWritten(block, i as nat, end as nat, width as nat, seen);
      if isAlso { after := after + 1; }
      position := position + 1;
      seen := seen + [r];
      i := end + 1 + width;
    }
  }

  lemma SamePlace(block: seq<uint8>, i: uint32, width: uint32)
    requires |block| <= Most && i as int + width as int <= |block| && width >= 4
    ensures U32(block[i..i + width], 0) == U32(block, i)
  {
  }

  // also[..next] is below `position`, and the rest is not.
  ghost predicate IsBehind(also: seq<uint32>, next: uint32, position: uint32) {
    next as int <= |also| && (forall k | 0 <= k < next as int :: also[k] < position) && forall k | next as int <= k < |also| :: also[k] >= position
  }

  lemma OneMore(before: seq<Raw>, seen: seq<Raw>, r: Raw, means: seq<uint8> -> bool, also: seq<uint32>, next: uint32, position: uint32)
    requires |before + seen| == position as int < 0xFFFF_FFFF && IsAscending(also) && IsBehind(also, next, position)
    ensures position in also <==> next as int < |also| && also[next] == position
    ensures Chosen(before + (seen + [r]), means, also)
         == Chosen(before + seen, means, also) + (if means(r.word) || position in also then [Hit(position, r, means(r.word))] else [])
  {
    assert before + (seen + [r]) == (before + seen) + [r];
    assert ((before + seen) + [r])[..position] == before + seen;
  }

  lemma OneWritten(block: seq<uint8>, i: nat, end: nat, width: nat, seen: seq<Raw>)
    requires i <= end < |block| && end + 1 + width <= |block| && block[end] == 0 && block[..i] == WriteAll(seen)
    ensures block[..end + 1 + width] == WriteAll(seen + [Raw(block[i..end], block[end + 1..end + 1 + width])])
  {
    var r := Raw(block[i..end], block[end + 1..end + 1 + width]);
    assert (seen + [r])[..|seen|] == seen;
    assert block[..end + 1 + width] == block[..i] + Bytes(r);
  }

  // Blocks one behind the other are the file of their records together.
  lemma BlocksJoin(before: seq<uint8>, block: seq<uint8>, rs: seq<Raw>, more: seq<Raw>, width: nat)
    requires before == WriteAll(rs) && block == WriteAll(more) && Fit(rs, width) && Fit(more, width)
    ensures before + block == WriteAll(rs + more) && Fit(rs + more, width)
  { WriteAllOfTwo(rs, more); }

  // ---------------------------------------------------------------- .dict: articles

  // kind: what it is. m: text, h: HTML, t and y: how it is spoken, g: Pango, x: XDXF, k and p: PowerWord, w: wiki text, n: WordNet, r: names of files, l: text in the
  // letters of its country; W: sound, P: picture, X: for trials. What is in lower case is text, without a zero in it.
  datatype Field = Field(kind: char, bytes: seq<uint8>)

  predicate IsTextKind(kind: char) { 'a' <= kind <= 'z' }
  predicate IsKind(kind: char) { IsTextKind(kind) || 'A' <= kind <= 'Z' }
  predicate AreKinds(types: string) { Text.CountWhere(types, IsKind) == |types| }

  const NoArticle := "an article has other fields than it says"

  // types: as in Info. Without it each field begins with its kind, and has its end: a zero behind a text, and the size in front of everything else. With it, the kinds
  // are not there, and the last field goes on up to the end of the article. Some programs put a zero there: it is left out.
  function {:tailrecursion} ReadFields(bytes: seq<uint8>, types: string, i: nat, k: nat, done: seq<Field>): Result<seq<Field>, string>
    requires i <= |bytes| <= Most && k <= |types|
    decreases |types| - k, |bytes| - i
  {
    if (if types == "" then i == |bytes| else k == |types|) then Success(done)
    else
      var kind := if types == "" then bytes[i] as char else types[k];
      var from := if types == "" then i + 1 else i;
      var next := if types == "" then k else k + 1;
      if !IsKind(kind) then Failure(NoArticle)
      else if types != "" && next == |types| then
        var end := if IsTextKind(kind) && from < |bytes| && bytes[|bytes| - 1] == 0 then |bytes| - 1 else |bytes|;
        Success(done + [Field(kind, bytes[from..end])])
      else if IsTextKind(kind) then
        var end := ZeroAt(bytes, from);
        if end == |bytes| then Failure(NoArticle) else ReadFields(bytes, types, end + 1, next, done + [Field(kind, bytes[from..end])])
      else if from + 4 > |bytes| then Failure(NoArticle)
      else
        var end := from + 4 + U32(bytes, from as uint32) as nat;
        if end > |bytes| then Failure(NoArticle) else ReadFields(bytes, types, end, next, done + [Field(kind, bytes[from + 4..end])])
  }

  function ReadArticle(bytes: seq<uint8>, types: string): Result<seq<Field>, string>
    requires |bytes| <= Most
  { ReadFields(bytes, types, 0, 0, []) }

  ghost predicate FieldsFit(fields: seq<Field>, types: string) {
    && (forall f <- fields :: IsKind(f.kind) && |f.bytes| <= Most && (IsTextKind(f.kind) ==> 0 !in f.bytes))
    && (types != "" ==> |types| == |fields| && forall i | 0 <= i < |types| :: fields[i].kind == types[i])
  }

  function WriteField(f: Field, isLast: bool, hasKind: bool): seq<uint8>
    requires IsKind(f.kind) && |f.bytes| <= Most
  {
    (if hasKind then [f.kind as uint8] else []) +
    (if isLast && !hasKind then f.bytes else if IsTextKind(f.kind) then f.bytes + [0] else Be32(|f.bytes| as uint32) + f.bytes)
  }

  function WriteFields(fields: seq<Field>, hasKinds: bool): seq<uint8>
    requires forall f <- fields :: IsKind(f.kind) && |f.bytes| <= Most
  { if |fields| == 0 then [] else WriteField(fields[0], |fields| == 1, hasKinds) + WriteFields(fields[1..], hasKinds) }

  function WriteArticle(fields: seq<Field>, types: string): seq<uint8>
    requires forall f <- fields :: IsKind(f.kind) && |f.bytes| <= Most
  { WriteFields(fields, types == "") }

  // An article is read as it was written.
  lemma ArticleBack(fields: seq<Field>, types: string)
    requires FieldsFit(fields, types) && |WriteArticle(fields, types)| <= Most
    ensures ReadArticle(WriteArticle(fields, types), types) == Success(fields)
  {
    assert [] + WriteArticle(fields, types) == WriteArticle(fields, types) && fields[0..] == fields;
    FieldsBack([], fields, 0, types);
    assert fields[..0] == [];
  }

  lemma {:isolate_assertions} FieldsBack(before: seq<uint8>, fields: seq<Field>, k: nat, types: string)
    requires FieldsFit(fields, types) && k <= |fields| && |before + WriteFields(fields[k..], types == "")| <= Most
    ensures ReadFields(before + WriteFields(fields[k..], types == ""), types, |before|, if types == "" then 0 else k, fields[..k]) == Success(fields)
    decreases |fields| - k
  {
    var hasKinds := types == "";
    var bytes := before + WriteFields(fields[k..], hasKinds);
    if k == |fields| { assert fields[..k] == fields; }
    else {
      hide ReadFields, WriteField, WriteFields;
      var f, isLast := fields[k], k + 1 == |fields|;
      var one, rest := WriteField(f, isLast, hasKinds), WriteFields(fields[k + 1..], hasKinds);
      assert bytes == before + one + rest by { reveal WriteFields; assert fields[k..][1..] == fields[k + 1..]; }
      assert fields[..k + 1] == fields[..k] + [f];
      FieldBack(before, f, rest, isLast, hasKinds);
      assert isLast ==> rest == [] by { reveal WriteFields; }
      OneFieldRead(before, f, rest, isLast, types, if hasKinds then 0 else k, fields[..k]);
      if !isLast || hasKinds { FieldsBack(before + one, fields, k + 1, types); } else { assert fields == fields[..k] + [f]; }
    }
  }

  lemma OneFieldRead(before: seq<uint8>, f: Field, rest: seq<uint8>, isLast: bool, types: string, k: nat, done: seq<Field>)
    requires IsKind(f.kind) && |f.bytes| <= Most && (IsTextKind(f.kind) ==> 0 !in f.bytes) && (isLast ==> rest == [])
    requires if types == "" then k == 0 else k < |types| && types[k] == f.kind && (isLast <==> k + 1 == |types|)
    requires |before + WriteField(f, isLast, types == "") + rest| <= Most
    ensures var one := WriteField(f, isLast, types == "");
      ReadFields(before + one + rest, types, |before|, k, done) ==
        if types != "" && isLast then Success(done + [f]) else ReadFields(before + one + rest, types, |before + one|, if types == "" then k else k + 1, done + [f])
  {
    FieldBack(before, f, rest, isLast, types == "");
    var bytes := before + WriteField(f, isLast, types == "") + rest;
    assert |before| < |bytes| || (types != "" && isLast);
    if types != "" && isLast && IsTextKind(f.kind) && |f.bytes| > 0 { assert bytes[|bytes| - 1] == bytes[|before|..|bytes|][|f.bytes| - 1] == f.bytes[|f.bytes| - 1]; }
  }

  lemma FieldBack(before: seq<uint8>, f: Field, rest: seq<uint8>, isLast: bool, hasKind: bool)
    requires IsKind(f.kind) && |f.bytes| <= Most && (IsTextKind(f.kind) ==> 0 !in f.bytes)
    requires |before + WriteField(f, isLast, hasKind) + rest| <= Most
    ensures var bytes, from := before + WriteField(f, isLast, hasKind) + rest, |before| + if hasKind then 1 else 0;
      && (hasKind ==> bytes[|before|] == f.kind as uint8)
      && (isLast && !hasKind ==> bytes[from..|bytes| - |rest|] == f.bytes)
      && (!(isLast && !hasKind) && IsTextKind(f.kind) ==> ZeroAt(bytes, from) == from + |f.bytes| < |bytes| && bytes[from..from + |f.bytes|] == f.bytes)
      && (!(isLast && !hasKind) && !IsTextKind(f.kind) ==>
            from + 4 + |f.bytes| <= |bytes| && U32(bytes, from as uint32) as int == |f.bytes| && bytes[from + 4..from + 4 + |f.bytes|] == f.bytes)
  {
    var front := before + if hasKind then [f.kind as uint8] else [];
    var bytes := before + WriteField(f, isLast, hasKind) + rest;
    if isLast && !hasKind { assert bytes == front + f.bytes + rest; }
    else if IsTextKind(f.kind) {
      assert bytes == front + f.bytes + ([0] + rest);
      ZeroIs(bytes, |front|, f.bytes);
    } else {
      var size := Be32(|f.bytes| as uint32);
      assert bytes == front + size + (f.bytes + rest);
      assert bytes == (front + size) + f.bytes + rest;
      U32OfBe32(front, |f.bytes| as uint32, f.bytes + rest);
    }
  }
}
