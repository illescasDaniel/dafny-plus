# Plus.Schema

One description of a datatype that reads it from JSON, checks its rules, writes it as JSON and documents it as
JSON Schema. Pure and verified. Package `plus-rest` uses schemas for bodies and for the parameters of requests.

Most schemas need not be written: [`derive`](../../../tools/README.md) makes them from `datatype {:json} Note(...)`. By hand:

```dafny
import S = Plus.Schema

datatype Note = Note(id: nat, title: string, tags: seq<string>, due: Option<int>)

function NoteSchema(): S.Schema<Note> {
  S.Object4("Note",
    S.Required("id", S.Nats(), from := (n: Note) => n.id),
    S.Required("title", S.StringsBetween(1, 100), from := (n: Note) => n.title, description := "Shown in lists"),
    S.Default("tags", S.ListOf(S.Strings(), Some(10)), [], from := (n: Note) => n.tags),
    S.Optional("due", S.Ints(), from := (n: Note) => n.due),
    make := (id, title, tags, due) => Note(id, title, tags, due))
}

S.OfText(NoteSchema(), text)      // Result<Note, ReadError>, with every problem and its place
S.OfBytes(NoteSchema(), bytes)    // the same from UTF-8, as the body of a request is: Result<Note, BytesError>
S.ToText(NoteSchema(), note)
S.Document(NoteSchema().shape, "#/components/schemas/")   // JSON Schema; Definitions has the named objects
```

| Values | |
|---|---|
| `Bools`, `Ints`, `IntsBetween(low, high)`, `Nats`, `NatsBetween(low, high)`, `Decimals(places)`, `Strings`, `StringsBetween(low, high)`, `Anything` | simple ones |
| | `Decimals` says `"at most 2 decimals"` in the `description` of its JSON Schema, for people and language models. `multipleOf` would be for programs, but most of them count in binary fractions, and refuse 0.07 |
| `Ids` | the numbers of rows: from 0 to the largest that a database holds |
| `Positives(most)`, `Refined(schema, parse, split, "must be prime")` | types that keep what was checked, see below |
| `Times` | milliseconds since 1970 in the program, `"2026-01-31T09:05:00Z"` in JSON |
| `Choice([("low", Low), ("high", High)])` | a datatype whose values have names |
| `ListOf(schema, maxItems)`, `OptionOf(schema)` | arrays, `null` |
| `Parts(name, schema)` | a `Part`: some items of a longer list, and where the next ones begin |
| `Pages(name, schema)` | a `Page`: some items of a longer list, and how many there are |
| `Where(schema, rule, "must be even")`, `As(schema, make, split)`, `Formatted(schema, "uuid")` | a rule of your own, another type, a format for the documentation |
| `Object1` … `Object10`, or `Object` with `Both` | objects |
| `Union(name, tag, cases)` with `CaseOf` and `JustName` | datatypes with several constructors, see below |
| `Required`, `Optional` (missing or null is `None`), `Default` (missing means a value), `Editable` | their fields |

Each field has its name in JSON, its schema, and where its value comes from; `make` puts them together again. `Object4` asks for a
proof that `make` gives back the value that the fields came from. Dafny finds it by itself, and refuses the schema when two fields of
the same type are mixed up. A wrong name in JSON it cannot see.

**What is proved.** `Correct(schema)`: what is written is read back unchanged, and everything that is read follows
the rules (`schema.holds`). So after reading a `Note`, `1 <= |note.title| <= 100` is a fact the verifier can use. For
your own object call `Object4IsCorrect` (or another size), with `OneIsCorrect` for each field;
`tests/SchemaTests.dfy` has a complete example. The lemmas for the simple ones are `SimpleSchemasAreCorrect`, `BetweenIsCorrect`,
`NatsBetweenIsCorrect` and `PositivesIsCorrect`; for a type of your own, `RefinedIsCorrect`.
A small one that a service relies on: `NewNoteIsCorrect` in [`RestTests.dfy`](../../plus-rest/tests/RestTests.dfy).

**Types that keep what was checked.** `IntsBetween(1, 100)` checks a number and gives an `int`, so a function that divides by it has to be told
again that it is not 0. `Positives(100)` gives a `Positive`, which says so in its type. `Refined` does that for types of your own:

```dafny
type Even = n: int | n % 2 == 0
function ToEven(n: int): Option<Even> { if n % 2 == 0 then Some(n) else None }

S.Refined(S.IntsBetween(0, 10), ToEven, (n: Even) => n, "must be even")      // Schema<Even>
```

**Several constructors.** A value is an object that says which one it is, in the field `type` or another one: `{"type":"added","id":7}`. In
the documentation that is `oneOf`. `derive` writes this from `datatype {:json} Event = Ready | Added(id: nat)`; by hand, each case has its
fields, and functions to and from its values:

```dafny
S.Union("Event", "type", [
  S.JustName("ready", Ready, (x: Event) => x.Ready?),
  S.CaseOf("added", S.One("id", S.Nats(), None, ""), (id: nat) => Added(id), (x: Event) => if x.Added? then Some(x.id) else None)])
```

Lemma: `UnionIsCorrect`, with `CaseIsCorrect` or `JustNameIsCorrect` for each case. With more than about eight cases, prove `IsCase` for each in a lemma
of its own and use `MadeOfIsCorrect`, as `derive` does. It also says that such a value is never `null`, which `Option` and `Edit` ask for. A datatype whose constructors are all without fields is
a `Choice`.

**From bytes.** `OfBytes(schema, bytes)` is `Utf8.Decode` and then `OfText`: that is its definition, so every value and every error
is the same. `BytesError` is `NotText(error)` or `NotValue(reason)` with the `ReadError` of `OfText`; `DescribeBytesError` makes a
sentence of it. Objects of numbers and texts take about a third of the time, because neither the text nor the tree of JSON is made: every schema has a scanner
that reads its value from the bytes, in one pass, and each is proved to give what `read` gives for the JSON at that place (`Faithful`).
`plus-rest` reads bodies with it, and `JsonClient` of `plus-http` answers. What decides the speed:

- An object is read in one pass when its fields come in the order of the schema. Fields that may be missing can be missing, and fields
  that the schema does not know can be anywhere. With fields in another order, or a field twice, that object is read by way of its tree,
  as before: the same result, at the old speed or a little less. So write the fields of a schema in the order in which your clients send them.
- JSON with an error is read by way of the text, to report the error as `OfText` does. A value of `Anything`, `Union`, `OfCodec`, or of a
  schema that you made with `Schema(...)` and no scanner, is read by way of its tree.
- A property whose name has characters outside ASCII, or `"` or `\`, makes its object slow. Texts do not: `"año"` is as fast as `"year"`.

**The same schema for other texts:** [CSV](Rows.md), [command lines](Commands.md), and [addresses](Plain.md).

**For changes** (`PATCH`), `Editable("due", Ints())` reads an `Edit<int>`: `Keep` when the field is missing, `Clear` when it is
null, `SetTo(value)` otherwise. `Optional` cannot tell the first two apart. Lemma: `EditableIsCorrect`.

- `Times` covers the years 0 to 9999.
- Unknown fields are ignored; a repeated field counts once, the first.
- Lengths count characters (code points), as JSON Schema does.
- For more than ten fields, combine them with `Both`.
