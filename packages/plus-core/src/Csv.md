# Plus.Csv

Comma-separated values (RFC 4180). Pure Dafny, no externs.

```dafny
import Plus.Csv

Csv.Parse("a,b\n1,\"x, y\"\n")          // Success([["a", "b"], ["1", "x, y"]])
Csv.Parse("a;b", ';')                     // another separator
Csv.Write([["a", "b"], ["1", "x, y"]])   // "a,b\n1,\"x, y\"\n"
Csv.WriteRow(["1", "x, y"])              // one row at a time, for long output
Csv.RowAt(text, start)                   // one row at a time, for long input: the row, and where the next one starts
```

- Rows end at `\n` or `\r\n`; the last one does not need it. `Write` uses `\n`.
- A field in quotes can contain separators, line breaks and doubled quotes. A quote inside a field that does not
  start with one is an ordinary character. Spaces are kept.
- An empty line is a row with one empty field, `[""]`. Rows may have different lengths, and the first row is not
  treated as a header: check both where it matters (`examples/csv2json` does).
- `datatype Error = UnterminatedQuote(position) | CharacterAfterQuote(position)`; `Describe(error)` is a text for people.
- The byte order mark that Excel puts at the start of a file (U+FEFF) stays in the first field: remove it before.
- A `\r` counts as part of a line end only before `\n`; anywhere else it is an ordinary character.

Proved: `Parse(Write(rows)) == Success(rows)` when every row has at least one field (`ParseWrite`), and `RowAt`
gives the same rows as `Parse` (`NextIsParse`). A row without fields cannot be written in CSV: it reads back as `[""]`.

Spreadsheets run fields that begin with `=`, `+`, `-` or `@` as formulas. `Write` does not change such fields.
