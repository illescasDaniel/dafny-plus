# Plus.Text

Splitting, joining, trimming and line handling for `string`. Pure Dafny, no externs.

```dafny
import Plus.Text

Text.Split("a,b,,c", ',')            // ["a", "b", "", "c"]   (never empty: Split("", ',') == [""])
Text.SplitBy("a b\tc", Text.IsWhitespace)
Text.Join(["a", "b"], ", ")          // "a, b"
Text.Words("  to be\tor ")           // ["to", "be", "or"]
Text.Lines("a\nb\r\nc\n")            // ["a", "b", "c"]
Text.Trim("  x \n")                  // "x"      also TrimStart, TrimEnd
Text.Count("banana", 'a')            // 3
Text.IndexOf("banana", 'n')          // Some(2)  also LastIndexOf
Text.StartsWith("banana", "ban")     // true     also EndsWith
Text.ToLowerAscii("Content-TYPE")    // "content-type"   also ToUpperAscii, EqualsIgnoreAsciiCase
```

| Function | Specification |
|---|---|
| `SplitBy`, `Split` | at least one piece; defined character by character |
| `IndexOf`, `LastIndexOf` | the result is an occurrence and there is none before (after) it; `None` means no occurrence |
| `TrimStart`, `TrimEnd`, `Trim` | the result is a suffix / prefix of the input and has no whitespace at the trimmed end |
| `Words` | every word is non-empty and has no whitespace |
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
| `LinesOfJoin` | `Lines(Join(lines, "\n") + "\n") == lines` for non-empty `lines` without `'\n'` or trailing `'\r'` |

Notes:

- Whitespace is the six ASCII characters space, `\t`, `\n`, `\r`, vertical tab and form feed.
- Functions that walk the whole input (`Count`, `IndexOf`, `LastIndexOf`, `SplitBy`, `Join`, `NonEmpty`,
  `TrimStart`, `TrimEnd`) have `by method` bodies: the compiled code is a loop proved equal to the
  recursive definition, so long inputs neither overflow the stack nor cost quadratic time. `SplitBy` and
  `NonEmpty` fill an array instead of appending to a sequence (PLAN.md 2.5); `CountWhere` is the general
  form of `Count`.
- Case conversion only touches the ASCII letters.
- Not here yet (PLAN.md Phase 2): splitting on a string separator, pad, replace, Unicode case conversion.
