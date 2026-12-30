---
id: DOC-016
title: Tests are scenarios, and scenarios are values
summary: Why tests of services are functions that return given, when, then as a value, why derive writes the test methods, how cases and sites are given, how Explore makes requests from schemas, and what was rejected
type: decision
status: current
updated: 2026-12-30
verified: 2026-12-30 0b9002e
covers: [packages/plus-test/src, tools/dafny-plus/src/Scenarios.dfy]
related: [DOC-009, DOC-012, DOC-013]
supersedes:
superseded_by:
---

# Tests are scenarios, and scenarios are values

A test of a service was a method: it opened a database, made a site, asked, compared texts, and closed the database. The three lines that were about the service were hard to find in it.

## Choice

- **A scenario is a value,** `Scenario(...).Given(...).When(...).Then(...)`. It does nothing by itself, so where and how it is tried is decided elsewhere, and once: the same scenarios ask an app in the
  program, on a database in memory, or a server on an address.
- **`derive` writes the methods.** Dafny runs methods with `{:test}`, without parameters. These are the same eight lines each time, with `decreases *` and a line that closes the database: that is work for the
  [generator](derived-code.md). `dafny-plus test` runs it first, so nobody has to think of it.
- **Cases stand next to the scenario:** `{:cases [("", 422), ("milk", 201)]}`. Dafny keeps every argument of an attribute, and the generator copies the list into the method, where its type is written. So a case that does not fit
  the parameters does not compile. Long lists have a name, `{:cases BadNotes}`.
- **What tries nothing is an error,** never left out without a word: a scenario with parameters and no cases, an empty list, no site, a `When` that sends nothing or whose answer no `Then` looks at, an
  `Explore` that only got refusals.
- **Steps and checks are functions too,** so a test has its own words, with types: `LoggedIn("ana")`. A step can be made of the last answer.
- **What one failure says is the whole story:** each request with its answer until then, and each place that is not as it should be. It is kept as a value and printed only for a failure.
- **`Explore` makes requests from the schemas of the endpoints,** half of them right and the others wrong in one place. `Fits` says what a schema takes, apart from the reader that the service uses, and it is proved
  that a value made to be wrong does not fit. So "it accepts this, and its schema does not" does not come from a value that was right after all. What can still be wrong in the test is the way of a value
  into a path, a header or a form, which is not proved.

## Rejected

- **`.feature` files, or sentences that are matched with code by their text,** as in Cucumber. Two places to change, no types, and a sentence without code is found when it runs.
- **Only the value for an endpoint,** `Call(AddNote, NewNote("milk"))`. Endpoints that read different things are in one list, so their type does not say what they read. `Call(AddNote).Json(schema, value)` compares the schemas when
  it runs; a step of one's own hides that.
- **A function that returns `seq<Scenario>`** for cases. It works, but a failure could only say its number, and one that halts would stop the others.
- **Skipping what cannot be done on an address.** `Stored(plan)` needs the database of the service. For a remote site it fails with the reason: a scenario that was skipped looks like one that passed.
- **Random requests that differ in each run.** What failed yesterday has to fail today: the seed is a number in the test.

## Consequences

- There is a `*.derived.dfy` next to a file with scenarios. Commit it; `scripts/check.sh` compares it.
- `Has` can say nothing without a mistake only when every place is as it should be: `Problems(json, fields) == [] <==> AllLike(json, fields)` is proved.
- A test module that opens `Plus.Test` and `Plus.Web` cannot use the names that both have, such as `Get`. So the endpoints are in a module of their own.
- What deletes is easy to write, so an address is explored only when the site says `isForTests := true`.
- A scenario for an address should clean up after itself, and not count on ids.
- `plus-test` is in the dependencies of the program, since Lemmata has none for tests only. It takes 12 KB of the executable, and 5 s of the proof of everything.
