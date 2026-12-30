# Plus.PageTest

Tests of pages made with [`Plus.Ui`](../../plus-ui/src/Ui.md), as given, when, then. Package `plus-ui-test`. In a file of `tests/`:

```dafny
module TodoTests {
  import opened Plus.PageTest
  import opened TodoPage

  method {:site} Open() returns (site: Site) { site := PageOf(App); }
  ...
```

## Scenarios

`Scenario(title)`, then `.Given(step)`, `.When(step)` and `.Then(check)` in the order in which they happen. The last one has to be a `Then`. `Given` and `When` do the same, and say to the reader what is
there before and what is tried.

`{:scenario}`, `{:cases ...}`, `{:site}` and the methods that `dafny-plus` writes are those of [`Plus.Test`](../../plus-test/src/Test.md#scenarios):

<!-- from examples/jars/tests/PageTests.dfy -->
```dafny
function {:scenario} {:cases ["many", "0", "-3", "1.234"]} RefusesAmounts(amount: string): Scenario {
  Scenario("what is no amount").Given(Opened).Given(Click("Food 387.50")).When(TakenOut("Cheese", amount)).Then(Shows("The amount is a number such as 12.50."))
}
```

Each scenario and each case has a page of its own, with nothing saved. It opens at `/` when somebody first does something or looks.

An error that the page does not handle, such as a load that is refused and not shown, fails the scenario at its end. `Then(Complains(message))` says that it is meant.

## Where they are tried

| | |
|---|---|
| `PageOf(App)` | without a browser, or in the one that `dafny-plus test --browser NAME` names: then it is the page of `[page]` in `lemmata.toml`, as `build` makes it. `App` should be the same view |
| `WithoutBrowser(View)` | always without one: for a component, or a page that is not that of the project |
| `OnAddress("http://localhost:8080", "chromium")` | a page that runs somewhere. What no step answers, its server does; what the scenarios change there stays |

In a browser, a step waits up to 5 s until its thing is there, and a check until it is true. Without one, everything that can happen has happened.

## How things are found

`Click("Add")` is for what is called exactly `Add`, in capitals and small letters as they are, by one of these:

- its words, or for a field its label
- its `aria-label`, hint (`placeholder`), title, `alt`, or its name in a form
- `"#total"`: its id, or its `data-testid`

The words of a label stand for its field, and those in a button or a link for that. What nobody can see only counts when nothing else has the name. **There has to be one.** When there are more:

| | |
|---|---|
| `Click("Remove").Inside("Call Ana")` | the one in the list item, row, card, section or form where `Call Ana` can be read, or in what is called so |
| `Click("Save").Role("button")` | the one with this role: `button`, `link`, `checkbox`, `textbox`, `heading`, `listitem`, `cell`, ... |

Both go right behind the step or check, and can be combined.

## Steps

| | |
|---|---|
| `Click(what)` | also on a label or a box |
| `Type(what, text)` | instead of what is in the field |
| `Tick(what)`, `Untick(what)` | a box; nothing happens when it is so already |
| `Choose(what, option)` | an option of a list, by its words or its value |
| `Press(what, "Enter")` | a key, with the name it has in browsers |
| `PointAt(what)` | with the mouse. Browser only |
| `Visit("/notes/3")` | the page from the beginning at this address |
| `Back`, `Forward`, `Reload` | |
| `ItIs("2026-12-30T08:30:00Z")` | before the page opens. Otherwise it is 1970-01-01, in both ways of running, and the clock stands still |
| `TimePasses(5000)` | in milliseconds: for `use.Every`, `Wait` |
| `Hears("online")` | an event of the window, for `use.On` |
| `Saved("things", ThingsSchema(), things)` | what `use.Saved` finds. Before the page opens |
| `Steps([one, two])` | several as one |

**Servers.** Without a step that answers, a request waits, as with a slow server:

| | |
|---|---|
| `AnswersWith("/api/notes", NotesSchema(), notes)` | status 200 and the value as JSON |
| `Answers("/api/notes", 500, "no")`, `AnswersTo("DELETE", "/api/notes/1", 204)` | any status and text; the second for one verb only |
| `NoConnection(url)`, `NoAnswer(url)` | the request fails; it waits again |

They hold from then on, also for requests that wait already. So `Given(Visit("/"))`, `Then(Shows("Please wait"))`, `When(AnswersWith(...))` tries all of it.

**A desktop program** around the page: `ProgramAnswers("open", BookSchema(), book)` and `ProgramRefuses("add", "the disk is full")`.

## Checks

| | |
|---|---|
| `Shows(text)`, `DoesNotShow(text)` | it can be read, in one part of the page, and not as a piece of longer words: `1 left` is not in `11 left` |
| `Has(what)` | there is one thing with this name |
| `Count("listitem", 3)` | so many with this role |
| `HasValue(what, text)`, `IsTicked(what)`, `IsNotTicked(what)` | what is in a field, also of a list |
| `IsOn(what)`, `IsOff(what)` | whether it can be used: `disabled`, also of a form around it |
| `IsAt("/notes/3")` | the address, with `?` and `#` |
| `Asked("POST", "/api/notes", [("text", Like.Is("milk"))])`, `DidNotAsk(verb, url)` | the page sent it, with JSON [like this](../../plus-core/src/Like.md) |
| `Called("add", [...])` | the same for a function of the desktop program |
| `Complains(message)` | see above |
| `IsVisible(what)`, `IsHidden(what)`, `HasFocus(what)` | browser only |

`.Inside(name)` behind `Shows`, `DoesNotShow` and `Count` looks only there. Your own check is a value too: `Check(words, what, needsBrowser, problems)`, where `problems` gets the page as a tree
of [`Plus.Seen`](Seen.dfy) and returns `[]` when nothing is wrong.

## Limits

- Without a browser, a page is what your view returns: scripts of your own (`XExterns.js`) do nothing there, and pictures and styles are not looked at. Something with `display: none` counts as readable.
- Keys do what `OnKey` and forms say. What a browser does with them by itself, such as moving to the next field with Tab, needs a browser.
- With `OnAddress` the clock runs, unless the scenario has `ItIs` or `TimePasses`.
- In a browser, the scenarios are for your own pages: Playwright runs with the rights of who starts the tests, and without the sandbox of Chromium. Requests of a page that
  `PageOf` opens never reach a server, but it is not locked in: do not open one that you do not trust.
- It takes one page. A second window, uploads, downloads and dialogs of the browser are for Playwright itself.
