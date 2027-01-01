---
id: DOC-011
title: One way to use three databases
summary: Why queries are typed values and not SQL texts, how values stay apart from SQL, why conditions have no third truth value, and how transactions, migrations and drivers are handled
type: decision
status: current
updated: 2026-12-31
verified: 2027-01-01 487f5fb
covers: [packages/plus-db/src, packages/plus-sqlite/src, packages/plus-postgres/src, packages/plus-mysql/src]
related: [DOC-005, DOC-007, DOC-012]
supersedes:
superseded_by:
---

# One way to use three databases

Programs should work with rows as values of their datatypes, on a file while developing and on a server later, and never build SQL out of texts from outside.

## Choice

- **Queries are values** over typed columns. A lemma can say something about them: that a filter never loses "of this account", for instance.
- **A `Statement` keeps SQL and values apart** until the driver has both. Proved: the text does not depend on the values.
- **Two truth values.** Conditions are written so that `NULL` cannot make them unknown. `Matches`, for joins, is the one exception.
- **`SERIALIZABLE` transactions,** run again after a conflict, up to ten times in all. The pauses grow with the time that an attempt took: with fixed ones of some
  75 ms together, a third of 240 tasks from 16 clients were refused when a commit took 30 ms.
- **What to do is a value too:** [plans](plans.md).
- **Migrations are a list that only grows,** compared by their SQL.
- **Long lists go on from a place,** the values of the last row, and not after a number of rows. `Paged` is still there for people who want page numbers, up to a depth.
- **Several guards for the end of a transaction,** since each database has another way to hide one: a verified look at the first words, then what the database itself knows.
- **A small package for each database,** and one set of tests for all.

## How a place in a list becomes SQL

A million rows, the 20 after row 500 000, ordered by a time and the key, with an index on both. Milliseconds, for 2026-12-29:

| | SQLite | PostgreSQL | MySQL |
|---|---|---|---|
| `OFFSET 500000` | 21 | 1387 to 1779 | 4044 |
| `(made, id) > (?, ?)` | fast | fast | 2636 |
| `made > ? OR (made = ? AND id > ?)` | 23 | 1334 | fast |
| `made >= ? AND (made > ? OR (made = ? AND id > ?))` | 0.05 | 0.27 | 0.39 |

So the last one it is, everywhere. Row values also cannot go up in one column and down in another, or have an end for `NULL`; rows with and without a value in the first
column are two queries for that reason.

## Rejected

- **An ORM with objects that save themselves:** Dafny values do not change, and hidden queries are hard to reason about.
- **A parser of SQL for `COMMIT`:** three dialects, and still blind to procedures. The words at the beginning and a question to the database see more.
- **Signed places:** a key to look after, and nothing to protect: a place cannot show a row that the query does not have.
- **SQL texts only:** no types, and the risk of putting a value into them.
- **The weaker isolation that servers have by default:** faster, but then a transaction does not see the data as if it ran alone.

## Consequences

- What the databases cannot do alike is documented and not hidden: MySQL cannot undo a change of tables, SQLite has one writer at a time.
- Writers of one SQLite `Database` wait in a line of our own (`Turns` in `SqliteExterns.cs`). SQLite only knows asking again after a pause: with 64 clients that
  add rows, some waited 1.4 s. That code is trusted, and tested with 16 clients at once.
- Plans that find somebody else writing go to a queue (`Queue`, same file). One thread performs them, as many as are there in one transaction, for 5 ms at most, each
  inside of a `SAVEPOINT`. What cost most before was not the disk but waking up the next thread for each turn. If the transaction as a whole is lost, for instance
  because one of them breaks a deferred foreign key, each runs again on its own, so no plan can spoil another one. The price: a slow plan delays the answers of
  those that share its transaction. `Transact` and `Begin` do not do this, since what runs there may have effects of its own, or depend on its thread.
- A pool does not know that the server was started again, or that something between the two closed its connections. One that nobody used for a second is asked first
  whether it still works, which costs one more trip to PostgreSQL or MySQL after a pause.
- [Work for later](../../packages/plus-db/src/Jobs.md) is a table in the same database, and no other server: only so is it added in the same transaction as the rest. One thread takes jobs and
  writes down what became of them, many in one statement. When each thread did that for itself, they waited for each other's rows, and PostgreSQL did a hundredth of the jobs.
  When the database refuses that statement because of one of them, they go one by one, so that the others are not held up.
- What `Plus.Tables` cannot express, such as subqueries, is SQL of your own, still with the values apart.
- That the databases read quotes and add up as assumed is tested on all three, and not proved.
