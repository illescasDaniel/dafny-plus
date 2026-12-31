# Plus.Documents

What to find in a collection of documents, in which order, and what to change. Pure: [Mongo](Mongo.md) does it.

```dafny
const Books := Collection("books", BookSchema())
const Title := At("title", S.Strings())
const Year := At("year", S.Ints())
const City := At("city", S.Strings())
const Address := At("address", AddressSchema())

Books.Where(Year.Below(1900).AndAlso(Contains(Title, "emma"))).OrderBy(Year.Descending()).Limit(10)
Books.Where(Address.Inside(City).Is("Bath"))
Books.WhereSome(author, a => Author.Is(a))                 // only if the user has asked for one
```

A `Place` is a field, with the [schema](../../plus-core/src/Schema.md) of its values. So `Year.Is("1815")` does not compile.

| | |
|---|---|
| values | `Is`, `IsNot`, `Below`, `AtMost`, `Above`, `AtLeast`, `OneOf` |
| whether it is there | `IsNull`: null, or not there. `IsThere` |
| texts | `Contains`, whether large or small letters; `StartsWith`, fast with an index. MongoDB refuses texts of more than about 32 kB in both |
| lists | `Has(Tags, S.Strings(), "new")` |
| together | `AndAlso`, `OrElse`, `Not`, `Always` |
| changes | `To`, `Increase`, `Remove`, `Initially`; for lists `Add`, `AddNew`, `TakeOut`. What is added is one item, whatever a user wrote in it. `Increase(5)` is 0.05 more with `S.Decimals(2)`, as `To(5)` is 0.05 |
| what is not here | `Raw(json)`, in the words of MongoDB |

## Values that JSON does not have

| Schema | in the program | in the database |
|---|---|---|
| `Ids()` | 24 hexadecimal digits | ObjectId |
| `Dates()` | milliseconds since 1970 | date |
| `Blobs()` | bytes | binary |

Numbers: whole ones are integers of 64 bits. Those with decimals are exact, with up to 34 digits (Decimal128), not floating point.

These are objects with one name in JSON: `{"$oid": "65a1…"}`, and `$date`, `$binary`, `$numberDouble` and `$numberDecimal`. So a user who fills in a field of `S.Anything()` can put an id or a
date there, and no more than that: a pattern or a value that is larger than all others would find more than itself, and is refused (`OutOfRange`). Such values are read, and not written.

## Proved

- `SameTextSameCondition`: what is sent says which condition it is. So a text of a user is a text, never an operator such as `$gt`, whatever is in it. Not for `Raw`. How JSON becomes BSON is C#, and tested.
- `EveryChangeIsMade`: no change is lost when several are sent together. The same field twice is an error of the call, and nothing is changed.
- `SchemasAreCorrect`: what the three schemas write, they read.
