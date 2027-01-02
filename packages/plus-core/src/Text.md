# Plus.Text

Splitting, joining, trimming and line handling for `string`. Pure Dafny, no externs.

```dafny
import Plus.Text

Text.Split("a,b,,c", ',')            // ["a", "b", "", "c"]   (never empty: Split("", ',') == [""])
Text.SplitBy("a b\tc", Text.IsWhitespace)
Text.Join(["a", "b"], ", ")          // "a, b"
Text.Words("  to be\tor ")           // ["to", "be", "or"]   CountWords gives only their number, and makes none
Text.Lines("a\nb\r\nc\n")            // ["a", "b", "c"]
Text.Trim("  x \n")                  // "x"      also TrimStart, TrimEnd
Text.Count("banana", 'a')            // 3
Text.IndexOf("banana", 'n')          // Some(2)  also LastIndexOf
Text.StartsWith("banana", "ban")     // true     also EndsWith
Text.ToLowerAscii("Content-TYPE")    // "content-type"   also ToUpperAscii, EqualsIgnoreAsciiCase
Text.Find("a--b", "--")              // Some(1)  Find(s, t, start); also Contains
Text.Replace("a--b", "--", ", ")     // "a, b"   every occurrence, from left to right
Text.PadStart("7", 3, '0')           // "007"    also PadEnd; the fill is ' ' when not given
Text.Repeat('-', 10)                 // "----------"
Text.Printable("a\u{1b}[2Jb")         // "a?[2Jb": control characters become '?'; for text from others in logs and terminals
Text.SkipWhile(s, i, p)              // the first position from i on where p does not hold
```

There is no split at a text of several characters. For two parts, `Find` it and slice: `s[..i]`, `s[i + |t|..]`. For all, first replace it by
a character that cannot be there: `Text.Split(Text.Replace(s, "; ", "\n"), '\n')`.

| Function | Specification |
|---|---|
| `SplitBy`, `Split` | at least one piece; defined character by character |
| `IndexOf`, `LastIndexOf` | the result is an occurrence and there is none before (after) it; `None` means no occurrence |
| `TrimStart`, `TrimEnd`, `Trim` | the result is a suffix / prefix of the input and has no whitespace at the trimmed end |
| `Words`, `CountWords` | every word is non-empty and has no whitespace; `CountWords(s) == \|Words(s)\|` |
| `Lines` | no line contains `'\n'` |

Proved lemmas:

| Lemma | Statement |
|---|---|
| `JoinSplit` | `Join(Split(s, c), [c]) == s` |
| `SplitJoin` | `Split(Join(parts, [c]), c) == parts` when `parts` is non-empty and no part contains `c` |
| `SplitCount` | `\|Split(s, c)\| == Count(s, c) + 1` |
| `PartsHaveNoSeparator` | no piece of `SplitBy` contains a separator |
| `SplitWithoutSeparator`, `SplitAtFirstSeparator` | how `SplitBy` acts on `s` without separators and on `first + [sep] + rest` |
| `IndexOfUnique`, `LastIndexOfUnique` | the postconditions determine the result |
| `TrimIsIdempotent` | `Trim(Trim(s)) == Trim(s)` |
| `AtConcat`, `SkipWhileAt` | how `At` and `SkipWhile` act on `a + b` and on a known piece |
| `ReplaceAbsent` | without occurrences `Replace` changes nothing |
| `LinesOfJoin` | `Lines(Join(lines, "\n") + "\n") == lines` for non-empty `lines` without `'\n'` or trailing `'\r'` |

Notes:

- Whitespace is the six ASCII characters space, `\t`, `\n`, `\r`, vertical tab and form feed.
- Functions that walk the whole input (`Count`, `IndexOf`, `LastIndexOf`, `SplitBy`, `Join`, `NonEmpty`,
  `TrimStart`, `TrimEnd`) have `by method` bodies: the compiled code is a loop proved equal to the
  recursive definition, so long inputs neither overflow the stack nor cost quadratic time. `SplitBy` and
  `NonEmpty` fill an array instead of appending to a sequence (PLAN.md 2.5); `CountWhere` is the general
  form of `Count`.
- Case conversion only touches the ASCII letters.
- `At(s, i, t)` says that `t` occurs in `s` at `i`. `At` and `SkipWhile` are what the parsers (`Json`, `Csv`, `Url`,
  `Format`) are built on: they work with positions and cut out only the pieces they keep.
- `Find`, `Contains` and `Replace` compare at every place where the searched text can start: fast for ordinary texts,
  `|s| * |t|` steps at worst (a long run of `a` in a longer one).
- Not here: splitting on a string separator, Unicode case conversion, which is in [plus-unicode](../../plus-unicode/src/Unicode.md).
