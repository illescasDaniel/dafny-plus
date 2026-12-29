# Plus.Opening

What a statement does to the transaction that it is in, as far as its first words say. [`Plus.Db`](Db.md) asks it about every statement; programs do not need it.
Pure. Package `plus-db`.

`EffectOf(text, dialect)` looks behind spaces, semicolons and comments, as each database reads them: `#` and `/*! ... */` in MySQL, comments in comments in PostgreSQL.

| Effect | Statements | On a `Database` | In a transaction |
|---|---|---|---|
| `Plain` | all others | runs | runs |
| `Ends` | `BEGIN`, `COMMIT`, `ROLLBACK`, `END`, ... ; in MySQL also `LOCK TABLES`, `SET autocommit`, and comments that it runs | `WrongStatement` | `WrongStatement` |
| `Commits` | in MySQL: `CREATE`, `ALTER`, `DROP`, ... , which keep what was done before | runs | `WrongStatement` |
| `Marks` | `SAVEPOINT`, `RELEASE`, `ROLLBACK TO` | `WrongStatement` | runs, unless the name begins with `plus_db_` |

`HasSecond(text)` is for MySQL, which would run all statements of a text.

**This is the first guard and not the only one.** Words do not tell everything, so then the databases are asked:

- **SQLite** asks the library whether a statement may begin or end a transaction, when it prepares it. The answer is no.
- **PostgreSQL** takes one statement in a text, and says after each whether the transaction goes on.
- **MySQL** says neither. The library sets a savepoint at the beginning; when it is gone at the end, something has ended the transaction. After a statement on a `Database` that may have
  left a transaction open, such as `CALL`, it looks for one, which would swallow what others write on that connection: that is undone, and a `WrongStatement`.

In MySQL a procedure can `COMMIT`. What it kept stays, but the transaction then fails with `WrongStatement`. Only when a deadlock comes after it, there is no word: MySQL then
removes the savepoint as well.

**Proved:** `LeadChangesNothing`: with spaces, semicolons and whole comments in front, a statement has the same effect as without.
