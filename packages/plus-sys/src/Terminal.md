# Plus.Terminal

Colours, tables, progress and questions, for programs that people use in a terminal. Externs in `TerminalExterns.cs`: whether there is one, how wide it is, and reading a password.

```dafny
import opened Plus.Terminal

PrintLine([T("error").Red().Bold(), T(": no such file "), T(name).Underlined()]);

Print(Table([Column("File"), Column("Size", Right)], [[T("a.txt"), T("12")], [T("日本.txt").Green(), T("5")]]));

var progress := new Progress("Copying", |files|);      // Copying ━━━━━━━━━───────────  45%
for i := 0 to |files| { ...; progress.Step(); }
progress.End();
```

- **Colours only for people.** In a file or a pipe there are none, nor with `NO_COLOR`; `FORCE_COLOR` turns them on. `HasColors` says it.
- Styles: `Red()` to `Cyan()`, `Gray()`, `In(Rgb(255, 128, 0))`, `On(color)` for what is behind it, `Bold()`, `Dim()`, `Italic()`, `Underlined()`.
- A `Column` can have `most`, and longer texts are cut with a `…`. `Width`, `Cut` and `Fit` know that Chinese characters and emoji take two places, and accents none. Flags take two; other emoji made of several, such as families, count as their parts.
- `PrintError` writes to standard error, and so do `Progress` and the questions, so the result of the program can go into a file. `Progress` is silent when nobody watches.

| Question | Answer |
|---|---|
| `Ask("Your name?", usual := "Ana")` | a text; without `usual` it asks until there is one |
| `Confirm("Delete it?")` | yes or no; an empty answer is `usual`, which is no |
| `Choose("Which one?", ["red", "green"])` | the index of one of them, by its number, or else its name |
| `Secret("Password?")` | a text that is not shown while it is typed |

They return a `Result`, and `Failure` is that the input has ended, as in a script.

## Proved

| | Statement |
|---|---|
| `ShowsWhatWasSaid` | with colours one sees the same text as without them. Texts from others bring no codes of their own: control characters become `?`, but for tabs and ends of lines |
| `Fit` | is exactly as wide as asked; `Cut` never wider |
| `Choose` | the index is one of the options |
