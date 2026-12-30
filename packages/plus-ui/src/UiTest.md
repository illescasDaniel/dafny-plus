# Plus.UiTest

Pages in tests, without a browser. What a test does is what a user does: it clicks what it can read. Package `plus-ui`.

<!-- from templates/page/tests/PageTests.dfy -->
```dafny
method {:test} AddsAndClears() decreases * {
  var screen := new Screen(App);
  screen.Type("What is to do?", "Water the plants");
  screen.Click("Add");
  // ...
  var isThere := screen.Shows("2 of 2 left");
  expect isThere;
```

`dafny-plus test` runs it in a moment, on .NET. The page is the same as in the browser, with the same proofs; only what draws it is another.

| | |
|---|---|
| `Click`, `Type(what, text)`, `Press(what, key)`, `Tick(what)`, `Choose(what, value)`, `Do(event, what, ...)` | `what` is the text of an element, its label, its hint, its title or its name, or its id: `"#search"` |
| `Text()`, `Shows(what)`, `ValueOf(what)`, `Html()` | what is there now |
| `Pass(1000)` | a second goes by, in no time |
| `Answer("/names", 200, "[]")` | the answer to a request; status 0 is no connection |
| `AnswerCall("add", Success("[]"))` | the answer of a desktop program to a `Call`, or `Failure(message)` |
| `Hear("resize", ...)`, `Back("/")` | what the window hears, and the back button |
| `screen.browser` | what was `asked` and has no answer, `saved`, `copied`, `focused`, and `problems`: what stopped and nobody handled |

`new Screen(App, answers := (request: Request) => ...)` is a server that answers at once, `program := ...` the desktop program, `path` the address and `saved` what an earlier visit left.

A test stops when the element is not there, or when nobody listens. A disabled one does nothing, as in a browser.
