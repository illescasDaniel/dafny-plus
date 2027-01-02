# A web page in Dafny

`LIB` is the dafny-plus checkout, as in the skill.

A view is a function `Hooks -> Html`, named by `[page] view` in `lemmata.toml`. Read `LIB/packages/plus-ui/src/Ui.md` first; `LIB/templates/page` is a whole one:

```dafny
function App(use: Hooks): Html {
  var names := use.Load("names", Fetch("/names", ListOf(Strings())));
  var search := use.State("search", "");
  Body([Input().Bind(search).Hint("Search"), match names
    case Loading => P("Please wait")
    case Ready(all) => Ul(Each(all, (name: string) => Li(name).Key(name)))
    case Refused(message) => P(message)])
}
```

- Each hook has a name that is unique in its component; a component used twice gets `use.At("left")`. What a load depends on belongs in its name.
- `Change((n: int) => n + 1)` when the new value comes from the old one, `Set` otherwise. Tasks are values: join them with `.And` and `.Then`, and give the result to `OnClick`.
- Lists that change need `.Key(...)`. From some hundreds of rows on, `Cached(RowView, (row, isSelected, state.slot))` with a function that has a name.
- Looks are constants: `const Card := Look([Padding("1rem"), Hover([...]), Narrow(600, [...])])`, then `.Style(Card)`.
- Test with scenarios of `Plus.PageTest` (package plus-ui-test): `Scenario("...").Given(Type("What is to do?", "milk")).When(Click("Add")).Then(Shows("1 of 1 left"))`, and one `method {:site} Open()` with `PageOf(App)`. All words are in
  `LIB/packages/plus-ui-test/src/PageTest.md`. `dafny-plus test`, and with `--browser chromium` the same in a browser. Things are found by label, words or hint, never by class; when two have the name, add `.Inside("...")`.
- JavaScript only for what Dafny has no words for, such as a chart library: `Script("name", input, value, output)` in Dafny, `scripts.name = value => ...;` in a `.js` file in `src`.
  `Call` is for the desktop program.
- A `Look` that depends on the state is a new one in the page when it changes, and comes after all others: give it only what changes, on an element around the one with the constant looks.
- `Cached` compares its argument: with a map or a list that is made anew each time it never saves anything. Give it the values that count.
- A load or a clock that only has effects still has to be asked for: `var _ := use.Every(...)`.
- `When("&:hover", ...)`: a selector begins with `&` and has no commas.
- In tests in a browser: `WindowIs(360, 620)`, `PrefersDark` and `PrefersLight` at any time, `InTimeZone("Pacific/Auckland")` before the page opens, and `HasStyle("#total", "color", "rgb(0, 0, 0)")`, with the value as the browser writes it.
  Without one they fail: say `.OnlyInBrowser()` after the title.
- In tests, `ScriptWaits("play")` is a function in JavaScript that goes on until `ToAnswerScript`, such as a sound.
- `Saved("things", ...)` is in `localStorage` as `plus:things`, for a test in Playwright that wants to begin with something.
- A heading and a list with the same name are two things with that name: `Click`, `Type` and `Shows` say *there are 2 of*. Give them different names, or say `.Inside(...)`.

## A menu that closes with a click elsewhere

The window hears every click, after the elements that were clicked. So these leave a note for it:

<!-- from packages/plus-ui-test/tests/PageViews.dfy -->
```dafny
// isInside: the click that the window is about to hear was in the menu or on its button.
datatype Popup = Closed | Open(isInside: bool)
{
  function Pressed(): Popup { if Open? then Closed else Open(true) }                     // for its button
  function Touched(): Popup { if Open? then Open(true) else Closed }                     // for the menu, beside its items
  function AfterClick(): Popup { if Open? && isInside then Open(false) else Closed }     // for the window
}

lemma ClicksCloseWhatTheyShould()
  ensures Closed.Pressed().AfterClick() == Open(false) == Open(false).Touched().AfterClick()
  ensures Open(false).Pressed().AfterClick() == Closed == Open(false).AfterClick()
{
}

function MoreMenu(use: Hooks): Html {
  var popup := use.State("more", Closed);
  var _ := use.On("click", (_: Event) => popup.Change((now: Popup) => now.AfterClick()));
  Div([
    Button("More").OnClick(popup.Change((now: Popup) => now.Pressed())),
    if popup.value.Open? then Div([P("What else?"), Button("Delete").OnClick(popup.Set(Closed))]).Role("menu").OnClick(popup.Change((now: Popup) => now.Touched()))
    else Nothing
  ])
}
```

With several menus, one state says which is open, `Open(menu, isInside)`, and a click on the button of another changes to that one. What opens it without a click, such as a key, sets `Open(false)`. Test it with a click on the button, in the menu, on an item and elsewhere.
