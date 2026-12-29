---
id: DOC-011
title: One way to use three databases
summary: Why queries are typed values and not SQL texts, how values stay apart from SQL, why conditions have no third truth value, and how transactions, migrations and drivers are handled
type: decision
status: current
updated: 2026-12-29
verified: 2026-12-29 24768cd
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
- **A small package for each database,** and one set of tests for all.

## Rejected

- **An ORM with objects that save themselves:** Dafny values do not change, and hidden queries are hard to reason about.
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
- What `Plus.Tables` cannot express, such as subqueries, is SQL of your own, still with the values apart.
- That the databases read quotes and add up as assumed is tested on all three, and not proved.
