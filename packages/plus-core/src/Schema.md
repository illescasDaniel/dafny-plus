# Plus.Schema

One description of a datatype that reads it from JSON, checks its rules, writes it as JSON and documents it as
JSON Schema. Pure and verified. Package `plus-rest` uses schemas for request and response bodies.

```dafny
import S = Plus.Schema

datatype Note = Note(id: nat, title: string, tags: seq<string>, due: Option<int>)

function NoteSchema(): S.Schema<Note> {
  S.Object4("Note",
    S.Required("id", S.Nats()),
    S.Required("title", S.StringsBetween(1, 100), "Shown in lists"),
    S.Default("tags", S.ListOf(S.Strings(), Some(10)), []),
    S.Optional("due", S.Ints()),
    (id, title, tags, due) => Note(id, title, tags, due),        // put together ...
    (note: Note) => (note.id, note.title, note.tags, note.due))  // ... and take apart
}

S.OfText(NoteSchema(), text)      // Result<Note, ReadError>, with every problem and its place
S.ToText(NoteSchema(), note)
S.Document(NoteSchema().shape, "#/components/schemas/")   // JSON Schema; Definitions has the named objects
```

| Values | |
|---|---|
| `Bools`, `Ints`, `IntsBetween(low, high)`, `Nats`, `Decimals(places)`, `Strings`, `StringsBetween(low, high)`, `Anything` | simple ones |
| `Times` | milliseconds since 1970 in the program, `"2026-01-31T09:05:00Z"` in JSON |
| `Choice([("low", Low), ("high", High)])` | a datatype whose values have names |
| `ListOf(schema, maxItems)`, `OptionOf(schema)` | arrays, `null` |
| `Where(schema, rule, "must be even")`, `As(schema, make, split)`, `Formatted(schema, "uuid")` | a rule of your own, another type, a format for the documentation |
| `Object1` … `Object10`, or `Object` with `Both` | objects |
| `Required`, `Optional` (missing or null is `None`), `Default` (missing means a value), `Editable` | their fields |

**What is proved.** `Correct(schema)`: what is written is read back unchanged, and everything that is read follows
the rules (`schema.holds`). So after reading a `Note`, `1 <= |note.title| <= 100` is a fact the verifier can use. For
your own object call `Object4IsCorrect` (or another size), with `OneIsCorrect` for each field;
`tests/SchemaTests.dfy` has a complete example. The lemmas for the simple ones are `SimpleSchemasAreCorrect` and `BetweenIsCorrect`.
A small one that a service relies on: `NewNoteIsCorrect` in [`RestTests.dfy`](../../plus-rest/tests/RestTests.dfy).

**For changes** (`PATCH`), `Editable("due", Ints())` reads an `Edit<int>`: `Keep` when the field is missing, `Clear` when it is
null, `SetTo(value)` otherwise. `Optional` cannot tell the first two apart. Lemma: `EditableIsCorrect`.

- `Times` covers the years 0 to 9999.
- Unknown fields are ignored; a repeated field counts once, the first.
- Lengths count characters (code points), as JSON Schema does.
- For more than ten fields, combine them with `Both`.
