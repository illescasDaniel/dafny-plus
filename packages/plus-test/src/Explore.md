# Plus.TestExplore

Requests made from what the endpoints say about themselves, in the way of [Schemathesis](https://schemathesis.readthedocs.io). Package `plus-test`. As a step:

<!-- from examples/tasks-server/tests/ApiTests.dfy -->
```dafny
function {:scenario} NothingBreaks(): Scenario {
  Scenario("whatever is asked, the answer is one that the API describes")
    .Given(LoggedIn("Ana"))
    .When(Explore(TaskApp).Without("DELETE /session"))
}
```

`Explore(app, requests := 300, seed := 1)` asks each endpoint in turn. Half of the requests are right. In most others one thing is not, a parameter, a field of a form or a place in the
body, and a schema refuses it for sure. The scenario fails when

- an endpoint answers 500 or more, or halts;
- it answers with a status that it does not say. Those that come with the input are known: 400, 415, 422, and 401 for `Me`;
- an answer does not follow the schema in `.Returns(...)`;
- a value is accepted that the schema refuses.

The failure shows the request. The same `seed` makes the same requests; `{:cases [1, 2, 3]}` for the seed tries more of them. An endpoint that refused everything is named in a note, as it was
hardly tried: put something there in a `Given`. When all of them refused everything, the scenario fails.

Not sent: files, and other methods than those of the endpoint. **Do not explore a service with data that somebody needs:** it calls every `DELETE` that there is. So on an address it only
runs for `Remote(address, isForTests := true)`.

## How values are made

`Plus.TestShapes` has `Fits(json, shape)`, which says whether JSON is what a [schema](../../plus-core/src/Schema.md) describes, written apart from the reader of `Plus.Schema`. The methods that
make values promise their result:

<!-- from packages/plus-test/src/Shapes.dfy -->
```dafny
method Good(dice: Dice, shape: Shape) returns (json: Option<Json>, next: Dice)
  ensures json.Some? ==> Fits(json.value, shape)
// ...
method Bad(dice: Dice, shape: Shape) returns (json: Option<Json>, next: Dice)
  ensures json.Some? ==> !Fits(json.value, shape)
```

So a request that counts as wrong is wrong. It is `None` when no such value was found, for example for a schema that takes everything.
