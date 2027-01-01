# Plus.Log

What a program did: one line for each thing, with values that other programs can find again. On standard error, as standard output is for the result.

```dafny
var log := Log.Log().With([Log.Text("service", "notes")]);

log.Info("note saved", [Log.Number("id", 3)]);
log.Error("no answer from the database", [Log.Text("why", error)]);
```

```
2026-12-31T10:45:00.250Z INFO  note saved service=notes id=3
```

`Log.Log(shape := Log.JsonLines)` writes the same as JSON, for the programs that collect logs:

```
{"time":"2026-12-31T10:45:00.250Z","level":"info","message":"note saved","service":"notes","id":3}
```

- Levels: `Debug`, `Info`, `Warning`, `Error`. `Log.Log(least := Log.Level.Debug)` says all of it; usually it begins with `Info`.
- Values: `Text`, `Number`, `Decimal(name, 15, 1)` for 1.5, `Flag`, or any `(name, json)`.
- No name comes twice in a line of JSON: a value called `level` becomes `level_`, and `level__` when that is taken.
- In the readable shape, a message or a value with a `=` is in quotes, so a text from a user cannot pass for a value.
- A log is a value. `With` gives a part of the program one that says more with each line. `Log.Log(shape := Log.Silent)` says nothing, for tests.
- `Log.Levels()` and `Log.Shapes()` are schemas, so both can be [settings](Settings.md).
- Services: `Logged(next, Some(log))` of [Middleware](../../plus-http-server/src/Middleware.md), or `App(..., log := Some(log))` of [Plus.Web](../../plus-web/src/Web.md).

Threads can share a log: lines never mix. Each line is written at once, in [3 to 4 µs](../../../docs/benchmarks.md#logs-and-archives).

## Proved

| | Statement |
|---|---|
| `OneLine` | each line is one line, whatever is in the message and the values, so nobody can forge another one. The readable shape has no control characters at all, which could change what a terminal shows; JSON escapes those below a space, as it has to, and keeps others such as U+2028 |
| `ReadsBack` | whoever reads the JSON gets the values that were put in |
