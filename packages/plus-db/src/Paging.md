# Plus.Paging

A long list part by part, each from where the last one ended. Programs use `Continued` of [`Plus.Plans`](Plans.md#long-lists); this module has the
conditions it makes and what is proved about them. Pure. Package `plus-db`.

A **place** is what a row has in the columns that the list is ordered by, with the key at the end, so no two rows have the same one.

| | |
|---|---|
| `Decisive(query)` | the orders of the query with the columns of the key behind them; `None` without a key, and for groups |
| `Placing(query, orders)` | the query in that order, each row with its place |
| `Here(orders, optional, place)`, `Beyond(orders, optional, place)` | the condition for the rows after the place, in two parts: those like it, with or without a value in the first column, and then the others, if any are left |
| `PlaceText(place)`, `ReadPlaceText(text, orders, optional)` | letters and digits for a client; `None` for what is no place in this order, or has more than 4096 characters |

For `ORDER BY made DESC, id DESC` the condition is `made <= ? AND (made < ? OR (made = ? AND id < ?))`. The first half looks superfluous, and is what makes
databases begin at that place of the index. [Measurements](../../../docs/decisions/databases.md#how-a-place-in-a-list-becomes-sql).

## Proved

| Lemma | Says |
|---|---|
| `AfterIsLater` | the condition is true for exactly the rows that come after the place, also with columns that may be empty |
| `PartsAreAll`, `HereIsFirst` | the two parts together are those rows, no row is in both, and the first part comes first |
| `PagesAreTheList` | all parts, one after the other, are the list: every row once, in its order |
| `ReadPlaceTextOfPlaceText` | the text of a place is read back as that place |
| `StaysWithin` | a condition of a place only takes rows away from those of the query. (For conditions made of comparisons; those with a `Contains` or SQL of your own are joined with `AND` in the same way) |

The lemmas are about the conditions and a model of a list. That `Continued` puts them together right, with one or two queries for a part, is tested and not proved.
Taken for granted: that the database compares values in the way in which it orders them. The tests go through lists in 68 orders on all three databases.
