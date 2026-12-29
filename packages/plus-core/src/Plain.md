# Plus.Plain

Values as plain text, as they are in an address, in a table or on a command line: `12`, `high`, `2026-01-31T09:05:00Z`. One
[schema](Schema.md) serves them all, so names, limits and defaults are written once. Pure Dafny, no externs.

```dafny
import Plus.Plain

Plain.Read(IntsBetween(1, 100), "12")       // Success(12)
Plain.Read(IntsBetween(1, 100), "0")        // Failure(TooSmall(1))
Plain.Write(Times(), 1769850300000)         // "2026-01-31T09:05:00Z"
Plain.Pairs(FilterSchema(), filter)         // [("done", "false"), ("sort", "age")]: for Url.FormatQuery
```

- `Pairs` is for a client: it writes the query that [`Rest.QueryOf`](../../plus-rest/src/Rest.md) reads on the server, with the same
  schema. What is `null` or left out is not there, and a list is there once for each item.
- A query cannot say that a list is empty, since nothing is there then. The server reads that as `[]` for a list that has to be there, as `None`
  for an `Option`, and as the default if there is one. So a list in a filter is best without a note, or with `{:default []}`.
- `Anything()` has no kind to go by, so what is read back is always a text.
- What a text means depends on the shape of the schema: a number, `true` or `false`, or the text itself. A text that does not fit is
  refused by the schema, so the problems are the same as in JSON.
- `None` is written as the empty text, and the empty text is read as `None` where no value is written like that: for numbers, `bool` and times. For an
  `Option` of a text it is `Some("")`.
- For `Times`, a date is enough: `2026-01-31` is its first moment, in UTC.
- `Rows` ([CSV](Rows.md)) and `Commands` ([command lines](Commands.md)) are built on this.

Proved: texts, `true` and `false`, and whole numbers of up to 310 digits mean the same after writing and reading (`TextsAreKept`,
`BoolsAreKept`, `IntsAreKept`), and `None` of these (`NoneIsKept`). For other values `IsKept(shape, json)` says whether that is so.
