# Plus.Rows

Values of a datatype as the rows of a CSV file. The [schema](Schema.md) of the datatype is the whole description. Pure Dafny, no externs.

```dafny
import Plus.Rows

datatype {:json} NewTask = NewTask(
  {:between 1, 200}
  title: string,

  {:default Normal}
  priority: Priority,

  {:time}
  due: Option<int>)

Rows.Read(NewTaskSchema(), "due,title\n2026-02-01,Buy milk\n")   // Success([NewTask("Buy milk", Normal, Some(1769904000000))])
Rows.Write(NewTaskSchema(), tasks)                                // title,priority,due and a row for each
Rows.Header(NewTaskSchema())                                      // piece by piece, for long output: first this,
Rows.WriteRows(NewTaskSchema(), some)                             // and then these
```

- **Reading** finds columns by their names in the first row, in any order, and leaves other columns alone. An empty field is `null`, or
  what the schema says for a field that is left out. Empty lines and the byte order mark of spreadsheets are skipped. Two columns
  with the name of one field, and cells after the last column, are errors.
- **What is wrong** says where: `row 3: title must have at least 1 character; due must be ...`. Rows count as in a spreadsheet: the
  names are in row 1. `datatype Error = NotCsv(error) | Empty | NoColumn(name) | SameColumn(name) | MoreCells(row) | WrongRow(row, problems)`; `Describe(error)` is a text for
  people. The first row that is wrong ends it.
- A list or an object in a field is written as JSON. A field with the schema `Anything()` comes back as a text.
- Any separator that [`Csv`](Csv.md) takes: `Rows.Read(schema, text, ';')`. What it says about formulas in spreadsheets is true here too.

Proved: `Read(schema, Write(schema, xs)) == Success(xs)`, when the schema is correct and each row can say its value (`ReadWrite`).
`IsKept(properties, json)` is that condition, and can be tested: an empty text that is not the default cannot be told from no text.
