# derive

Writes the JSON schemas and the database tables of datatypes, from notes in the datatypes. Why: [decision](../docs/decisions/derived-code.md).

<!-- from templates/service/src/Model.dfy -->
```dafny
datatype {:json} {:table "notes"} Note = Note(
  {:generated} id: nat,
  text: string,
  {:time} created: int)
```

```bash
scripts/derive.sh templates/service/src            # writes Model.derived.dfy next to Model.dfy
```

```bash
scripts/derive.sh --check templates/service/src    # writes nothing; exit code 1 when a file is not up to date
```

`Model.derived.dfy` has the module `NotesModelDerived`: `NoteSchema()`, the table `Notes`, its columns `NoteId`, `NoteText` and
`NoteCreated`, and the lemmas `NoteSchemaIsCorrect` and `NotesIsCorrect`. Commit it: it is code like any other, and shows in a review what a
note did. **derive does not have to be trusted**: Dafny proves what it wrote, so a field that ends up in the wrong place does not pass.

What Dafny cannot see: a derived file that is older than its notes (`--check` and `scripts/quick.sh verify` can), and a limit or a name that is not what you meant.

## Notes

| On | Note | |
|---|---|---|
| a datatype | `{:json}` | a schema. Several constructors without fields are names, such as `"low"` |
| | `{:table "tasks"}` | a table, and a constant for each column: `TaskId` for `id` of `Task` or `TaskRow` |
| a constructor | `{:name "very-high"}` | its name in JSON and in the database |
| a field, in JSON | `{:between 1, 200}` | limits of a number, or of the length of a text; also inside `Option` and `seq` |
| | `{:most 10}` | the length of a `seq` |
| | `{:time}`, `{:decimals 2}` | an `int` that is a time in ISO 8601, or a decimal number |
| | `{:default Normal}` | when it is left out. `Option` can always be left out |
| | `{:about "..."}`, `{:name "..."}` | its description; its name, when it is not the one of the field |
| | `{:schema Mine()}` | any other schema |
| a field, in a table | `{:generated}`, `{:key}`, `{:unique}` | |
| | `{:references TaskId, Cascade}` | or `Refuse`, which is the default, or `SetNull` |
| | `{:initially 0}`, `{:column "..."}` | for a column added later; its name, when it is not the one of the field, in snake case |
| | `{:stored T.JsonOf(PlaceSchema())}` | any other type of a column; `T` is `Plus.Tables` |

The two are apart: the limits of JSON are not in the database. A datatype can have both while the API shows everything that is stored; for a
column that is nobody's business, make two datatypes, as in the [task list](../examples/tasks-server/src/Rows.dfy). Every note is in
[Sample.dfy](derive-sample/src/Sample.dfy), and what became of it in [Sample.derived.dfy](derive-sample/src/Sample.derived.dfy).

Write by hand, with the same functions: datatypes with type parameters, with several constructors that have fields, with more than ten fields, or whose JSON
has another structure. A field of type `Place` uses `PlaceSchema()`, whoever wrote it.
