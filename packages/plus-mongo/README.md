<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-mongo</h1>

<p align="center"><b>MongoDB, with the types of the program.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

<!-- from packages/plus-mongo/tests/ReadmeTests.dfy -->
```dafny
const Books := Collection("readme_books", BookSchema())
const Title := At("title", S.Strings())
const Year := At("year", S.Ints())
```

<!-- from packages/plus-mongo/tests/ReadmeTests.dfy -->
```dafny
var _ :- Mongo.Insert(db, Books, Book(title, 1815));
var _ :- Mongo.Change(db, Books, [Year.To(1816)], Title.Is(title));
r := Mongo.All(db, Books.Where(Year.Below(1900)).OrderBy(Title.Ascending()).Limit(10));
```

`db` is of `Mongo.Open("mongodb+srv://user:password@cluster.example.net/shop")`.

The words are those of [plus-db](../plus-db/README.md): `Is`, `Below`, `Where`, `OrderBy`, `To`, `Transact`.

## Good to know

- **The compiler checks the types**: `Year.Is("1815")` does not compile.
- **Proved: a text of a user stays a text.** It can never become an operator such as `$gt`, the usual hole in programs with MongoDB.
- **Transactions** start again by themselves when others got in between. MongoDB needs a replica set for them, which may be one server.
- **Native executables work**, also with `mongodb+srv` and passwords.

All details: [Mongo](src/Mongo.md), [Documents](src/Documents.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
