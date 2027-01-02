<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-core</h1>

<p align="center"><b>Text, numbers, JSON, TOML, CSV, URLs and dates, as pure functions with proofs.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs nothing" src="https://img.shields.io/badge/needs-nothing%20else-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-core.svg" alt="A value of a datatype is written as text or bytes and read back; Dafny proves that the result is the value that was written." width="880"></p>

What nearly every program needs before it does anything of its own. No C#, no effects: it runs wherever Dafny does, and
everything here can be used inside a proof.

```dafny
import S = Plus.Schema

datatype Note = Note(title: string, tags: seq<string>, due: Option<int>)

function NoteSchema(): S.Schema<Note> {                      // one description, four uses
  S.Object3("Note",
    S.Required("title", S.StringsBetween(1, 100), from := (n: Note) => n.title),
    S.Default("tags", S.ListOf(S.Strings(), Some(10)), [], from := (n: Note) => n.tags),
    S.Optional("due", S.Times(), from := (n: Note) => n.due),
    make := (title, tags, due) => Note(title, tags, due))
}

S.OfText(NoteSchema(), text)                                 // read and check: every problem, with its place
S.ToText(NoteSchema(), note)                                 // write
S.Document(NoteSchema().shape, "#/components/schemas/")      // JSON Schema
```

## Modules

| | | Proved |
|---|---|---|
| [Schema](src/Schema.md) | typed JSON with rules, defaults and documentation | what is read follows the rules |
| [Rows](src/Rows.md) · [Commands](src/Commands.md) · [Plain](src/Plain.md) | the same schema for CSV files, command lines and addresses | rows are read back as written |
| [Json](src/Json.md) | JSON values, parser, writer, decoders | `Parse(Write(v)) == Success(v)` |
| [Toml](src/Toml.md) | settings and project files, read into your datatypes and written | no name is there twice |
| [Csv](src/Csv.md) · [Url](src/Url.md) · [Date](src/Date.md) · [Hex](src/Hex.md) · [Base64](src/Base64.md) · [Utf8](src/Utf8.md) | the usual formats | each reads back what it writes |
| [Format](src/Format.md) · [Parse](src/Parse.md) | numbers to text and back, amounts, templates | `Parse` undoes `Format` |
| [Text](src/Text.md) · [Path](src/Path.md) | split, join, trim, find, replace; paths | |
| [Glob](src/Glob.md) | `src/**/*.{dfy,md}`: patterns for paths | they mean what ten lines say |
| [Zone](src/Zone.md) | time zones and summer time | all instants at which clocks show a time |
| [Cron](src/Cron.md) | schedules, `30 2 * * MON-FRI` | the next time is one of the schedule, and there is none before it |
| [Tar](src/Tar.md) | archives in memory | read back as written, and no name leads elsewhere |
| [Checks](src/Checks.md) | `Equal(found, wanted)` for tests: says both values when they differ | |
| [Cache](src/Cache.md) | the values that were used lately | what was put in comes out, and never too many |
| [JsonBytes](src/JsonBytes.md) | JSON as UTF-8, written and read without the text in between | the bytes of the text, and what the text reads as |
| [TypeScript](src/TypeScript.md) | the types of a schema, for pages in TypeScript | |
| [Like](src/Like.md) | for tests: what JSON should be like, place by place | no problems exactly when all places are like it |
| [Buffers](src/Buffers.md) | for your own fast loops: a sequence that grows at its end | it holds what was put in |
| [Sort](src/Sort.md) | stable sort, binary search, groups, no duplicates | sorted, same elements, stable |

Next to it: [plus-regex](../plus-regex/README.md) for regular expressions, [plus-formats](../plus-formats/README.md) for YAML, XML, HTML and Markdown, and [plus-unicode](../plus-unicode/README.md) for capital letters and accents in all scripts.

## Why it is like this

- **Its own JSON parser.** The one that comes with Dafny took 8.4 s for a file that this one reads in 0.5 s, and it stops hostile
  input early: at most 512 levels, at most 1000 digits. [The decision](../../docs/decisions/own-json.md).
- **Numbers are exact.** JSON numbers and amounts are whole numbers with an exponent, never floating point.
- **Fast.** Every function that walks a long text has a loop proved equal to its definition, and its time grows with the
  input and not with its square (except for numbers of thousands of digits, and a search in text that nearly matches everywhere). [Measured](../../docs/benchmarks.md).
- **Not here:** floating point, indented JSON. Nothing needed them yet.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
