# Plus.Ui

Web pages as functions. A view gets its hooks and returns what the page shows. Package `plus-ui`.

<!-- from packages/plus-ui/tests/UiTests.dfy -->
```dafny
function Counter(use: Hooks): Html {
  var count := use.State("count", 0);
  Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
}
```

`[page]` in `lemmata.toml` names the function, and [`dafny-plus`](../../../tools/README.md#page) makes the page of it. `import opened Plus.Ui`, and `Plus.Css` for looks.

## Elements

An element is a value: `H1("Hello")`, `P`, `Span`, `Strong`, `Label` with a text; `Div([...])`, `Section`, `Header`, `Nav`, `Form` with others in them. `Body` is `<main>`.

- `.With([...])` adds elements after the text: `P("See ").With([Link("the rest", "/more")])`.
- `Each(notes, NoteItem)` makes one for each. Give those of a list that changes a `.Key(Str(note.id))`, and each keeps its place in the browser, with its focus and its text.
- An element that the view no longer has tells nothing any more: a field that disappears while somebody writes in it runs neither `OnChange` nor `OnBlur`, in any browser.
- `Ul` takes only `Li`, `Tr` only `Td` and `Th`, `Table` only its parts: anything else is an error of the compiler.
- `if`, `match` and `var` work inside, since it is only Dafny. `Nothing` shows nothing, and `Str(n)` is a number as text.
- `Other("dialog", [...])` and `.Attr("lang", "de")` are for whatever has no function here. `Svg("0 0 10 10", [Draw("circle").Attr("r", "5")])` draws.

Attributes: `.Id`, `.Class`, `.Title`, `.Role`, `.Says` (what a screen reader says), `.Href`, `.Hint` (the placeholder), `.Name`, `.Kind` (the type), `.Disabled(...)`, `.Needed()`,
`.Style(look)` of [`Plus.Css`](Css.md).

**No text can become code.** A text is always shown as a text, no name that `Other`, `Draw` and `.Attr` take can be a script or a listener (that is a precondition), and an address such as `javascript:...` is left out.

## Hooks

| | |
|---|---|
| `use.State("count", 0)` | a value that stays while the component is shown |
| `use.Saved("name", Strings(), "")` | the same, and still there when the page is opened again (`localStorage`, as `plus:name`) |
| `use.Load("notes", Fetch(...))` | what a task ends in: `Loading`, `Ready(value)` or `Refused(message)` |
| `use.Every("tick", 1000, task)` | runs the task every second, as long as the view asks for it |
| `use.On("keydown", (event: Event) => ...)` | an event of the window |
| `use.path` | what the address says after the server: `/notes/3` |
| `use.At("left")` | the hooks for a component inside this one |

Each has a name where React counts the calls. So a hook can be in an `if`, and there are no rules for them. Two components with states of the same name need two places:

<!-- from packages/plus-ui-test/tests/PageViews.dfy -->
```dafny
function Two(use: Hooks): Html { Div([Counter(use.At("left")).Id("left"), Counter(use.At("right")).Id("right")]) }
```

A state has its `value`, `Set(value)`, and `Change(step)`, which starts from what the value is *then*: use it whenever the new value comes from the old one. A component that only changes a
state needs its `slot` and not its value. When a view no longer reads a state, the state is forgotten.

`Every` and `On` are always `true`, to be used as a condition: `if isOn.value && use.Every("tick", 1000, ...) then ... else ...`.

## Tasks

What a click does is a value too, a `Task`. Nothing has happened when a function returns one; the page does it.

| | |
|---|---|
| `count.Set(1)`, `count.Change(...)` | changes a state |
| `Fetch("/notes", ListOf(NoteSchema()))` | GET; the answer is checked against the schema |
| `Post(url, inputSchema, value, outputSchema)`, `Put`, `Patch`, `Delete(url)` | the same with a value |
| `Send(Request(...))` | any request, and any answer |
| `Call("name", ...)` | a function of the [desktop program](../../plus-desktop/src/Desktop.md) around the page. [`derive`](../../../tools/README.md#page) writes one with the right types for each, such as `Program.Add("milk")` |
| `Go("/notes/3")` | another page of this program; `Link("Notes", "/notes")` does it for a click |
| `Wait(500)`, `Now()`, `Today()`, `Focus("search")`, `Copy(text)` | |

Put them together with `.Then((notes: seq<Note>) => ...)`, `.And(next)`, `All([...])`, `.Map`, and `.Else((why: string) => ...)` for when it stops. `Done(value)` ends with a value, `Stop(message)` with a
problem, and `Skip` does nothing. This is a page that loads:

<!-- from packages/plus-ui-test/tests/PageViews.dfy -->
```dafny
function Names(use: Hooks): Html {
  var names := use.Load("names", Fetch("/api/names", S.ListOf(S.Strings())));
  Div([
    match names
    case Loading => P("Please wait")
    case Ready(all) => Ul(Each(all, (name: string) => Li(name)))
    case Refused(message) => P("No: " + message),
    Button("Again").OnClick(use.Reload("names"))
  ])
}
```

A load runs once for each name, so what it depends on belongs in the name: `use.Load("user " + Str(id), ...)`. After `Reload` the old value is shown until the new one is there, and an answer that
comes too late does not count.

Schemas come from an annotation: `datatype {:json} Note = Note(...)`, then `dafny-plus derive src`. The server can use the same datatype, see [`Plus.Schema`](../../plus-core/src/Schema.md).

## Events

`.OnClick(task)`, `.OnInput((text: string) => task)`, `.OnChange`, `.OnTick((on: bool) => task)`, `.OnSubmit`, `.OnKey("Enter", task)`, `.OnFocus`, `.OnBlur`, `.OnShow` (when it appears), and `.Listen(event, ...)`
for others. `.Bind(state)` on an input shows a state and changes it, and `.BindTick(state)` a box. A field shows what the view says. With only `OnChange`, what somebody writes stays until they leave the field.

The innermost element that listens gets the event, and no other one. In a form, Enter and the button do what `OnSubmit` says, and the page is not left.

## CSS and JavaScript of your own

Looks are values of [`Plus.Css`](Css.md), and most pages need nothing else. For a style sheet, a font or a library that exists already, put a folder in `lemmata.toml` with [`[page] files`](../../../tools/README.md#page):

```html
<!-- public/index.html, with [page] files = "public" -->
<link rel="stylesheet" href="style.css">
<script src="app.js" defer></script>
<div id="app"></div>
```

`.Class("big")` is then a class of `style.css`. A `<script>` of a library goes above the one of `app.js`, which is the page in Dafny.

`Script` runs a function in JavaScript, with a schema for what goes in and for what comes out:

<!-- from tools/page-events/src/EventScripts.js -->
```js
scripts.count = async selector => document.querySelectorAll(selector).length;
```

<!-- from tools/page-events/src/Events.dfy -->
```dafny
Button("Count bars").OnClick(Script("count", S.Strings(), "#chart i", S.Ints()).Then((n: int) => drawn.Set(Str(n) + " bars")).Else((m: string) => drawn.Set(m))),
```

Each `.js` file in `src` becomes part of the page as it is, with names of its own, so two files share nothing but `scripts`. It is no module: a library comes from a `<script>` above `app.js`, which can also say
`window.scripts = {...}`. A function may be `async`. An answer that does not fit the schema, an exception, or
a function that is not there is a failure of the task, as with a request. `NoValue()` is the schema of nothing, and for that a function may end with anything.

For a library that draws, give it an element that stays empty in Dafny. It tells the page what happened with an event of its own, whose `detail` arrives as JSON:

```dafny
Div().Id("chart").OnShow(Script("draw", S.ListOf(S.Ints()), [3, 1, 2], NoValue()))
  .Listen("picked", (event: Event) => ReadAs(event.text, S.Ints()).Then((n: int) => picked.Set("bar " + Str(n))))
```

```js
chart.dispatchEvent(new CustomEvent("picked", { detail: 2 }));
```

What the JavaScript does is not proved. In a window of plus-desktop all of this is the same, and `Call` asks the program. Without a program around the page, `Call` looks in `window.dafny`.

## Tests

Tests are written as given, when, then, in Dafny, with the package [plus-ui-test](../../plus-ui-test/README.md). They run in milliseconds without a browser, and the same ones in a real one:

<!-- from templates/page/tests/PageTests.dfy -->
```dafny
function {:scenario} Remembers(): Scenario {
  Scenario("the list is still there tomorrow").Given(Added("Call Ana")).When(Reload).Then(Shows("Call Ana")).Then(HasValue("What is to do?", ""))
}
```

For other tools, a page in Dafny is a page like any other: buttons are `<button>`, labels are labels, and an event does what it
does elsewhere. So Playwright, Cypress and Testing Library work as they are. From the [template](../../../templates/page/e2e/page.spec.js):

<!-- from templates/page/e2e/page.spec.js -->
```js
  await page.getByLabel("Call Ana").check();
  await expect(page.getByText("1 of 2 left")).toBeVisible();
```

`Label`, `.Says("...")` and `.Role("...")` are what `getByLabel` and `getByRole` find, and `.TestId("total")` is for `getByTestId`. Servers are faked with `page.route`, and the functions of a desktop program with
`window.dafny = { name: input => answer }`. [These tests](../../../tools/page-events/e2e/events.spec.js) try all of that, in each check of this repository.

## Fast lists

The page does not work out again what did not change if you say so: `Each(lines, (line: Line) => Cached(LineRow, (line, line.id == selected, data.slot)))`. `Cached(view, input)` is `view(input)`, remembered. For
it to help, `view` has to be a function with a name, and the input only what the row needs. It is worth it from some hundreds of rows on.

## What is proved

- **After each change the page shows the view of its state**, `browser.dom == Shown(view(...).node)`: [`UiPage`](UiPage.md). What to change is found in [`UiChanges`](UiChanges.md).
- A view is a function: with the same state it shows the same. It cannot change anything, nor read the clock.
- You can prove things about your own pages, as elements are values. From the [template](../../../templates/page):

<!-- from templates/page/tests/PageTests.dfy -->
```dafny
// What the page says can be proved as well: when it says that all is done, nothing is left to do.
lemma AllDoneIsTrue(things: Ui.State<seq<Thing>>)
  requires Rest(things).node.children[0] == Ui.Span("All done").node
  ensures forall thing <- things.value :: thing.done
{
}
```

What is trusted, the browser and the translation to JavaScript, is in [DOC-005](../../../docs/proofs-and-trust.md).

## Limits

- Two states of one component with one name are the same state. When their values are of another kind, a number and a text, the page stops and says so; it cannot tell a list of numbers from a list of texts
  while one of them is empty. In tests, .NET always can.
- A page that was opened from a file keeps its address after a `#`, as browsers do not let it change more.
- The state is in the browser; there is no rendering on a server. `Plus.Html.Render` writes a view as text, for tests and mails.
- A look is put into the page when it is first shown, and stays there.
- A browser has room for some ten thousand calls within each other, and a program in .NET for some hundred thousand. So a recursive function of yours over a long list needs a loop earlier in a page: see `by method` in the skill dafny-proofs.
