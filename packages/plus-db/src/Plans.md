# Plus.Plans

What to do with a database, as a value. A function returns a `Plan<T>`; nothing happens until somebody performs it. So the code that says
*what* has to happen is made of functions, and one line does it.

```dafny
function Rename(id: nat, name: string): Plan<Note> {
  Find(Notes.Where(Id.Is(id)), "There is no such note.").Then((note: Note) =>
  Change(Notes, [Name.To(name)], Id.Is(id)).As(note.(name := name)))
}

var note :- Perform(db, Rename(7, "Milk"));     // in a method
```

Package `plus-db`. [`Plus.Web`](../../plus-web/src/Web.md) performs plans for you: one for each request.

## Steps

| Plan | Ends in |
|---|---|
| `All(query)`, `First(query)`, `Count(query)`, `Exists(query)`, `Measured(query, measure)` | what the methods of [`Plus.Db`](Db.md) with these names return |
| `Find(query, message)` | the first row, or stops with `Missing(message)` |
| `Insert(table, row)`, `InsertAll`, `Update`, `Save`, `Change`, `DeleteWhere` | the row with its number; nothing; whether there was one; nothing; how many |
| `Continued(query, after, size)` | one `Part` of a list of any length, and where the next one begins: see [Long lists](#long-lists) |
| `Paged(query, page, size)` | one `Page` of the rows, with how many pages and rows there are; its JSON is `Pages("NotePage", NoteSchema())` of [`Plus.Schema`](../../plus-core/src/Schema.md) |
| `MustChange(plan, message)`, `MustChangeOr(plan, reason)` | nothing, or stops with `Missing`, or your reason, when no row was changed or deleted |
| `Rows(statement, read)`, `Run(statement)` | SQL of your own. When `Rows` changes something too, say `changing := true` |
| `Now()`, `RandomBytes(count)` | the time; bytes that nobody can guess |
| `Tell(topic, message)` | nothing: a message for others, for when the changes are kept, and only then |

## Putting plans together

| | |
|---|---|
| `Done(x)`, `Stop(reason)` | the plan that is over, with a value or with a reason |
| `plan.Then(x => another plan)` | goes on with what the plan ended in |
| `plan.Map(x => a value)` | makes something else of it |
| `plan.And(another plan)`, `plan.As(a value)` | the same, when it does not matter what the plan ended in |
| `Check(condition, reason)`, `OrStop(option, reason)` | go on, or stop |
| `Pair(a, b)` | both |
| `ForEach(items, x => plan)`, `Fold(items, start, (state, x) => plan)` | one after the other: with all results as a `seq`; with a state |
| `plan.IfTaken(message)`, `plan.Instead(reason => reason)` | other words when it stops. A transaction that cannot begin always stops the plan |

A plan stops with a `Reason`: `Missing`, `Taken`, `Forbidden`, `Unauthorized` or `NotValid` with a message for whoever asked,
`Refused(status, message)` for any other status of HTTP, or `Broken(error)`, which is for a log.

## Performing

`Perform(db, plan)` runs it in one transaction: all of it, or nothing when it stops. After a conflict with somebody else it starts again,
ten times in all and not after ten seconds. That is safe for every plan, as a plan has no effects of its own. In SQLite, plans that would have to wait for each
other share one transaction. Nobody can tell, except by the time: each is still kept or undone on its own, and who gets an answer has its rows in the database.
It is better when it does not happen: do not read a row again after `Insert`, which already returns it.

`Look(db, plan)` is for plans that only read: without a transaction, so it is in nobody's way. When the plan turns out to change
something, it starts again as `Perform`. `PerformWith` also returns what the plan wants told, and with
`keeping := false` takes every change back: what would come out?

## Long lists

```dafny
function Newest(after: Option<string>, limit: Positive): Plan<Part<Note>> {
  Continued(Notes.OrderBy(Id.Descending()), after, limit)
}
```

The answer has `items` and `next`; its JSON is `Parts("NotePart", NoteSchema())`. The client sends `next` back as `after`, and gets the rows behind that place, until
`next` is null. The database finds the place in an index, so with a million rows the part in the middle comes in 0.1 to 1 ms.

- **Any order, also with joins and with columns that may be empty.** The key of the table is added at the end, so that no two rows are in the same place. A table without a key,
  and groups, cannot do this: the plan stops with `Broken`.
- **Give the order an index:** `IndexStatement("notes_by_time", "notes", [Made.About(), Id.About()])` for `OrderBy(Made.Descending())`. When very many rows have the same value in the first column
  (300 000 done tasks), finding the place among them takes longer: up to 17 ms in SQLite, and 130 ms in PostgreSQL.
- **Send the same filters and order again.** Another order is noticed when its columns have other types; otherwise the list goes on from a place that means something else. What the text
  says cannot do more than that: it only takes rows away from those that the query has, which is proved. So it needs no signature.
- **It is not secret.** Whoever has `next` can find out what the last row has in the columns of the order and the key.
- When rows come or go meanwhile, nobody sees one twice or misses one that stayed where it was. With pages that happens.
- There is no way back, and no number of all rows. `Paged` has both, for lists that people leaf through: it takes longer for later pages, so it stops with `NotValid`
  at 100 000 rows; `deepest` changes that.

[`Plus.Paging`](Paging.md) has the conditions and the proofs.

## Good to know

- **Write the type of a lambda's parameter,** `(note: Note) => ...`: Dafny needs it as soon as you use a member of it. A function with a
  name needs nothing: `Me(Ids()).And(Path("id", Ids())).To(Read)`.
- **`nat` in lambdas** can be taken for `int` (*Plan&lt;int&gt; is not known to be an instance of Plan&lt;nat&gt;*). Name the type
  at the call in the lambda, `Telling<nat>(...)`, or give the rest a function of its own with a type.
- **Each `Then` is one question to the database.** It is as fast as the same calls in a method, and `ForEach` over 100 000 items does
  not need more stack than over one.
- **Nest to the right,** as in the examples: `a.Then(x => b.Then(y => c))`. In a chain `a.Then(...).Then(...).Then(...)` every link costs time at each
  later question. For a few that does not matter; for one per item use `ForEach` or `Fold`.
- **"Change it if it is still so" is one step:** `MustChangeOr(Change(Books, [Lent.To(Some(name))], Id.Is(id).AndAlso(Lent.Is(None))), Taken("It is lent."))`.
- **Tables are changed in migrations,** not in plans: in MySQL, `CREATE TABLE` would end the transaction, so it is refused.
- What does not fit: rows as a stream (`Db.Read`), and effects on something else than the database, such as sending mail. Those
  are methods; a plan can write down that a mail is to be sent.

## Proved

| Lemma | Says |
|---|---|
| `AsksOnlyThen`, `AsksOnlyMap`, `AsksOnlyPair`, `AsksOnlyInstead` | what holds for every question of two plans holds when they are put together |
| `AllOnlyReads`, `FirstOnlyReads`, `FindOnlyReads`, `CountOnlyReads`, `ExistsOnlyReads`, `RowsOnlyReads` | `OnlyReads(plan)`: whatever the database replies, it is not changed |

`AsksOnly(plan, rule)` is for rules of your own about every question that a plan can ask. The proofs are about the plan. That `Perform`
does what it says is tested on all three databases, together with conflicts, and not proved.
