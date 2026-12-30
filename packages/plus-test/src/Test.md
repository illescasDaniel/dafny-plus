# Plus.Test

Tests of a service made with [`Plus.Web`](../../plus-web/src/Web.md), as given, when, then. Package `plus-test`. In a file of `tests/`:

```dafny
module NotesTests {
  import opened Plus.Like
  import opened Plus.Test
  import opened NotesApi            // the App, and the endpoints
  import opened NotesModelDerived   // the schemas
  import Plus.Sqlite
  ...
```

## Scenarios

`Scenario(title)`, and then any number of these, in the order in which they happen:

| | |
|---|---|
| `.Given(step)` | what is there before. It has to go well: an answer of 400 or more ends the scenario |
| `.When(step)` | what is tried. It may be refused, and a `Then` has to say what comes of it. Only `Explore` looks for itself |
| `.Then(check)` | what is true of the last answer. The compiler wants a `When` before it |

`{:scenario}` in front of the name makes it a test. With parameters it needs cases, a value for one parameter and a tuple for more:

```dafny
function {:scenario} {:cases [("", 422), ("milk", 201)]} ChecksTheText(text: string, status: nat): Scenario
function {:scenario} {:cases BadNotes} Refuses(text: string): Scenario      // a constant or a function without parameters: seq<string>
```

`dafny-plus test` first writes the methods with `{:test}` for them, into `tests/NotesTests.derived.dfy`, and `dafny-plus derive tests` does only that. Commit this file, and
do not change it. `verify` and `build` say when it is older than the scenarios.

Keep the app and its endpoints in modules of their own, as above: `Get`, `Post` and `Call` are also names of `Plus.Web`, and a module that opens both cannot use them.

## Where they are tried

One method with `{:site}` in the same module, or one for all files in its folder and the folders in it:

| | |
|---|---|
| `InProcess(app, db)` | in this program, without a network. `db` is what an `Open` returned: `Sqlite.OpenMemory()`, or a database of [plus-postgres](../../plus-postgres/README.md) that is empty |
| `WithoutDatabase(app)` | the same for an app that needs none |
| `Remote("http://localhost:8080")` | a service that runs somewhere. What the scenarios add stays there. With `isForTests := true` it can also be explored |

It is called again for each scenario and each case. A remote service is not new each time: write scenarios for it that do not count on `/notes/1`, as in
[smoke](../../../examples/smoke/src/Smoke.dfy).

## Steps

| | |
|---|---|
| `Get("/notes?limit=3")`, `Delete(path)` | a request. `.With("id", "1")` fills `{id}` in the path, or adds to the query |
| `Post(path, NewNoteSchema(), NewNote("milk"))`, `Put`, `Patch` | with a value, written by its schema |
| `PostText(path, "{\"text\":")`, `PutText`, `PatchText` | with a text as it is, for what no schema writes. A third argument is the `Content-Type` |
| `Call(ReadNote).With("id", "1")`, `Call(AddNote).Json(NewNoteSchema(), NewNote("milk"))` | a request to an endpoint of the API itself, where that is a constant. A parameter that it does not have, or JSON of another schema, is an error |
| `.WithHeader(name, value)` | behind any request |
| `HasToken("ana", token)` | from now on Ana asks, with `Authorization: Bearer token` |
| `By("ana", step)`, `AsNobody(step)` | this step only: as somebody who has a token, or without one |
| `Stored(Add("milk"))` | a [`Plan`](../../plus-db/src/Plans.md) of your store, done right in the database. Refused for a remote site |
| `Steps([one, two])` | several as one |
| `Answered(NoteSchema(), (note: Note) => Get("/notes/" + Str(note.id)))` | a step made of the last answer |
| `AtLocation(Get)` | a step for the path in the header `Location` of the last answer |
| `Explore(NotesApp)` | [hundreds of requests](Explore.md) |

Your own are functions with these:

<!-- from examples/tasks-server/tests/ApiTests.dfy -->
```dafny
// Everybody registers with a name, and is known by the token in the answer.
function LoggedIn(name: string): Step {
  Register(name).AndThen(AccountSchema(), (account: Account) => HasToken(name, account.token))
}
```

`step.AndThen(schema, next)` is short for `Steps([step, Answered(schema, next)])`. `Call(AddNote, NewNote("milk"))` would be nicer still, but an endpoint does not have the type of what
it reads, since endpoints with different ones are in one list. So write the schema, or a step of your own.

## Checks

| | |
|---|---|
| `Status(201)` | |
| `Has([("items[0].text", Is("milk")), ("next", Null)])` | some places in the JSON, and nothing about the rest: [Like](../../plus-core/src/Like.md) |
| `BodyIs(NoteSchema(), Note(1, "milk"))` | all of it |
| `Body(NoteSchema(), (note: Note) => note.id > 0, "a note with an id")` | whatever a function says about the value. The words are for when it is not so |
| `HasHeader("Location", "/notes/1")` | |
| `BodyContains("milk")` | for what is no JSON |
| `Check("words", answer => problems)` | your own: `[]` when nothing is wrong |

## In a program

`Plus.TestRun` tries scenarios without `dafny test`: `TryAll(site, scenarios)` prints them and returns how many failed, and `Try(site, scenario)` returns what happened. `Wrong.log`
shows requests and answers with what people wrote in them. A token given to `HasToken` is hidden there, when it has 8 characters or more; other secrets are not.

Paths begin with `/`, so a request, and the token in it, only goes to the service of the site.
