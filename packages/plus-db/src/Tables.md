# Plus.Tables

Tables, queries and changes, with types. Package `plus-db`; pure and verified. [`Plus.Db`](Db.md) runs them.

Most tables need not be written: [`derive`](../../../tools/README.md) makes them from `datatype {:table "notes"} Note(...)`. By hand:

```dafny
datatype Note = Note(id: nat, title: string, due: Option<int>)

const Id := Col("notes", "id", Nats()).Generated()
const Title := Col("notes", "title", Texts())
const Due := Col("notes", "due", Nullable(Ints()))

const Notes: Table<Note> := Table3("notes",
  Id.From((n: Note) => n.id),
  Title.From((n: Note) => n.title),
  Due.From((n: Note) => n.due),
  make := (id, title, due) => Note(id, title, due))
```

One row is one value of your datatype. `From` says where the value of a column comes from, and `make`
puts a row together from them. Dafny refuses the table when `make` does not give back the same row, such as when two columns of
the same type are mixed up.

## Columns

| Type | In Dafny | SQLite | PostgreSQL | MySQL |
|---|---|---|---|---|
| `Ints()`, `Nats()`, `Positives()` | `int`, `nat`, `Positive` | `INTEGER` | `BIGINT` | `BIGINT` |
| `Bools()` | `bool` | `INTEGER` 0 or 1 | `BOOLEAN` | `BOOLEAN` 0 or 1 |
| `Texts()` | `string` | `TEXT` | `TEXT` | `LONGTEXT`, or `VARCHAR(256)` |
| `Blobs()` | `seq<uint8>` | `BLOB` | `BYTEA` | `LONGBLOB`, or `VARBINARY(255)` |
| `Nullable(type)` | `Option<T>` | may be `NULL` | | |
| `Choice([("low", Low), ...])` | a datatype with names | as `Texts()` | | |
| `JsonOf(schema)` | anything with a `Plus.Schema`. For the database it is a text, also a number: `Below` and `OrderBy` compare characters | as `Texts()` | | |
| `As(type, make, split)` | your own type over another one | | | |

The short ones in MySQL are for columns with `Key`, `Unique` or `References`: 255 characters or bytes at most there. In MySQL
a longer text is `NotAccepted`, by a `CHECK` that `CreateStatement` adds, as MySQL alone cuts spaces off the end of a long text without a word. PostgreSQL has
a limit for such columns and for those with an index too, about 2700 bytes, and no texts with the character U+0000.

Times are usually `Ints()` with milliseconds since 1970 (`Plus.Clock`, `Plus.Date`).

Rules: `.Key()` (several make a key together), `.Generated()` (a key that the database numbers), `.Unique()`,
`.References(Other, Cascade)`, `.Initially(value)` for rows that are there when the column is added. `AddColumnStatement`
takes only what all databases can do for a table with rows, which the verifier checks: `Nullable` or `Initially`, no key, no
`Unique` (add an `IndexStatement(..., unique := true)`), no `Initially` together with `References`.

`IndexStatement("notes_by_author", "notes", [NoteAuthor.About(), Due.About()])` makes searching by those columns fast;
`DropIndexStatement(name, table)` removes it.

## Queries

```dafny
Notes.Where(Title.Contains("milk")).Where(Due.Below(Some(now))).OrderBy(Due.Ascending()).Limit(20)

LeftJoin(From(Notes), Authors, NoteAuthor.Matches(AuthorId))        // Query<(Note, Option<Author>)>
```

| | |
|---|---|
| Conditions | `Is`, `IsNot`, `Below`, `AtMost`, `Above`, `AtLeast`, `OneOf`, `Contains`, `StartsWith`, `IsNull`, `Matches` (another column); `AndAlso`, `OrElse`, `Not`; `Where(sql)` for your own |
| Queries | `Where`, `WhereSome(option, make)` for optional filters, `OrderBy`, `Limit`, `Offset`, `Join`, `LeftJoin`, `Map`, `Only(query, column)`; `table.As("other")` with `column.In("other")` to join a table with itself |

The values must have the type of the column: `Title.Is(5)` does not compile. **There is no third truth value**: a
condition is true or false for every row, as in Dafny. `Due.IsNot(Some(7))` includes the rows without a due time, and
`Not(c)` has exactly the rows that `c` does not have. `Contains` ignores the case of A to Z; beyond that, databases differ.
In SQLite, `Contains` and `StartsWith` see a text in a row only up to a character U+0000 in it, unless the text that they look for has one.
Texts are equal when all their characters are, in every database.

`None` is equal to `None` and neither less nor greater than anything: `Due.AtMost(None)` is `Due.Is(None)`. The exception is
`Matches`, which compares two columns as SQL does, so that joins are fast: `NULL` matches nothing.

**Changes** are a list: `Db.Change(db, Notes, [Title.To("milk"), Views.Increase(1)], Id.Is(7))`. For the body of a `PATCH`, `{:changes "NoteChange"}` on the
row makes [`derive`](../../../tools/README.md) write `NoteChanges(change)`, which is that list.

**Order.** Rows without a value come first when ascending and last when descending, unless `EmptyFirst()` or `EmptyLast()` says
otherwise. PostgreSQL's indexes have them the other way round, so for sorting a large table by a `Nullable` column there,
make the index with a `Raw("CREATE INDEX ... (due NULLS FIRST)")`.

## Counts, sums and groups

```dafny
Measured(db, From(Sales).Where(Day.Is(today)), Together(CountRows(), SumOf(Price)))       // (nat, int)

GroupBy(From(Sales), Product, SumOf(Price))                                               // Query<(string, int)>
  .Having(CountRows().AtLeast(2)).OrderBy(SumOf(Price).Descending()).Limit(10)              // the ten with the most
```

| Measure | |
|---|---|
| `CountRows()`, `CountOf(column)`, `CountDistinct(column)` | `nat`: rows, those with a value, different values |
| `SumOf(column)` | `int`, 0 when there is nothing |
| `SmallestOf(column)`, `LargestOf(column)` | `Option<T>`; for numbers and texts |
| `MeanOf(column)` | `Option<Mean>`: `sum` and `count`, so exact; `mean.Rounded(2)` is the mean times 100, rounded |
| `Together(a, b)`, `MapMeasure(measure, make)` | two at once; another value from one |

Several orders count from left to right: `OrderBy(SumOf(Price).Descending()).OrderBy(Product.Ascending())` puts equal sums in the order of
the product. The column of a group can be an order too.

`GroupBy(query, column, measure)` has a row for each value of the column, `GroupByBoth(query, first, second, measure)` for
each pair, and `CountBy(query, column)` is `GroupBy` with `CountRows()`. Of the orders that the query had before, only those by these
columns stay. `Where` chooses rows before they are grouped, `Having`
groups. Counts and sums can be compared there (`Equals`, `Below`, `AtMost`, `Above`, `AtLeast`), and need not be the measure
that is read. Every measure of a single value can be an order; a mean cannot.

A sum has no limit in PostgreSQL and MySQL. SQLite fails with `OutOfRange` when it does not fit into 64 bits, also half-way, with negative numbers still to come. More than 28
digits cannot be read from any of them.

The smallest and largest text, like the order of texts, is by character code in SQLite and MySQL. In PostgreSQL it is that of
the database's locale, unless it was made with `LOCALE 'C'`.

**Traps.** `OneOf` takes one argument per value: tens of thousands are too many. `Change` and `Delete` work on the table itself,
not on `table.As(...)`. With `Offset` the database reads all rows before that place: half a million of them take 20 ms in SQLite, and seconds in the others. For a list that may
grow long use [`Continued`](Plans.md#long-lists), which finds the place in an index, or read all of it with a `Cursor` ([Db](Db.md)).

Not here: groups by more than two columns, computed columns, subqueries. Write those as a
[`Statement`](Sql.md) and read them with `session.Rows`.

## Proved

`Table1IsCorrect` to `Table10IsCorrect`: when the column types are correct and `make` also gives back every
combination of values (`from(make(...))`), a row that is written is read back as the same value. `SimpleTypesAreCorrect`, `NullableIsCorrect`,
`ChoiceIsCorrect`, `AsIsCorrect` and `JsonOfIsCorrect` (for values within the limits of JSON) are for the types. For measures: `TogetherReadsBoth`, `WholeNumbersAreExact` and
`MeanIsExact`; `Rounded` is at most half a unit away. That the database adds up correctly is an assumption, tested in all three.
