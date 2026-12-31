# Plus.Json

JSON (RFC 8259) as values, as text and as your own datatypes. Pure Dafny, no externs.

```dafny
import Plus.Json

Json.Parse("{\"a\": [1, true]}")   // Success(Object([("a", Array([Number(1, 0), Bool(true)]))]))
Json.Write(Json.Object([("a", Json.OfInt(1))]))        // "{\"a\":1}"
```

`datatype Json = Null | Bool | Number(mantissa: int, exponent: int) | String | Array(seq) | Object(seq<(string, Json)>)`

- A number is exactly `mantissa * 10^exponent`, never rounded: `12.50` is `Number(1250, -2)`. So `1.0` and `1` are
  different values; compare numbers with `Simplest(a) == Simplest(b)`, or read them with a decoder.
  There is no negative zero: `-0` is `0`.
- The values are `Null`, `Bool(value)`, `Number(mantissa, exponent)`, `String(text)`, `Array(items)` and `Object(fields)`.
- Objects keep the order of their fields and also repeated names. `Get(json.fields, "a")`, which gives an `Option`, and `Field` take the first one.
- `Parse` is strict: no comments, trailing commas, or leading zeros, and no halves of surrogate pairs. More than
  `MaxDepth` (512) nested arrays and objects are refused, so a hostile text cannot exhaust the stack,
  and numbers with more than `MaxDigits` (1000) digits, or that many in the exponent, because the time
  to write them grows with the square of their length. A byte order mark (U+FEFF) at the start is refused too.
- `Write` is compact, without spaces. It has no depth limit: writing a value that your program nested tens of
  thousands of levels deep can exhaust the stack.

## Your own datatypes

```dafny
function EncodeUser(user: User): Json.Json {
  Json.Object([("name", Json.String(user.name)), ("age", Json.OfInt(user.age))])
}

function DecodeUser(json: Json.Json): Result<User, Json.Error> {
  var name :- Json.Field(json, "name", Json.AsString);
  var age :- Json.Field(json, "age", Json.AsNat);
  Success(User(name, age))
}

const Users := Json.Codec(EncodeUser, DecodeUser)

Json.Encode(Users, User("Ana", 30))                    // "{\"name\":\"Ana\",\"age\":30}"
Json.Decode(Json.ListOf(Users), "[{\"name\": 5}]")     // Failure(WrongKind([Index(0), Key("name")], StringKind))
Json.Describe(error)                                   // "[0].name must be a string"
```

| For | Decoder | Codec |
|---|---|---|
| basic values | `AsBool`, `AsInt`, `AsNat`, `AsString` | `Bools()`, `Ints()`, `Nats()`, `Strings()` |
| amounts | `AsDecimal(places)`: 12.5 with two places is 1250 | `Decimals(places)` |
| lists | `AsList(json, decoder)` | `ListOf(codec)` |
| fields | `Field(json, name, decoder)`, `OptionalField` (missing or `null` is `None`) | `OptionOf(codec)` (`None` is `null`) |
| all fields, any names | `AsObject` | |

`AsInt` accepts `12.0` and `1.2e1`, and refuses exponents beyond 1000: `1e1000000000` is a short text and a number of
hundreds of megabytes. That is also true below -1000, where the value could still be whole.

Errors: `UnexpectedEnd`, `UnexpectedCharacter(position)`, `InvalidEscape(position)`, `TooDeep(position)`,
`TooLong(position)` from the text; `Missing(path)`, `WrongKind(path, expected)`, `OutOfRange(path)` from decoding.

To write many values into one text, `Json.PutValue(out, json)` puts one into a [`Buffer<char>`](Buffers.md). For bytes there is [JsonBytes](JsonBytes.md), which also reads them (`JsonBytes.Parse`).

## Proved

| Lemma | Statement |
|---|---|
| `ParseWrite` | `Parse(Write(json)) == Success(json)`, for values that `Fits`: at most `MaxDepth` levels and `MaxDigits` digits |
| `DecodeEncode` | `Decode(codec, Encode(codec, x)) == Success(x)` for a codec that is `Correct`, same condition |
| `WriteIsOneLine` | what `Write` gives is one line, whatever is in it: so each line of a file can hold a value |
| `BasicCodecsAreCorrect`, `DecimalsAreCorrect`, `ListOfIsCorrect` | the codecs above are `Correct` |
| `OptionOfIsCorrect` | the same for `OptionOf(codec)`, if `codec` never writes `null` itself |
| `SimplestOfZeros` | zeros at the end of a number do not change its `Simplest` form |

`Correct(codec)` is for you to prove about your own codec; `UsersAreCorrect` and `UsersSurvive` in
`tests/JsonTests.dfy` are examples.
Nothing is proved about texts that `Write` does not produce; the tests cover those.

Not here: indented output, codecs generated from a datatype (Dafny has no reflection), floating point.
