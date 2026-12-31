# Plus.Glob

Patterns for paths, as in a shell. Pure Dafny. `Files.Below(folder, pattern)` of [plus-sys](../../plus-sys/src/Files.md) finds files with them.

```dafny
Glob.Matches("src/**/*.{dfy,md}", "src/a/b/Main.dfy")          // true

var patterns := Glob.Parse("**/*.dfy") + Glob.Parse("*.md");   // for many paths: read it once
Glob.MatchesAny(patterns, path)
```

| | |
|---|---|
| `*` `?` | any characters but `/`; one of them |
| `**/` | any number of folders, also none. `src/**`: all that is below `src` |
| `[a-z]` `[!a-z]` | one of these; one that is not |
| `{dfy,md}` | one of these, which can have patterns in them |
| `\*` | the character itself, also in `[ ]`. Names for groups of letters, as in `[[:digit:]]`, are not known |

Every text is a pattern: a `[` or `{` that is not closed stands for itself. The time is that of the path times the pattern at most, also for `*a*a*a*b`, for each combination of braces. Of more than 1000 combinations only the first 1000 count, or fewer when they have more than a million characters together; in a pattern of more than 50,000 characters braces are only braces.
Names that begin with a dot are like others, unlike in a shell.

`Matches` is proved to say what `Means` says, the definition of these signs in ten lines. Tested next to bash.
