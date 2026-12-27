<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-db</h1>

<p align="center"><b>Tables, queries and transactions with types, for SQLite, PostgreSQL and MySQL.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-db.svg" alt="A typed query becomes SQL text and values, which are kept apart until they reach SQLite, PostgreSQL or MySQL. Rows come back as values of your datatype." width="880"></p>

A table says how a row becomes a value of your datatype. Queries are values too: you can build them, pass them on, and prove things about
them.

```dafny
datatype Note = Note(id: int, title: string, due: Option<int>)

const Id := Col("notes", "id", Ints()).Generated()
const Title := Col("notes", "title", Texts())
const Due := Col("notes", "due", Nullable(Ints()))

function Notes(): Table<Note> {
  Table3("notes", Id, Title, Due, (id: int, title: string, due: Option<int>) => Note(id, title, due),
         (n: Note) => (n.id, n.title, n.due))
}

method Late(db: Database, now: int) returns (r: Result<seq<Note>, Error>) {
  r := All(db, From(Notes()).Where(Title.Contains("milk")).Where(Due.Below(Some(now))).OrderBy(Due.Ascending()).Limit(20));
}
```

`Title.Is(5)` does not compile, and a value is never part of the SQL text, whatever is in it. That is not a habit but a lemma:

<!-- from packages/plus-db/src/Sql.dfy -->
```dafny
// The same statement, but for the values.
ghost predicate SameButValues(a: Statement, b: Statement) {
  |a| == |b| && forall i | 0 <= i < |a| :: a[i] == b[i] || (a[i].Argument? && b[i].Argument?)
}

// The text that the database reads as SQL does not depend on any value, so no value can become SQL.
lemma TextIgnoresValues(a: Statement, b: Statement, dialect: Dialect)
  requires SameButValues(a, b)
  ensures ToText(a, dialect) == ToText(b, dialect)
```

## Modules

| | |
|---|---|
| [Tables](src/Tables.md) | columns, tables, conditions, joins, sums and groups |
| [Db](src/Db.md) | running them; rows as a stream, transactions, migrations |
| [Sql](src/Sql.md) | SQL of your own, with the values apart |

Open a database with [plus-sqlite](../plus-sqlite/README.md), [plus-postgres](../plus-postgres/README.md) or
[plus-mysql](../plus-mysql/README.md).

## Why it is like this

- **Conditions are true or false.** SQL has a third answer, `NULL`, and most surprises come from it. Here `Not(c)` has exactly the rows that `c`
  does not have.
- **The same everywhere.** One program and one set of tests for three databases; where they differ all the same, the documents say so.
  [The decision](../../docs/decisions/databases.md).
- **Transactions as if alone** (`SERIALIZABLE`), and tried again when two get in each other's way.
- **Migrations are a list that only grows**, compared by their SQL, so that a changed one is noticed.
- **Not here:** groups by more than two columns, and subqueries. Write those as SQL of your own.

It is used by the [task list](../../examples/tasks-server/README.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
