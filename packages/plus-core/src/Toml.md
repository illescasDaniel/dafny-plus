# Plus.Toml

Reads and writes [TOML 1.1](https://toml.io), the format of settings and project files. It becomes [`Json`](Json.md), so a [schema](Schema.md) checks it and makes your own datatype of it. Pure Dafny, no externs.

```dafny
import Plus.Toml

var json :- Toml.Parse("port = 8080\n[database]\nurl = \"notes.db\"\n");      // Failure("line 3: a text needs quotes: notes")
var text :- Toml.Write(json);                                                   // the same text again
```

With `{:json}` on a datatype, [`dafny-plus derive`](../../../tools/README.md) writes its schema, and then no `Json` is needed:

```dafny
datatype {:json} Config = Config({:default 8080} port: nat, database: Database)

var config :- Toml.OfText(ConfigSchema(), text);     // Failure("database.url is missing")
Toml.ToText(ConfigSchema(), config)
```

| TOML | Json |
|---|---|
| texts of all four kinds | `String` |
| `42` `0xff` `1_000` `6.02e23` | `Number`, exactly: `0.1` is one tenth |
| `true` | `Bool` |
| `1979-05-27 07:32:00z` | `String`, always written as `1979-05-27T07:32:00Z`, which the schemas for dates and times read. `Write` puts it in quotes, as any text |
| `[a.b]`, `a.b = 1`, `{ b = 1 }`, `[[a]]` | `Object`, and `Array` of them |

`inf` and `nan` are refused: they are no exact numbers. So are keys with more than 512 parts, and numbers with more than 1000 digits. `Write` leaves out fields that are `Null`, as TOML has none, and puts the values of a table before the tables in it.

Proved: no object has a name twice (`HasDistinctNames`), and what a key says is put at the place that it names (`Change`). Tested: the [official suite](https://github.com/toml-lang/toml-test) for 1.1.0. All of its 362 invalid texts
are refused, and 186 of 189 valid ones are read right; the other three have `inf` or `nan`. 3000 random values were written, and read back the same by this module and by Python's `tomllib`.

A file with two tables for each of 9000 things, 1.5 MB, takes about 0.16 s, half as long as in [Python](../../../docs/benchmarks.md#regular-expressions-and-formats).
