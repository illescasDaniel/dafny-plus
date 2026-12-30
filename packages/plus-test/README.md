<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-test</h1>

<p align="center"><b>Tests of web services that read like what they are about: given, when, then.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-web, plus-rest, plus-db, plus-http-server, plus-http, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--web%20and%20theirs-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-test.svg" alt="A scenario is a value made of given, when and then. The same scenario is tried in the program itself, on a database in memory, or on an address." width="880"></p>

A scenario is a function that returns a value. These are from the [template for services](../../templates/service):

<!-- from templates/service/tests/NotesTests.dfy -->
```dafny
function AddNote(text: string): Step { Post("/notes", NewNoteSchema(), NewNote(text)) }
// ...
function {:scenario} AddsANote(): Scenario {
  Scenario("a note is added, and can be read where the answer says")
    .When(AddNote("Buy milk"))
    .Then(Status(201))
    .Then(HasHeader("Location", "/notes/1"))
    .When(AtLocation(Get))
    .Then(Status(200))
    .Then(Has([("id", AnyNumber), ("text", Is("Buy milk"))]))
}
// ...
function {:scenario} {:cases [("", 422), ("milk", 201)]} ChecksTheText(text: string, status: nat): Scenario {
  Scenario("the text of a note").When(AddNote(text)).Then(Status(status))
}
```

`dafny-plus test` runs them. A failure says what happened, and which place in the answer is not as it should be:

```text
NotesTestsScenarios.ChecksTheText:
  ok      the text of a note   ("", 422)
  FAILED  the text of a note   ("milk", 200)
            when  POST /notes {"text":"milk"}
                  -> 201 {"id":1,"text":"milk","created":"2026-12-30T16:12:09Z"}
            then  status 200
          ! the status is 201
FAILED
```

Where all of them are tried is said once, by the method with `{:site}`:

<!-- from templates/service/tests/NotesTests.dfy -->
```dafny
// For one that runs somewhere there is Remote("http://localhost:8080"). Not with these: they add and delete notes, so nobody should need those there.
method {:site} Open() returns (site: Site)
  decreases *
{
  var db := Sqlite.OpenMemory();
  site := InProcess(NotesApp, db);
}
```

And one line asks everything that the endpoints allow, and much that they do not:

<!-- from templates/service/tests/NotesTests.dfy -->
```dafny
function {:scenario} NothingBreaks(): Scenario {
  Scenario("whatever is asked, the answer is one that the API describes").When(Explore(NotesApp))
}
```

## Modules

| | |
|---|---|
| [Test](src/Test.md) | scenarios, steps, checks, sites: the words above, and what `dafny-plus` makes of them |
| [Like](../plus-core/src/Like.md) | what JSON should be like, place by place: `Is("milk")`, `AnyNumber`, `Count(2)` |
| [Explore](src/Explore.md) | requests made from the schemas of the endpoints, and what is wrong with an answer |

## Why it is like this

- **Values, not sentences.** There are no `.feature` files, and no text that has to match code somewhere else: a step is a function, so the compiler finds it, and it takes typed parameters.
- **Everybody starts from nothing.** Each scenario, and each case of one, gets a site of its own. So they do not depend on their order, and one that fails does not stop the others.
- **`Given` has to go well.** A preparation that is refused ends the scenario there, with the reason, and not ten lines later with something else.
- **A scenario without a case is an error.** So are cases without a scenario, a site that is missing, a `When` that asks nothing, and one without a `Then`: a test that tries nothing would look like one that passed.
- **Not here:** scenarios at the same time, and measuring. One scenario on SQLite in memory takes a few milliseconds.

Used by the [template for services](../../templates/service/tests/NotesTests.dfy), the [task list](../../examples/tasks-server/tests/ApiTests.dfy) with accounts and files, and
[smoke](../../examples/smoke/src/Smoke.dfy), a program that tries a service on its server.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
