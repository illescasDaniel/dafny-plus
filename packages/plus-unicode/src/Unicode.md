# Plus.Unicode

Texts in all scripts: the normal forms, case folding, small letters, and what a character is. Unicode 17.0. Pure Dafny, no externs, for programs and pages.

```dafny
import Plus.Unicode

Unicode.Nfc("e\U{301}")              // "é", one character: the usual form, for what you store and send
Unicode.Nfd("é")                     // "e\U{301}", a letter and its accent: to look at marks, or take them away

Unicode.Fold("Straße")               // "strasse", to compare texts without capital letters
Unicode.Lower("ÀÉÎ")                 // "àéî", to show them
Unicode.SameFold("ÑU", "ñu")         // true, without making a new text

Unicode.IsMark('\U{301}')            // true: an accent
Unicode.IsPunctuation('«')           // true
```

## Which one

| You want | Use |
|---|---|
| two texts that look the same to be equal | `Nfc` of both |
| to compare or find, whatever is a capital letter | `Nfc(Fold(Nfd(text)))`, or without `Nfd` and `Nfc` when all texts come from the same source |
| to ignore accents too | `Fold(Nfd(text))`, and leave out each character that `IsMark` |
| a text in small letters, for people | `Lower` |
| names in protocols, such as `Content-Type` | `Text.EqualsIgnoreAsciiCase` of plus-core, and nothing of this |

`Fold` may make a text longer: `ß` becomes `ss`, `ﬁ` becomes `fi`. The result is no normal form, even if the text was one. `Lower` and `SameFold` go character by character, so `Lower` keeps the length, and `SameFold("ß", "ss")` is false.

## Kinds

| | |
|---|---|
| `IsLetter`, `IsUpper`, `IsLower`, `IsDigit` | categories L*, Lu, Ll, Nd: in every script. `'文'` is a letter, but neither capital nor small; `'²'` and `'½'` are no digits |
| `IsMark` | Mn: what is drawn with the letter before it. Not the few that take a place of their own (Mc) |
| `IsPunctuation` | P*. `$ + < = > ^ \` \| ~` are signs (S*), and not in it |
| `IsSpace` | White_Space, with line ends, and the space that does not break. Not U+200B and U+FEFF |
| `IsControl` | Cc |
| `CombiningClass`, `Decomposed`, `LowerOf`, `FoldOf`, `FullFoldOf` | for one character, where the others are for texts |

## Proved

`Nfd` and `Nfc` are defined as the standard (UAX #15) says it: take each character apart, put the marks in order, put together what belongs together, one character after the other. What runs is loops that take over the long stretches which need none of it. It is proved that they give
what the definitions say, for every text, and about the definitions:

| | |
|---|---|
| `NfdIsOrdered`, `NfdHasAll`, `NfdIsStable` | the marks behind a letter are in the order of their classes, none is lost or added, and those of one class stay in their order |
| `NfcKeepsMeaning` | `Nfd(Nfc(s)) == Nfd(s)` and `Nfc(Nfd(s)) == Nfc(s)` |
| `NfdTwice`, `NfcTwice` | the second time changes nothing |
| `SameInBoth` | two texts are equal in one form exactly when they are in the other |
| `Hangul` | a syllable becomes its two or three letters, and these become the syllable again |
| `AsciiStays`, `AsciiFolds` | ASCII is the same in both forms; there `Fold` is `Lower`: A to Z become a to z |
| `Lower` | as long as the text, and each character by itself |
| `AsciiIsAsInTables` | the short answers for ASCII are those of the tables |

`UnicodeFacts.dfy` proves what these need to know of the tables: that the parts of a character are in order and come together to it again, and that what two become has both as its parts.

## Tested, not proved

That the tables are those of Unicode, and so that the results are what other programs give. `scripts/unicode-live.sh` compares with Go 1.27 and `golang.org/x/text` 0.43, each result for each of the 1,112,064 characters and for 200,000 texts made at random, and goes through the
official `NormalizationTest.txt`: 20,034 lines, and every character without a line stays as it is. The tests of the package do the same characters and texts in some seconds without Go, with sums of its results, and 940 lines of the official test.

Two things are different from Go, and as the standard has them:

- **Cherokee.** `cases.Fold()` of x/text gives the small letters for 86 capital ones, U+13A0 to U+13F5, and the capital ones for the small ones, so that the two are never equal. Here both become the capital ones, as in `CaseFolding.txt`.
- **More than 30 marks on a letter.** x/text puts U+034F between them, so that it can read texts in pieces. Here all marks are put in order, however many there are.

`Lower` is the one of Go's `strings.ToLower`: no rules for languages (`I` is always `i`), and a sigma at the end of a word is `σ`. `İ` becomes `i`, without the dot that the full rules of Unicode keep as a mark.

## Speed

Nanoseconds for each character, for words of 2 to 10 characters, in a native executable on a busy machine. In brackets Go 1.27 on the same one.

| | `Nfd` | `Nfc` | `Fold` | `Lower` |
|---|---|---|---|---|
| English | 2 (2) | 2 (2) | 7 (24) | 6 (2) |
| German | 27 (82) | 3 (4) | 18 (21) | 9 (7) |
| French, with separate accents | 9 (6) | 40 (79) | 5 (23) | 5 (5) |
| Vietnamese | 35 (130) | 4 (10) | 10 (32) | 8 (7) |
| Korean | 64 (383) | 9 (40) | 9 (40) | 10 (15) |
| Chinese | 18 (22) | 9 (22) | 11 (56) | 12 (18) |

When nothing changes, the same text comes back, and no memory is used. The time grows with the text and no faster, also for texts that somebody made to be slow, with 100,000 marks on one letter.

## Tables

`scripts/make-unicode.py` makes `UnicodeTables.dfy`, `UnicodeFacts.dfy` and `UnicodeSamples.dfy` from the files of the [Unicode Character Database](https://www.unicode.org/Public/17.0.0/ucd/), under the [Unicode License v3](https://www.unicode.org/license.txt). Do not change them by hand:
`scripts/make-unicode.py --check` says whether they are as it makes them, like `derive --check` for `*.derived.dfy`. They are trees of `if`, which Dafny can look into for a proof, and which are code and no memory in every backend.

For a new version of Unicode: `VERSION` in that script, and then `scripts/unicode-live.sh`, with a Go that has the same one.
