# Plus.Sql

SQL statements as data. Package `plus-db`; pure and verified. Most programs only need [`Plus.Tables`](Tables.md) and
[`Plus.Db`](Db.md); this is for SQL of your own.

```dafny
Raw("SELECT title FROM notes WHERE author = ") + Arg(Value.Text(author)) + Raw(" AND stars > ") + Arg(Int(3))
```

A `Statement` is a sequence of pieces: `Code(sql)`, `CodeFor(sqlite, postgres, mysql)` where the databases differ, `Name(name)`
for tables and columns, `Argument(value)` for values. `ToText` makes the text for a database, with a placeholder for
each value, and `Arguments` the values.

| Lemma | Says |
|---|---|
| `TextIgnoresValues` | the SQL text is the same whatever the values are: **no value can become SQL** |
| `InQuotesIsOneText` | a quoted name (`Quoted`) or text (`TextLiteral`) is read back as exactly that and ends where it should, whatever is in it |
| `LikeTextIsLiteral` | `LikeText(text)` in a `LIKE ... ESCAPE '!'` pattern matches that text only: its `%` and `_` are ordinary characters |

The lemmas are about how the databases read quotes, written down in Dafny (`QuotedAt`, `LikeMatches`); that they do read them
so is an assumption, tested in `plus-sqlite`, `plus-postgres` and `plus-mysql`. For PostgreSQL it needs
`standard_conforming_strings`, on by default. MySQL reads quotes in another way, unless told otherwise: `Plus.Mysql` sets the SQL
mode of every connection, so do not change it, and do not give the text of `ToText` to another program there.

**One statement at a time**: SQLite would also take several with `;` between them, PostgreSQL not when there are values.

`Raw` and `Code` take SQL as it is. Never put text from outside into them; that is what `Arg` is for.

Values: `Null`, `Bool`, `Int` (64 bits), `Number(mantissa, exponent)` for decimal numbers, `Text`, `Blob`. SQLite has no
decimal numbers: there a `Number` is a floating-point number with some 15 digits. For amounts of money, use an `Int` of
the smallest unit.
