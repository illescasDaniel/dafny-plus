# Plus.StarDictFormat

What the files of a StarDict dictionary look like, version 2.4.2 and 3.0.0: functions that read and write them. Pure Dafny, for programs that make a dictionary or look into one. To search in one, see [StarDict](StarDict.md).

```dafny
var records := [Record("house", 0, 25), Record("tree", 25, 24)];       // where the article of each word is in .dict, and its size
var index := WriteIndex(records);                                      // NAME.idx
var synonyms := WriteSynonyms([Synonym("home", 0)]);                   // NAME.syn: another word for record 0
var info := WriteInfo(Info("My words", 2, 1, |index|, "h"));           // NAME.ifo: "h" says that each article is one field of HTML
```

| | |
|---|---|
| `Info`, `ReadInfo`, `WriteInfo` | the `.ifo` file: the name, how many words and synonyms, the size of the index, the kinds of fields (`types`), whether offsets have 64 bits (`isWide`), and `more`, such as `("author", "Ana")` |
| `Record`, `ReadIndex`, `WriteIndex` | `.idx` |
| `Synonym`, `ReadSynonyms`, `WriteSynonyms` | `.syn`. `target` is the number of a record of the index, from 0 on |
| `Field`, `ReadArticle`, `WriteArticle` | an article of `.dict`. Without `types` each field says its kind itself |
| `TextOf(bytes)` | the text in the bytes of a field |
| `ScanBlock`, `Test`, `Asks`, `Chosen` | the index a block at a time, as `StarDict.Find` needs it |

- `RecordFits` and `SynonymFits` say what can be written: words of 1 to 4096 bytes without a zero. Programs that search by halves expect the index in the order of `stardict_strcmp`, which is that of ASCII letters without regard to case, and then of the bytes. Nothing here needs it, and nothing checks it.
- `ReadInfo` is strict about everything that the other files are read with: `version` is the first line and is one of the two, a number is a number, and no name is there twice. Other lines are kept in `more`.
- `Failure(message)` says what is wrong, for people.

## Proved

| Lemma | Statement |
|---|---|
| `ReadWrite` | the bytes of records are read as exactly these records, so a file has one meaning |
| `IndexBack`, `SynonymsBack` | `ReadIndex(WriteIndex(records)) == Success(records)`, and the same for synonyms |
| `ArticleBack` | an article is read as it was written, with `types` and without |
| `ScanBlock` | it finds in a block what `ReadAll` and `Chosen` say about its records, and says where the next block has to begin |

That `.ifo` files are read back is tested.
