# Plus.StarDict

Dictionaries in the format of StarDict, where they are on the disk. No externs of its own: the files are read with [Files](../../plus-sys/src/Files.md), and what is in them is in [StarDictFormat](StarDictFormat.md) and [Dictzip](Dictzip.md).

```dafny
var d :- StarDict.Open("/usr/share/stardict/dic/ana/ana.ifo");
var found :- StarDict.Find(d, StarDict.Is("house"), StarDict.IsWord("house"));
var fields :- StarDict.Article(d, found[0]);                // when found != []
var _ := StarDict.Close(d);
```

| | |
|---|---|
| `Open(path)` | the path of the `.ifo` file. Next to it are `NAME.idx`, `NAME.dict` or else `NAME.dict.dz`, and `NAME.syn` when it says that there are synonyms |
| `Find(d, test, means, watch)` | the words that the test takes, and those with a synonym that it takes, each one once, in the order of the index |
| `Words(d, test, means, watch)` | words and synonyms as texts, without where they belong: for lists of words that are like another one |
| `Article(d, entry, most)` | its fields: a kind, such as `'h'` for HTML or `'m'` for text, and bytes. `TooLarge` beyond `most`, 16 MiB when not said |
| `Bytes(d, offset, size, most)` | bytes of `.dict`, for programs that keep the places themselves |
| `Close(d)` | closes its files |

An `Entry` has the `word`, where its article is (`offset`, `size`), its `position` in the index, and `isWord`: false when the test took only a synonym of it. Several threads can use one dictionary at the same time.

## Tests

A test says which words to find. It comes in two parts, since it is fast and proved:

- the test itself, `(block, from, to) => ...`, which looks at the bytes `block[from..to]` where they are;
- `means`, what that says about a word alone. It is `ghost`: it is there for the proof, and not in the program.

| Test | `means` | |
|---|---|---|
| `Is(word)` | `IsWord(word)` | this word alone, letter by letter |
| `Every()` | `EveryWord()` | all |
| `Those(f)` | `f` | a function of yours from the bytes of a word. Each word is copied for it |

A faster one of your own needs a proof that both say the same, `Asks(test, means)`, as `Is` has it. Which letters are the same letter, as `É` and `e`, is up to the test.

## Errors

`datatype Error = File(error) | NotValid(path, message) | TooLarge(limit) | Stopped`, as text with `Describe`.

The files are read strictly, for a dictionary can come from anywhere. `NotValid`: the index has another size or other numbers of words than the `.ifo` file says, a word is empty, longer than 4096 bytes or no UTF-8, a synonym belongs to no word, an article is not within its file, or a chunk is damaged.
`Find` and `Words` have read the whole index when they are a `Success`, so damage anywhere in it is seen, whatever is searched for. Nothing says whether an article in a plain `.dict` file is damaged: the format has no sum for that.

Not read: `.idx.gz`, and dictionaries of trees (`.tdx`) and of resources (`res/`).

## While somebody types

`watch` is an object with the method `GoesOn()`. It is asked for each block of 64 KB, and when it says false the search ends with `Stopped`, in less than a millisecond.

## Proved

| | Statement |
|---|---|
| `Find` | there is an index with as many words as the `.ifo` file says, and synonyms with targets in it, and what is found are all entries of it that `means` takes, by their word or by a synonym, in order and each of them once (`IsFound`) |
| `Words` | the same, for texts (`AreWords`) |
| `Scan` | the file, block by block, is read as `StarDictFormat.ReadAll` reads it as a whole |
| `FromChunks` | the bytes are those at the place that was asked for, whatever is in the other chunks |

That the bytes that `Files` gives are those on the disk is trusted.

## How long it takes

Native, one core, files that the system has in memory. Dictionaries made from Wiktionary:

| Index and synonyms | Words and synonyms | `Find` | `Article` |
|---|---|---|---|
| 41 MB | 2.3 million | 130 ms | below 1 ms |
| 34 MB | 2.0 million | 100 ms | below 1 ms |
| 19 MB | 1.2 million | 50 ms | below 1 ms |
| 13 MB | 0.7 million | 40 ms | below 1 ms |

These were measured next to other programs, and are 15 % less on a quiet machine. `Open` takes 1 ms. `Find` needs no more memory than what it finds.
