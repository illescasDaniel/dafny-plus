# Plus.Like

What JSON should be like, place by place. Nothing is said about places that are not named, so an answer can get a new field and the test stays right. Pure, and proved: there are no problems
exactly when every place is as it should be. [`Has` of plus-test](../../plus-test/src/Test.md#checks) uses it.

```dafny
.Then(Has([
  ("id", AnyNumber),
  ("text", Is("milk")),
  ("tags", Count(2)),
  ("tags[0].name", Is("home")),
  ("tags", Each([("id", AnyNumber)])),
  ("deleted", NotThere)]))
```

A place is written as in JavaScript, `items[0].text`, and `""` is all of the body.

| | |
|---|---|
| `Is("milk")`, `IsNumber(3)`, `IsBool(true)`, `Null` | this value |
| `IsJson(json)` | this [`Json`](Json.md). The order of fields does not matter, and `1.50` is `1.5` |
| `AnyText`, `AnyNumber`, `AnyBool`, `AnyList`, `AnyObject`, `AnyValue` | something of this kind; `AnyValue` can be `null`, but has to be there |
| `NotThere` | no such field, in an object that is there, or no such item in a list that is there. So a name with a mistake in front of the last dot is a problem and not a proof |
| `Count(2)` | a list with so many items |
| `Each([("id", AnyNumber)])` | a list, in which every item is like this. An empty one is too |
| `So(json => json.Number? && json.mantissa > 0, "above 0")` | anything else |

`Problems(json, fields)` returns every place that differs, with what is there: `items[1].text should be "tea", and it is "milk"`. `Difference(one, other)` is the first place where two
values of JSON differ. Both are for answers in tests: a list of 100,000 items or so is too long for them.
