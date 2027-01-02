// What README.md shows.
module PlusStarDictReadme {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Plus.Files
  import Plus.StarDict
  import Plus.Utf8
  import F = Plus.StarDictFormat

  method LookUp(path: string, word: string) returns (r: Result<string, StarDict.Error>) {
    var d :- StarDict.Open(path);                                       // "ana.ifo": a moment, whatever its size
    var found :- StarDict.Find(d, StarDict.Is(word), StarDict.IsWord(word));   // and every word that has this one as a synonym
    if found == [] { return Success("not there"); }
    var fields :- StarDict.Article(d, found[0]);                        // [Field('h', bytes)]: 'h' is HTML, 'm' is text
    var _ := StarDict.Close(d);
    return Success(if fields == [] then "" else F.TextOf(fields[0].bytes));
  }

  // A test of your own: the bytes of a word, and no more than it takes.
  function Ends(end: string): seq<uint8> -> bool {
    var bytes := Utf8.Encode(end);
    word => |word| >= |bytes| && word[|word| - |bytes|..] == bytes
  }

  method Rhymes(d: StarDict.Dictionary, end: string) returns (r: Result<seq<string>, StarDict.Error>) {
    r := StarDict.Words(d, StarDict.Those(Ends(end)), Ends(end));
  }

  method Make(base: string) returns (r: Result<(), Files.Error>) {
    var tree, house := Utf8.Encode("<b>tree</b> it has leaves"), Utf8.Encode("<b>house</b> it has doors");
    var records := [F.Record("house", 0, |house| as uint32), F.Record("tree", |house| as uint64, |tree| as uint32)];
    expect forall r <- records :: F.RecordFits(r, false);      // a word has up to 4096 bytes, and none of them is 0
    var index := F.WriteIndex(records);
    var info := F.Info("Small", 2, 1, |index|, "h");
    var _ :- Files.WriteBytes(base + ".dict", house + tree);
    var _ :- Files.WriteBytes(base + ".idx", index);
    var _ :- Files.WriteBytes(base + ".syn", F.WriteSynonyms([F.Synonym("home", 0)]));
    r := Files.WriteText(base + ".ifo", F.WriteInfo(info));
  }

  method {:test} IsAsShown() {
    var folder := Files.MakeTemporary();
    expect folder.Success?;
    var base := folder.value + "/small";
    var made := Make(base);
    expect made.Success?;
    var article := LookUp(base + ".ifo", "home");
    expect article == Success("<b>house</b> it has doors"), if article.Success? then article.value else StarDict.Describe(article.error);
    article := LookUp(base + ".ifo", "flower");
    expect article == Success("not there");
    var d := StarDict.Open(base + ".ifo");
    expect d.Success?;
    var words := Rhymes(d.value, "e");
    expect words == Success(["house", "tree", "home"]);
    var _ := StarDict.Close(d.value);
    var _ := Files.DeleteFolder(folder.value);
  }
}
