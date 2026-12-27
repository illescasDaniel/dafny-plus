# Plus.Tables

Tables, queries and changes, with types. Package `plus-db`; pure and verified. [`Plus.Db`](Db.md) runs them.

```dafny
datatype Note = Note(id: int, title: string, due: Option<int>)

const Id := Col("notes", "id", Ints()).Generated()
const Title := Col("notes", "title", Texts())
const Due := Col("notes", "due", Nullable(Ints()))

function Notes(): Table<Note> {
  Table3("notes", Id, Title, Due, (id: int, title: string, due: Option<int>) => Note(id, title, due),
         (n: Note) => (n.id, n.title, n.due))
}
```

One row is one value of your datatype. The last two arguments say how to make it from the columns and how to take it
apart.

## Columns

| Type | In Dafny | SQLite | PostgreSQL |
|---|---|---|---|
| `Ints()`, `Nats()` | `int`, `nat` | `INTEGER` | `BIGINT` |
| `Bools()` | `bool` | `INTEGER` 0 or 1 | `BOOLEAN` |
| `Texts()` | `string` | `TEXT` | `TEXT` |
| `Blobs()` | `seq<uint8>` | `BLOB` | `BYTEA` |
| `Nullable(type)` | `Option<T>` | may be `NULL` | |
| `Choice([("low", Low), ...])` | a datatype with names | `TEXT` | `TEXT` |
| `JsonOf(schema)` | anything with a `Plus.Schema` | `TEXT` | `TEXT` |
| `As(type, make, split)` | your own type over another one | | |

Times are usually `Ints()` with milliseconds since 1970 (`Plus.Clock`, `Plus.Date`).

Rules: `.Key()` (several make a key together), `.Generated()` (a key that the database numbers), `.Unique()`,
`.References(Other, Cascade)`, `.Initially(value)` for rows that are there when the column is added. `AddColumnStatement`
takes only what both databases can do for a table with rows, which the verifier checks: `Nullable` or `Initially`, no key, no
`Unique` (add an `IndexStatement(..., unique := true)`), no `Initially` together with `References`.

## Queries

```dafny
From(Notes()).Where(Title.Contains("milk")).Where(Due.Below(Some(now))).OrderBy(Due.Ascending()).Limit(20)

LeftJoin(From(Notes()), Authors(), NoteAuthor.Matches(AuthorId))        // Query<(Note, Option<Author>)>
```

| | |
|---|---|
| Conditions | `Is`, `IsNot`, `Below`, `AtMost`, `Above`, `AtLeast`, `OneOf`, `Contains`, `StartsWith`, `IsNull`, `Matches` (another column); `AndAlso`, `OrElse`, `Not`; `Where(sql)` for your own |
| Queries | `Where`, `WhereSome(option, make)` for optional filters, `OrderBy`, `Limit`, `Offset`, `Join`, `LeftJoin`, `Map`, `Only(query, column)`, `CountBy(query, column)`; `table.As("other")` with `column.In("other")` to join a table with itself |

The values must have the type of the column: `Title.Is(5)` does not compile. **There is no third truth value**: a
condition is true or false for every row, as in Dafny. `Due.IsNot(Some(7))` includes the rows without a due time, and
`Not(c)` has exactly the rows that `c` does not have. `Contains` ignores the case of A to Z; beyond that, databases differ.

`None` is equal to `None` and neither less nor greater than anything: `Due.AtMost(None)` is `Due.Is(None)`. The exception is
`Matches`, which compares two columns as SQL does, so that joins are fast: `NULL` matches nothing.

**Order.** Rows without a value come first when ascending and last when descending, unless `EmptyFirst()` or `EmptyLast()` says
otherwise. PostgreSQL's indexes have them the other way round, so for sorting a large table by a `Nullable` column there,
make the index with a `Raw("CREATE INDEX ... (due NULLS FIRST)")`.

**Traps.** `OneOf` takes one argument per value: tens of thousands are too many. `Change` and `Delete` work on the table itself,
not on `table.As(...)`.

Not here: sums and averages, `GROUP BY` for more than one column, subqueries. Write those as a
[`Statement`](Sql.md) and read them with `session.Rows`.

## Proved

`Table1IsCorrect` to `Table10IsCorrect`: when the column types are correct and `make` and `split` are the inverse of each
other, a row that is written is read back as the same value. `SimpleTypesAreCorrect`, `NullableIsCorrect`,
`ChoiceIsCorrect` and `AsIsCorrect` are for the types.
