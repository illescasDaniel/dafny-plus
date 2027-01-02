<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-stardict</h1>

<p align="center"><b>Dictionaries in the format of StarDict, searched where they are on the disk.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

Many free dictionaries have this format: `.ifo`, `.idx`, `.syn`, and the articles in `.dict` or `.dict.dz`.

<!-- from packages/plus-stardict/tests/ReadmeTests.dfy -->
```dafny
var d :- StarDict.Open(path);                                       // "ana.ifo": a moment, whatever its size
var found :- StarDict.Find(d, StarDict.Is(word), StarDict.IsWord(word));   // and every word that has this one as a synonym
if found == [] { return Success("not there"); }
var fields :- StarDict.Article(d, found[0]);                        // [Field('h', bytes)]: 'h' is HTML, 'm' is text
```

Which words are found is a function of yours. Here, those that end with the same letters:

<!-- from packages/plus-stardict/tests/ReadmeTests.dfy -->
```dafny
function Ends(end: string): seq<uint8> -> bool {
  var bytes := Utf8.Encode(end);
  word => |word| >= |bytes| && word[|word| - |bytes|..] == bytes
}

method Rhymes(d: StarDict.Dictionary, end: string) returns (r: Result<seq<string>, StarDict.Error>) {
  r := StarDict.Words(d, StarDict.Those(Ends(end)), Ends(end));
}
```

| | | Proved |
|---|---|---|
| [StarDict](src/StarDict.md) | open, search, read articles | a search finds exactly the words that the test takes, in their order, in the whole index |
| [StarDictFormat](src/StarDictFormat.md) | the files as functions, to read and to write | what is written is read back the same, and no other way |
| [Dictzip](src/Dictzip.md) | gzip files of which one piece can be read | the piece is the one that was asked for |

## Good to know

- **No index in memory, and none to build.** A search reads the index from its beginning to its end: a tenth of a second for 2 million words and synonyms. An article takes less than one ms.
- **A damaged dictionary has no words**: what a search says is about the whole file, so it does not say "not there" when the word may be in the part that is missing.
- **Searches end when nobody waits for them**: a `Watch` is asked again and again, for a search while somebody types.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
