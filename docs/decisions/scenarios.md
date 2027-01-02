---
id: DOC-016
title: Tests are scenarios, and scenarios are values
summary: Why tests of services and pages are functions that return given, when, then as a value, why derive writes the test methods, how cases and sites are given, how Explore makes requests from schemas, how pages are tried without a browser and in one, and what was rejected
type: decision
status: current
updated: 2027-01-02
verified: 2027-01-01 12793ae
covers: [packages/plus-test/src, packages/plus-ui-test/src, tools/dafny-plus/src/Scenarios.dfy]
related: [DOC-009, DOC-012, DOC-013, DOC-015]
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

## Pages

The tests of [pages](pages.md) are written in the same way, with `Click("Add")` and `Shows("1 of 2 left")`.

- **One tree, seen in two ways.** What the view returns, without a browser, and what the document has, in one, both become the same datatype. Finding "Add" and checking what is there is one piece of Dafny on it. What
  somebody does is there twice: the browser does it itself, and without one `Plus.PageScreen` and `Plus.PageRules` do, which know what comes of a click, a key or a form. Two ways can differ, so the order of the
  events was looked up in Chromium, `scripts/page-live.sh` tries every scenario of the package in both, and what only a browser knows is refused.
- **No imitation of layout.** `IsVisible`, `HasFocus` and `PointAt` say that they need a browser, and fail without one. A scenario that is only about them is marked `.OnlyInBrowser()`, and its line says that it was not tried.
  The same goes for what only a browser has around a page: the size of its window, light and dark, and the time zone.
- **Looks are compared as the browser writes them.** `HasStyle` asks for the computed value, `rgb(0, 0, 0)`, and does not know that this is `black`: to understand colours and lengths would be to imitate CSS. They come with the tree as
  attributes, `computed color`, only for a check that names them, so that neither the tree nor the checks of users get another field for each thing that a browser knows.
- **Names that leave room for those of the page.** `PrefersDark` and not `Dark`, since the page that has looks for it most likely has a `datatype Appearance = Light | Dark`, which its tests open as well.
- **Things are found as people find them,** and there has to be exactly one. The message for none or several shows what is there, since that is the next thing that one wants to know.
- **Playwright drives the browser,** started as a program that is told lines of JSON. The other choice was the pipe that `tools/page-events` has to Chrome: nothing to install, but it speaks only the protocol of
  Chrome, and waiting for a page, clicking only where the mouse would really hit, a clock and answers for requests would all be ours to write. Playwright has these, and Firefox and WebKit with the same calls. It is needed only for `--browser`,
  and who writes tests sees nothing of it.
- **The clock stands still, at the same time in both,** until a scenario says that time passes.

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
- Firefox and WebKit are only as good as Playwright makes them: the checks of this repository run in Chromium.
- Playwright runs as a program with the rights of the user, and needs Node.js. Tests without `--browser` need neither.
- `plus-test` is in the dependencies of the program, since Lemmata has none for tests only. It takes 12 KB of the executable, and 5 s of the proof of everything.
