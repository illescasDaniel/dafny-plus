# Plus.Mongo

[MongoDB](https://www.mongodb.com), with the types of the program. What to find and to change is said with [Documents](Documents.md).

```dafny
var db :- Mongo.Open("mongodb://localhost:27017/shop");

var id :- Mongo.Insert(db, Books, Book("Emma", 1815));
var old :- Mongo.All(db, Books.Where(Year.Below(1900)).OrderBy(Title.Ascending()).Limit(10));
var changed :- Mongo.Change(db, Books, [Year.To(1816)], Title.Is("Emma"));
var gone :- Mongo.Delete(db, Books, Year.Below(1500));
```

| Finding | |
|---|---|
| `All(db, find)`, `First`, `Count`, `Exists` | |
| `Read(db, find)` | a `Cursor`: little by little, for more than should be in memory |
| `Gathered(db, collection, stages, schema)` | groups, joins and sums, as an "aggregation pipeline" in JSON |

| Changing | |
|---|---|
| `Insert`, `InsertAll` | many together are many times faster |
| `Change(db, Books, changes, condition)` | all for which it is true; how many |
| `ChangeFirst(db, find, changes)` | only the first one, and returns it. Nobody else gets the same: so several programs can share work |
| `ChangeOrInsert(db, Books, changes, condition)` | or a new one, when there is none |
| `Save(db, Books, value)` | in the place of the one with its `_id`, or new |
| `Delete(db, Books, condition)` | |
| `CreateIndex(db, Books, [Title.Ascending()], unique := true)` | with `seconds := Some(3600)` documents go away by themselves |

All of them take a `Session`: the database, or a transaction. `db.Command(json)` is for what has no method here.

## Transactions

`Transact(db, work)` keeps all changes of `work.Do(session)`, or none when it fails, and starts again when somebody else changed the same documents at that moment. MongoDB can do this only
on a replica set, which may be one server (`mongod --replSet r`, then `rs.initiate()`), and on a cluster.

## Good to know

- The address has the name of the database, and all options of MongoDB's drivers: `mongodb+srv://`, `replicaSet`, `tls`, `authSource`. Errors never contain it, since it has the password.
- When no server answers, a call is `NoConnection` after 10 seconds (`serverSelectionTimeoutMS`). When a server of several goes away, calls wait for the next one and go on.
- `Duplicate` is a second document with the same `_id`, or the same value in a unique index.
- A document that does not fit its schema is `WrongData`, with the place in it and why.
- Numbers in floating point, from other programs, are read as the shortest decimals that mean them.

The C# behind it is over the driver of MongoDB. It works in native executables, which the driver itself does not promise: the tests run there too.
